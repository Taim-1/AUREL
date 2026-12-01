from __future__ import annotations

import argparse
import json
import os
import re
import tempfile
import unicodedata
from dataclasses import asdict, dataclass
from pathlib import Path
from typing import Any, Iterable, TextIO


MBID_PATTERN = re.compile(
    r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$",
    re.IGNORECASE,
)
ISRC_PATTERN = re.compile(r"^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$")
MAX_SAFE_INTEGER = 9_007_199_254_740_991

DEFAULT_MAX_RECORDS = 10_000
HARD_MAX_RECORDS = 50_000
DEFAULT_MAX_ESTIMATED_D1_BYTES = 100 * 1024 * 1024
HARD_MAX_ESTIMATED_D1_BYTES = 350 * 1024 * 1024
DEFAULT_MAX_SQL_BYTES = 200 * 1024 * 1024
HARD_MAX_SQL_BYTES = 4 * 1024 * 1024 * 1024
DEFAULT_MAX_STATEMENT_BYTES = 80_000
HARD_MAX_STATEMENT_BYTES = 95_000

SOURCE_QUERY = """
SELECT
    recording.mbid,
    recording.title,
    recording.artist_credit,
    recording.length_ms,
    recording.isrcs,
    recording.first_release_date,
    recording.snapshot_id AS source_snapshot,
    recording.source_license,
    COALESCE(pop_all.listen_count, 0) AS all_time_count,
    COALESCE(pop_30.listen_events_30d, 0) AS days_30_count,
    COALESCE(pop_90.listen_events_90d, 0) AS days_90_count,
    GREATEST(
        COALESCE(pop_all.source_recording_variants, 1),
        COALESCE(pop_30.source_recording_variants, 1),
        COALESCE(pop_90.source_recording_variants, 1)
    ) AS source_variant_count
FROM aurel_mb_recordings_current AS recording
LEFT JOIN aurel_listenbrainz_ranked_recording_popularity AS pop_all
    ON pop_all.recording_mbid = recording.mbid
LEFT JOIN aurel_listenbrainz_ranked_recording_popularity_30d AS pop_30
    ON pop_30.recording_mbid = recording.mbid
LEFT JOIN aurel_listenbrainz_ranked_recording_popularity_90d AS pop_90
    ON pop_90.recording_mbid = recording.mbid
WHERE recording.source_license = 'CC0-1.0'
ORDER BY
    GREATEST(
        COALESCE(pop_all.listen_count, 0),
        COALESCE(pop_30.listen_events_30d, 0),
        COALESCE(pop_90.listen_events_90d, 0)
    ) DESC,
    COALESCE(pop_all.listen_count, 0) DESC,
    recording.mbid ASC
LIMIT %s
""".strip()


@dataclass(frozen=True, slots=True)
class RecordingExportRow:
    mbid: str
    title: str
    title_key: str
    artist_credit: str
    length_ms: int | None
    isrcs_json: str
    first_release_date: str
    source_snapshot: str
    source_license: str
    all_time_count: int
    days_30_count: int
    days_90_count: int
    source_variant_count: int

    @property
    def has_popularity(self) -> bool:
        return self.all_time_count > 0 or self.days_30_count > 0 or self.days_90_count > 0

    @property
    def estimated_storage_bytes(self) -> int:
        text_bytes = sum(
            len(value.encode("utf-8"))
            for value in (
                self.mbid,
                self.title,
                self.title_key,
                self.artist_credit,
                self.isrcs_json,
                self.first_release_date,
                self.source_snapshot,
                self.source_license,
            )
        )
        # Conservative planning estimate for the table row, FTS copy and indexes.
        return 512 + (text_bytes * 4) + (96 if self.has_popularity else 0)


@dataclass(frozen=True, slots=True)
class ExportStats:
    output_file: str
    rows_exported: int
    popularity_rows_exported: int
    source_snapshots: tuple[str, ...]
    estimated_d1_bytes: int
    sql_file_bytes: int
    max_statement_bytes: int


class SqlFileWriter:
    def __init__(self, handle: TextIO, max_bytes: int, statement_budget: int):
        self.handle = handle
        self.max_bytes = max_bytes
        self.statement_budget = statement_budget
        self.bytes_written = 0
        self.max_statement_bytes = 0

    def _write_line(self, value: str) -> None:
        payload = (value + "\n").encode("utf-8")
        if self.bytes_written + len(payload) > self.max_bytes:
            raise ValueError(
                "The SQL export would exceed --max-sql-bytes; reduce --max-records "
                "or increase the cap within the documented safe limit."
            )
        self.handle.write(payload.decode("utf-8"))
        self.bytes_written += len(payload)

    def write_comment(self, comment: str) -> None:
        if "\n" in comment or not comment.startswith("-- "):
            raise ValueError("SQL export comments must be a single -- comment line.")
        self._write_line(comment)

    def write_statement(self, statement: str) -> None:
        if not statement.endswith(";"):
            raise ValueError("Generated SQL statements must end with a semicolon.")
        statement_bytes = len(statement.encode("utf-8"))
        if statement_bytes > HARD_MAX_STATEMENT_BYTES:
            raise ValueError("A generated SQL statement exceeds D1's safe statement limit.")
        if statement_bytes > self.statement_budget:
            raise ValueError("A generated SQL statement exceeds the configured statement budget.")
        self._write_line(statement)
        self.max_statement_bytes = max(self.max_statement_bytes, statement_bytes)


def normalize_title_key(value: str) -> str:
    normalized = unicodedata.normalize("NFKD", unicodedata.normalize("NFKC", value)).lower()
    normalized = "".join(
        character
        for character in normalized
        if not ("\u0300" <= character <= "\u036f")
    )
    output: list[str] = []
    for character in normalized:
        category = unicodedata.category(character)
        output.append(character if category[0] in {"L", "N"} else " ")
    return " ".join("".join(output).split())[:512]


def clean_isrcs(value: Any) -> tuple[str, ...]:
    parsed = value
    if isinstance(value, str):
        try:
            parsed = json.loads(value)
        except json.JSONDecodeError as error:
            raise ValueError("PostgreSQL returned malformed ISRC JSON.") from error
    if parsed is None:
        return ()
    if not isinstance(parsed, (list, tuple)):
        raise ValueError("PostgreSQL ISRC values must be an array.")
    cleaned: set[str] = set()
    for item in parsed:
        candidate = re.sub(r"[^A-Z0-9]", "", str(item).strip().upper())
        if ISRC_PATTERN.fullmatch(candidate):
            cleaned.add(candidate)
    return tuple(sorted(cleaned))


def _safe_count(value: Any, field_name: str, minimum: int = 0) -> int:
    if isinstance(value, bool):
        raise ValueError(f"{field_name} must be an integer.")
    try:
        result = int(value or 0)
    except (TypeError, ValueError) as error:
        raise ValueError(f"{field_name} must be an integer.") from error
    if result < minimum or result > MAX_SAFE_INTEGER:
        raise ValueError(f"{field_name} is outside the safe integer range.")
    return result


def _safe_text(value: Any, field_name: str, allow_empty: bool = True) -> str:
    result = "" if value is None else str(value).strip()
    if "\x00" in result:
        raise ValueError(f"{field_name} contains a NUL character.")
    if not allow_empty and not result:
        raise ValueError(f"{field_name} must not be empty.")
    return result


def normalize_record(row: dict[str, Any]) -> RecordingExportRow:
    mbid = _safe_text(row.get("mbid"), "mbid", allow_empty=False).lower()
    if not MBID_PATTERN.fullmatch(mbid):
        raise ValueError(f"Invalid MusicBrainz recording MBID: {mbid!r}.")

    title = _safe_text(row.get("title"), "title", allow_empty=False)
    title_key = normalize_title_key(title)
    artist_credit = _safe_text(row.get("artist_credit"), "artist_credit")
    source_snapshot = _safe_text(
        row.get("source_snapshot"), "source_snapshot", allow_empty=False
    )
    source_license = _safe_text(
        row.get("source_license"), "source_license", allow_empty=False
    )
    if source_license != "CC0-1.0":
        raise ValueError(
            f"Refusing non-CC0 MusicBrainz row {mbid}: {source_license!r}."
        )

    length_value = row.get("length_ms")
    length_ms = None if length_value is None else _safe_count(
        length_value, "length_ms", minimum=0
    )
    if length_ms == 0:
        length_ms = None

    all_time_count = _safe_count(row.get("all_time_count"), "all_time_count")
    days_30_count = _safe_count(row.get("days_30_count"), "days_30_count")
    days_90_count = _safe_count(row.get("days_90_count"), "days_90_count")
    source_variant_count = _safe_count(
        row.get("source_variant_count"), "source_variant_count", minimum=1
    )

    return RecordingExportRow(
        mbid=mbid,
        title=title,
        title_key=title_key,
        artist_credit=artist_credit,
        length_ms=length_ms,
        isrcs_json=json.dumps(clean_isrcs(row.get("isrcs")), separators=(",", ":")),
        first_release_date=_safe_text(row.get("first_release_date"), "first_release_date"),
        source_snapshot=source_snapshot,
        source_license=source_license,
        all_time_count=all_time_count,
        days_30_count=days_30_count,
        days_90_count=days_90_count,
        source_variant_count=source_variant_count,
    )


def _sql_text(value: str) -> str:
    if "\x00" in value:
        raise ValueError("SQLite text values cannot contain NUL characters.")
    return "'" + value.replace("'", "''") + "'"


def _sql_value(value: str | int | None) -> str:
    if value is None:
        return "NULL"
    if isinstance(value, int):
        if value < 0 or value > MAX_SAFE_INTEGER:
            raise ValueError("SQL integer is outside the safe range.")
        return str(value)
    return _sql_text(value)


def _row_values(record: RecordingExportRow) -> tuple[str, ...]:
    return (
        _sql_value(record.mbid),
        _sql_value(record.title),
        _sql_value(record.title_key),
        _sql_value(record.artist_credit),
        _sql_value(record.length_ms),
        _sql_value(record.isrcs_json),
        _sql_value(record.first_release_date),
        _sql_value(record.source_snapshot),
        _sql_value(record.source_license),
    )


def _popularity_values(record: RecordingExportRow) -> tuple[str, ...]:
    return (
        _sql_value(record.mbid),
        _sql_value(record.all_time_count),
        _sql_value(record.days_30_count),
        _sql_value(record.days_90_count),
        _sql_value(record.source_variant_count),
    )


def _write_insert_batches(
    writer: SqlFileWriter,
    table: str,
    columns: tuple[str, ...],
    rows: Iterable[tuple[str, ...]],
    statement_budget: int,
) -> None:
    prefix = f"INSERT INTO {table} ({', '.join(columns)}) VALUES "
    prefix_bytes = len(prefix.encode("utf-8"))
    pending: list[str] = []
    pending_bytes = prefix_bytes

    for values in rows:
        row_sql = "(" + ", ".join(values) + ")"
        row_bytes = len(row_sql.encode("utf-8"))
        separator_bytes = 2 if pending else 0
        statement_bytes = pending_bytes + separator_bytes + row_bytes + 1
        if prefix_bytes + row_bytes + 1 > statement_budget:
            raise ValueError(
                f"A single row for {table} exceeds --max-statement-bytes."
            )
        if pending and statement_bytes > statement_budget:
            writer.write_statement(prefix + ",\n".join(pending) + ";")
            pending = []
            pending_bytes = prefix_bytes
            separator_bytes = 0
        pending.append(row_sql)
        pending_bytes += separator_bytes + row_bytes

    if pending:
        writer.write_statement(prefix + ",\n".join(pending) + ";")


def validate_export_limits(
    max_records: int,
    max_estimated_d1_bytes: int,
    max_sql_bytes: int,
    max_statement_bytes: int,
) -> None:
    if not 1 <= max_records <= HARD_MAX_RECORDS:
        raise ValueError(f"max_records must be between 1 and {HARD_MAX_RECORDS}.")
    if not 1 <= max_estimated_d1_bytes <= HARD_MAX_ESTIMATED_D1_BYTES:
        raise ValueError(
            "max_estimated_d1_bytes must be between 1 and "
            f"{HARD_MAX_ESTIMATED_D1_BYTES}."
        )
    if not 1 <= max_sql_bytes <= HARD_MAX_SQL_BYTES:
        raise ValueError(f"max_sql_bytes must be between 1 and {HARD_MAX_SQL_BYTES}.")
    if not 1_000 <= max_statement_bytes <= HARD_MAX_STATEMENT_BYTES:
        raise ValueError(
            "max_statement_bytes must be between 1000 and "
            f"{HARD_MAX_STATEMENT_BYTES}."
        )


def export_rows_to_sql(
    rows: Iterable[dict[str, Any]],
    output_path: Path,
    *,
    max_records: int = DEFAULT_MAX_RECORDS,
    max_estimated_d1_bytes: int = DEFAULT_MAX_ESTIMATED_D1_BYTES,
    max_sql_bytes: int = DEFAULT_MAX_SQL_BYTES,
    max_statement_bytes: int = DEFAULT_MAX_STATEMENT_BYTES,
    overwrite: bool = False,
) -> ExportStats:
    validate_export_limits(
        max_records,
        max_estimated_d1_bytes,
        max_sql_bytes,
        max_statement_bytes,
    )
    output_path = output_path.expanduser().resolve()
    if output_path.exists() and not overwrite:
        raise FileExistsError(
            f"Refusing to overwrite {output_path}; pass --overwrite explicitly."
        )
    output_path.parent.mkdir(parents=True, exist_ok=True)

    records: list[RecordingExportRow] = []
    estimated_d1_bytes = 0
    source_snapshots: set[str] = set()
    for raw_row in rows:
        if len(records) >= max_records:
            raise ValueError(
                "The source returned more rows than the requested cap. "
                "The PostgreSQL query must apply LIMIT before export."
            )
        record = normalize_record(raw_row)
        estimated_d1_bytes += record.estimated_storage_bytes
        if estimated_d1_bytes > max_estimated_d1_bytes:
            raise ValueError(
                "The conservative D1 storage estimate exceeds the configured cap; "
                "reduce --max-records or use a smaller, more selective source subset."
            )
        records.append(record)
        source_snapshots.add(record.source_snapshot)

    if not records:
        raise ValueError(
            "The active PostgreSQL snapshot returned no CC0 recording rows; "
            "no replacement export was written."
        )

    popularity_records = [record for record in records if record.has_popularity]
    temp_path: Path | None = None
    try:
        with tempfile.NamedTemporaryFile(
            mode="w",
            encoding="utf-8",
            newline="",
            prefix=f".{output_path.name}.",
            suffix=".tmp",
            dir=output_path.parent,
            delete=False,
        ) as handle:
            temp_path = Path(handle.name)
            writer = SqlFileWriter(handle, max_sql_bytes, max_statement_bytes)
            writer.write_comment(
                "-- Generated bounded AUREL D1 snapshot. Review before remote import."
            )
            writer.write_comment(
                "-- Source: active MusicBrainz CC0 snapshot + ListenBrainz aggregates."
            )
            writer.write_comment(
                "-- Metadata only: no audio, media URLs, users or raw listens."
            )
            writer.write_statement("DELETE FROM recording_popularity;")
            writer.write_statement("DELETE FROM recordings;")

            _write_insert_batches(
                writer,
                "recordings",
                (
                    "mbid", "title", "title_key", "artist_credit", "length_ms",
                    "isrcs_json", "first_release_date", "source_snapshot", "source_license",
                ),
                (_row_values(record) for record in records),
                max_statement_bytes,
            )
            _write_insert_batches(
                writer,
                "recording_popularity",
                (
                    "recording_mbid", "all_time_count", "days_30_count",
                    "days_90_count", "source_variant_count",
                ),
                (_popularity_values(record) for record in popularity_records),
                max_statement_bytes,
            )
            handle.flush()
            os.fsync(handle.fileno())

        os.replace(temp_path, output_path)
        temp_path = None
    finally:
        if temp_path is not None:
            try:
                temp_path.unlink()
            except FileNotFoundError:
                pass

    return ExportStats(
        output_file=str(output_path),
        rows_exported=len(records),
        popularity_rows_exported=len(popularity_records),
        source_snapshots=tuple(sorted(source_snapshots)),
        estimated_d1_bytes=estimated_d1_bytes,
        sql_file_bytes=output_path.stat().st_size,
        max_statement_bytes=writer.max_statement_bytes,
    )


def iter_cursor_rows(cursor: Any, fetch_size: int = 256):
    if fetch_size <= 0:
        raise ValueError("fetch_size must be positive.")
    while True:
        batch = cursor.fetchmany(fetch_size)
        if not batch:
            return
        yield from batch


def export_active_postgres_snapshot(
    database_url: str,
    output_path: Path,
    *,
    max_records: int = DEFAULT_MAX_RECORDS,
    max_estimated_d1_bytes: int = DEFAULT_MAX_ESTIMATED_D1_BYTES,
    max_sql_bytes: int = DEFAULT_MAX_SQL_BYTES,
    max_statement_bytes: int = DEFAULT_MAX_STATEMENT_BYTES,
    fetch_size: int = 256,
    overwrite: bool = False,
) -> ExportStats:
    if not database_url.strip():
        raise ValueError("AUREL_CATALOG_DATABASE_URL is not configured.")
    try:
        import psycopg
        from psycopg.rows import dict_row
    except ImportError as error:
        raise RuntimeError(
            "Install tool/catalog_ingestion/requirements.txt to connect to PostgreSQL."
        ) from error

    with psycopg.connect(
        database_url,
        options="-c default_transaction_read_only=on",
    ) as connection:
        with connection.cursor(row_factory=dict_row) as cursor:
            cursor.execute(SOURCE_QUERY, (max_records,))
            return export_rows_to_sql(
                iter_cursor_rows(cursor, fetch_size),
                output_path,
                max_records=max_records,
                max_estimated_d1_bytes=max_estimated_d1_bytes,
                max_sql_bytes=max_sql_bytes,
                max_statement_bytes=max_statement_bytes,
                overwrite=overwrite,
            )


def build_parser() -> argparse.ArgumentParser:
    parser = argparse.ArgumentParser(
        description=(
            "Export a small, popularity-first CC0 MusicBrainz metadata subset "
            "from the active PostgreSQL snapshot to Cloudflare D1-compatible SQL."
        )
    )
    parser.add_argument("--output", required=True, type=Path, help="Destination SQL file.")
    parser.add_argument(
        "--max-records", type=int, default=DEFAULT_MAX_RECORDS,
        help=f"Hard row cap (default: {DEFAULT_MAX_RECORDS}; absolute max: {HARD_MAX_RECORDS}).",
    )
    parser.add_argument(
        "--max-estimated-d1-bytes", type=int,
        default=DEFAULT_MAX_ESTIMATED_D1_BYTES,
        help="Conservative estimated D1 storage cap in bytes (default: 100 MiB).",
    )
    parser.add_argument(
        "--max-sql-bytes", type=int, default=DEFAULT_MAX_SQL_BYTES,
        help="Generated SQL file cap in bytes (default: 200 MiB).",
    )
    parser.add_argument(
        "--max-statement-bytes", type=int,
        default=DEFAULT_MAX_STATEMENT_BYTES,
        help="Per-statement SQL cap below D1's 100 KB hard limit.",
    )
    parser.add_argument(
        "--fetch-size", type=int, default=256,
        help="PostgreSQL cursor batch size (default: 256).",
    )
    parser.add_argument(
        "--replace-existing", action="store_true",
        help="Allow the generated SQL to clear and replace the D1 recordings index.",
    )
    parser.add_argument(
        "--overwrite", action="store_true",
        help="Allow replacing an existing local SQL output file.",
    )
    return parser


def main(argv: list[str] | None = None) -> int:
    parser = build_parser()
    args = parser.parse_args(argv)
    if not args.replace_existing:
        parser.error(
            "Refusing to create a full-replacement snapshot without --replace-existing."
        )
    if args.fetch_size <= 0:
        parser.error("--fetch-size must be positive.")

    database_url = os.environ.get("AUREL_CATALOG_DATABASE_URL", "")
    try:
        stats = export_active_postgres_snapshot(
            database_url,
            args.output,
            max_records=args.max_records,
            max_estimated_d1_bytes=args.max_estimated_d1_bytes,
            max_sql_bytes=args.max_sql_bytes,
            max_statement_bytes=args.max_statement_bytes,
            fetch_size=args.fetch_size,
            overwrite=args.overwrite,
        )
    except (FileExistsError, FileNotFoundError, RuntimeError, ValueError) as error:
        parser.error(str(error))

    print(json.dumps(asdict(stats), ensure_ascii=False, indent=2))
    print(
        "This file has not been uploaded or executed. Verify the target D1 database "
        "is on the Free plan and has sufficient remaining storage before importing."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

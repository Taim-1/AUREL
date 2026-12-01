from __future__ import annotations

import argparse
import csv
import hashlib
import json
import os
import re
import tarfile
from dataclasses import asdict, dataclass
from pathlib import Path, PurePosixPath
from typing import Any, Protocol

from tool.catalog_ingestion.musicbrainz_jsonl_importer import clean_mbid, DumpFormatError


CANONICAL_RECORDING_MEMBER = "canonical_recording_redirect.csv"
SNAPSHOT_ID_PATTERN = re.compile(r"^\d{8}-\d{6}$")


@dataclass(frozen=True, slots=True)
class CanonicalRecordingRedirect:
    recording_mbid: str
    canonical_recording_mbid: str
    canonical_release_mbid: str | None


@dataclass(slots=True)
class CanonicalImportStats:
    snapshot_id: str
    rows_processed: int = 0
    rows_written: int = 0
    skipped_completed: bool = False
    activated_snapshot: bool = False


class CanonicalRecordingStore(Protocol):
    def get_checkpoint(self, snapshot_id: str) -> tuple[int, bool]:
        ...

    def get_active_snapshot(self) -> str | None:
        ...

    def save_batch(
        self,
        snapshot_id: str,
        last_line_number: int,
        completed: bool,
        rows: list[CanonicalRecordingRedirect],
    ) -> bool:
        """Save a batch and return whether this snapshot is active afterward."""
        ...


def parse_redirect_row(
    raw: dict[str, str | None],
    line_number: int,
) -> CanonicalRecordingRedirect:
    recording_mbid = clean_mbid(raw.get("recording_mbid"))
    canonical_recording_mbid = clean_mbid(raw.get("canonical_recording_mbid"))
    canonical_release_mbid = clean_mbid(raw.get("canonical_release_mbid"))

    if not recording_mbid or not canonical_recording_mbid:
        raise DumpFormatError(
            "Invalid MusicBrainz recording MBID in canonical redirect "
            f"CSV at data row {line_number}."
        )

    return CanonicalRecordingRedirect(
        recording_mbid=recording_mbid,
        canonical_recording_mbid=canonical_recording_mbid,
        canonical_release_mbid=canonical_release_mbid,
    )


def iter_canonical_redirects_from_tar_stream(
    tar_stream,
    skip_until_line: int = 0,
):
    """Stream canonical recording redirects from an uncompressed tar stream."""
    if skip_until_line < 0:
        raise ValueError("skip_until_line must not be negative.")

    found_member = False
    with tarfile.open(fileobj=tar_stream, mode="r|") as archive:
        for member in archive:
            if not member.isfile():
                continue
            if PurePosixPath(member.name).name != CANONICAL_RECORDING_MEMBER:
                continue
            if found_member:
                raise DumpFormatError(
                    "Canonical MusicBrainz archive contains multiple "
                    f"{CANONICAL_RECORDING_MEMBER} members."
                )

            found_member = True
            raw_stream = archive.extractfile(member)
            if raw_stream is None:
                raise DumpFormatError(
                    f"Unable to read {CANONICAL_RECORDING_MEMBER}."
                )

            with raw_stream:
                def decoded_lines():
                    first_line = True
                    for raw_line in raw_stream:
                        encoding = "utf-8-sig" if first_line else "utf-8"
                        first_line = False
                        try:
                            yield raw_line.decode(encoding)
                        except UnicodeDecodeError as error:
                            raise DumpFormatError(
                                "Canonical recording redirect CSV contains "
                                f"invalid UTF-8: {error}"
                            ) from error

                reader = csv.DictReader(decoded_lines())
                required_columns = {
                    "recording_mbid",
                    "canonical_recording_mbid",
                    "canonical_release_mbid",
                }
                if not reader.fieldnames or not required_columns.issubset(
                    set(reader.fieldnames)
                ):
                    raise DumpFormatError(
                        "Canonical recording redirect CSV is missing "
                        "one or more required columns."
                    )

                for line_number, raw_row in enumerate(reader, start=1):
                    if line_number <= skip_until_line:
                        continue
                    yield line_number, parse_redirect_row(
                        raw_row,
                        line_number,
                    )

    if not found_member:
        raise DumpFormatError(
            f"Archive member {CANONICAL_RECORDING_MEMBER!r} was not found."
        )


def iter_canonical_redirects_from_zst(
    archive_path: Path,
    skip_until_line: int = 0,
):
    """Stream a MusicBrainz canonical .tar.zst archive without extraction."""
    try:
        import zstandard
    except ImportError as error:
        raise RuntimeError(
            "Install zstandard from tool/catalog_ingestion/requirements.txt "
            "to read canonical MusicBrainz dumps."
        ) from error

    with archive_path.open("rb") as compressed:
        decompressor = zstandard.ZstdDecompressor()
        with decompressor.stream_reader(
            compressed,
            read_across_frames=True,
        ) as tar_stream:
            yield from iter_canonical_redirects_from_tar_stream(
                tar_stream,
                skip_until_line=skip_until_line,
            )


def read_sha256_checksum(checksum_path: Path, archive_path: Path) -> str:
    """Read an official SHA-256 sidecar and validate an optional filename."""
    if not checksum_path.is_file():
        raise FileNotFoundError(f"SHA-256 sidecar does not exist: {checksum_path}")

    content = checksum_path.read_text(encoding="utf-8").strip()
    match = re.search(
        r"(?m)^\s*([0-9a-fA-F]{64})(?:\s+[* ]?(.+?))?\s*$",
        content,
    )
    if not match:
        raise DumpFormatError(
            f"No SHA-256 digest was found in {checksum_path}."
        )

    expected_name = (match.group(2) or "").strip()
    if expected_name and Path(expected_name).name != archive_path.name:
        raise DumpFormatError(
            "The SHA-256 sidecar names a different archive: "
            f"{expected_name!r}."
        )
    return match.group(1).lower()


def calculate_sha256(path: Path, chunk_size: int = 8 * 1024 * 1024) -> str:
    if chunk_size <= 0:
        raise ValueError("chunk_size must be greater than zero.")
    digest = hashlib.sha256()
    with path.open("rb") as source:
        for chunk in iter(lambda: source.read(chunk_size), b""):
            digest.update(chunk)
    return digest.hexdigest()


def verify_archive_sha256(
    archive_path: Path,
    checksum_path: Path,
) -> str:
    expected = read_sha256_checksum(checksum_path, archive_path)
    actual = calculate_sha256(archive_path)
    if actual != expected:
        raise DumpFormatError(
            f"SHA-256 mismatch for {archive_path.name}: "
            f"expected {expected}, received {actual}."
        )
    return actual


def import_canonical_recordings(
    store: CanonicalRecordingStore,
    archive_path: Path,
    snapshot_id: str,
    batch_size: int = 50_000,
) -> CanonicalImportStats:
    if not SNAPSHOT_ID_PATTERN.fullmatch(snapshot_id):
        raise ValueError(
            "snapshot_id must use the official YYYYMMDD-HHMMSS format."
        )
    if batch_size <= 0:
        raise ValueError("batch_size must be greater than zero.")
    if not archive_path.is_file():
        raise FileNotFoundError(f"Canonical archive does not exist: {archive_path}")

    last_line, completed = store.get_checkpoint(snapshot_id)
    stats = CanonicalImportStats(snapshot_id=snapshot_id)
    if completed:
        stats.skipped_completed = True
        stats.activated_snapshot = store.get_active_snapshot() == snapshot_id
        return stats

    rows: list[CanonicalRecordingRedirect] = []
    checkpoint_line = last_line

    def flush(is_completed: bool) -> bool:
        nonlocal rows
        snapshot_is_active = store.save_batch(
            snapshot_id=snapshot_id,
            last_line_number=checkpoint_line,
            completed=is_completed,
            rows=rows,
        )
        stats.rows_written += len(rows)
        rows = []
        return snapshot_is_active

    for line_number, row in iter_canonical_redirects_from_zst(
        archive_path,
        skip_until_line=last_line,
    ):
        checkpoint_line = line_number
        stats.rows_processed += 1
        rows.append(row)

        if len(rows) >= batch_size:
            flush(is_completed=False)

    stats.activated_snapshot = flush(is_completed=True)
    return stats


class PostgresCanonicalRecordingStore:
    """PostgreSQL store with atomic batches, checkpoints and snapshot activation."""

    def __init__(self, connection: Any):
        self.connection = connection

    @classmethod
    def connect(cls, database_url: str) -> "PostgresCanonicalRecordingStore":
        try:
            import psycopg
        except ImportError as error:
            raise RuntimeError(
                "Install tool/catalog_ingestion/requirements.txt to use PostgreSQL."
            ) from error
        return cls(psycopg.connect(database_url, autocommit=True))

    def ensure_schema(self) -> None:
        schema = Path(__file__).with_name("schema.sql").read_text(
            encoding="utf-8"
        )
        with self.connection.transaction():
            self.connection.execute(schema)

    def get_checkpoint(self, snapshot_id: str) -> tuple[int, bool]:
        row = self.connection.execute(
            """
            SELECT last_line_number, completed
            FROM aurel_mb_canonical_import_checkpoints
            WHERE snapshot_id = %s
            """,
            (snapshot_id,),
        ).fetchone()
        if row is None:
            return 0, False
        return int(row[0]), bool(row[1])

    def get_active_snapshot(self) -> str | None:
        row = self.connection.execute(
            """
            SELECT active_snapshot_id
            FROM aurel_mb_canonical_catalog_state
            WHERE state_key = 'recording-canonical'
            """
        ).fetchone()
        return str(row[0]) if row and row[0] else None

    def save_batch(
        self,
        snapshot_id: str,
        last_line_number: int,
        completed: bool,
        rows: list[CanonicalRecordingRedirect],
    ) -> bool:
        snapshot_is_active = False
        with self.connection.transaction():
            with self.connection.cursor() as cursor:
                if rows:
                    cursor.executemany(
                        """
                        INSERT INTO aurel_mb_canonical_recording_redirects
                            (snapshot_id, recording_mbid,
                             canonical_recording_mbid, canonical_release_mbid)
                        VALUES (%s, %s, %s, %s)
                        ON CONFLICT (snapshot_id, recording_mbid) DO UPDATE SET
                            canonical_recording_mbid =
                                EXCLUDED.canonical_recording_mbid,
                            canonical_release_mbid =
                                EXCLUDED.canonical_release_mbid
                        """,
                        [
                            (
                                snapshot_id,
                                row.recording_mbid,
                                row.canonical_recording_mbid,
                                row.canonical_release_mbid,
                            )
                            for row in rows
                        ],
                    )

                cursor.execute(
                    """
                    INSERT INTO aurel_mb_canonical_import_checkpoints
                        (snapshot_id, last_line_number, completed, updated_at)
                    VALUES (%s, %s, %s, now())
                    ON CONFLICT (snapshot_id) DO UPDATE SET
                        last_line_number = EXCLUDED.last_line_number,
                        completed = EXCLUDED.completed,
                        updated_at = now()
                    """,
                    (snapshot_id, last_line_number, completed),
                )

                if completed:
                    cursor.execute(
                        """
                        INSERT INTO aurel_mb_canonical_catalog_state
                            (state_key, active_snapshot_id, updated_at)
                        VALUES ('recording-canonical', %s, now())
                        ON CONFLICT (state_key) DO UPDATE SET
                            active_snapshot_id = EXCLUDED.active_snapshot_id,
                            updated_at = now()
                        WHERE EXCLUDED.active_snapshot_id >
                              aurel_mb_canonical_catalog_state.active_snapshot_id
                        RETURNING active_snapshot_id
                        """,
                        (snapshot_id,),
                    )
                    activated_row = cursor.fetchone()
                    if activated_row is not None:
                        snapshot_is_active = True
                    else:
                        cursor.execute(
                            """
                            SELECT active_snapshot_id
                            FROM aurel_mb_canonical_catalog_state
                            WHERE state_key = 'recording-canonical'
                            """
                        )
                        active_row = cursor.fetchone()
                        snapshot_is_active = bool(
                            active_row and str(active_row[0]) == snapshot_id
                        )

        return snapshot_is_active

    def close(self) -> None:
        self.connection.close()


def main() -> int:
    parser = argparse.ArgumentParser(
        description=(
            "Import the CC0 MusicBrainz canonical recording map. "
            "Canonical groups are for identity/popularity roll-up, not audio rights."
        )
    )
    parser.add_argument("--archive", type=Path, required=True)
    parser.add_argument("--checksum-file", type=Path, required=True)
    parser.add_argument("--snapshot-id", required=True)
    parser.add_argument("--batch-size", type=int, default=50_000)
    arguments = parser.parse_args()

    database_url = os.environ.get("AUREL_CATALOG_DATABASE_URL", "").strip()
    if not database_url:
        parser.error("Set AUREL_CATALOG_DATABASE_URL to a PostgreSQL connection URL.")
    if not SNAPSHOT_ID_PATTERN.fullmatch(arguments.snapshot_id):
        parser.error("--snapshot-id must use YYYYMMDD-HHMMSS.")

    for path in (arguments.archive, arguments.checksum_file):
        if not path.is_file():
            parser.error(f"Required file does not exist: {path}")

    digest = verify_archive_sha256(
        arguments.archive,
        arguments.checksum_file,
    )
    store = PostgresCanonicalRecordingStore.connect(database_url)
    try:
        store.ensure_schema()
        stats = import_canonical_recordings(
            store,
            arguments.archive,
            snapshot_id=arguments.snapshot_id,
            batch_size=arguments.batch_size,
        )
        output = asdict(stats)
        output["archive_sha256"] = digest
        print(json.dumps(output, ensure_ascii=False, indent=2))
    finally:
        store.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

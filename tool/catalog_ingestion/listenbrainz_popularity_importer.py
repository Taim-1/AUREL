from __future__ import annotations

import argparse
import json
import os
import tarfile
from collections import Counter
from dataclasses import asdict, dataclass
from pathlib import Path, PurePosixPath
from typing import Any, Protocol

from tool.catalog_ingestion.musicbrainz_jsonl_importer import clean_mbid, DumpFormatError


@dataclass(slots=True)
class PopularityImportStats:
    snapshot_id: str
    dump_kind: str
    lines_processed: int = 0
    matched_listens: int = 0
    unlinked_listens: int = 0
    skipped_completed: bool = False


class PopularityStore(Protocol):
    def get_checkpoint(self, snapshot_id: str, dump_kind: str) -> tuple[int, bool]:
        ...

    def get_active_full_snapshot(self) -> str | None:
        ...

    def save_batch(
        self,
        snapshot_id: str,
        dump_kind: str,
        base_snapshot_id: str | None,
        last_line_number: int,
        completed: bool,
        counts: dict[str, int],
    ) -> None:
        ...


def recording_mbid_from_listen(listen: dict[str, Any]) -> str | None:
    """Return only the matched MusicBrainz Recording MBID, never user fields."""
    metadata = listen.get("track_metadata")
    if not isinstance(metadata, dict):
        return None

    additional_info = metadata.get("additional_info")
    mapping = metadata.get("mbid_mapping")
    candidates = []
    if isinstance(additional_info, dict):
        candidates.append(additional_info.get("recording_mbid"))
    candidates.append(metadata.get("recording_mbid"))
    if isinstance(mapping, dict):
        candidates.append(mapping.get("recording_mbid"))

    for candidate in candidates:
        mbid = clean_mbid(candidate)
        if mbid:
            return mbid
    return None


def iter_listens_from_tar_stream(
    tar_stream,
    skip_until_line: int = 0,
):
    """Stream ListenBrainz .listens JSONL members from an uncompressed tar stream."""
    found_member = False
    global_line = 0

    with tarfile.open(fileobj=tar_stream, mode="r|") as archive:
        for member in archive:
            if not member.isfile() or not member.name.endswith(".listens"):
                continue
            parts = PurePosixPath(member.name).parts
            if "listens" not in parts[:-1]:
                continue

            found_member = True
            stream = archive.extractfile(member)
            if stream is None:
                raise DumpFormatError(
                    f"Unable to read ListenBrainz member {member.name!r}."
                )
            with stream:
                for raw_line in stream:
                    global_line += 1
                    if global_line <= skip_until_line or not raw_line.strip():
                        continue
                    try:
                        payload = json.loads(raw_line)
                    except (json.JSONDecodeError, UnicodeDecodeError) as error:
                        raise DumpFormatError(
                            f"Invalid ListenBrainz JSON in {member.name!r} "
                            f"at global line {global_line}: {error}"
                        ) from error
                    if not isinstance(payload, dict):
                        raise DumpFormatError(
                            f"Expected a JSON object in {member.name!r} "
                            f"at global line {global_line}."
                        )
                    yield global_line, payload

    if not found_member:
        raise DumpFormatError(
            "No .listens files under a listens/ directory were found in the archive."
        )


def iter_listens_from_zst(archive_path: Path, skip_until_line: int = 0):
    """Open an official ListenBrainz .tar.zst archive without extracting it."""
    try:
        import zstandard
    except ImportError as error:
        raise RuntimeError(
            "Install tool/catalog_ingestion/requirements.txt to read .tar.zst dumps."
        ) from error

    with archive_path.open("rb") as compressed:
        decompressor = zstandard.ZstdDecompressor()
        with decompressor.stream_reader(compressed) as tar_stream:
            yield from iter_listens_from_tar_stream(
                tar_stream,
                skip_until_line=skip_until_line,
            )


def import_popularity_dump(
    store: PopularityStore,
    archive_path: Path,
    snapshot_id: str,
    dump_kind: str,
    base_snapshot_id: str | None = None,
    batch_size: int = 100_000,
) -> PopularityImportStats:
    if dump_kind not in {"full", "incremental"}:
        raise ValueError("dump_kind must be 'full' or 'incremental'.")
    if batch_size <= 0:
        raise ValueError("batch_size must be greater than zero.")

    active_base = store.get_active_full_snapshot()
    if dump_kind == "incremental":
        if not base_snapshot_id:
            raise ValueError("An incremental dump requires --base-snapshot-id.")
        if active_base != base_snapshot_id:
            raise ValueError(
                "The requested incremental base does not match the active full "
                f"snapshot. Active={active_base!r}, requested={base_snapshot_id!r}."
            )
    else:
        base_snapshot_id = None

    last_line, completed = store.get_checkpoint(snapshot_id, dump_kind)
    stats = PopularityImportStats(
        snapshot_id=snapshot_id,
        dump_kind=dump_kind,
    )
    if completed:
        stats.skipped_completed = True
        return stats

    counts: Counter[str] = Counter()
    batch_lines = 0
    checkpoint_line = last_line

    def flush(is_completed: bool) -> None:
        nonlocal counts, batch_lines
        store.save_batch(
            snapshot_id=snapshot_id,
            dump_kind=dump_kind,
            base_snapshot_id=base_snapshot_id,
            last_line_number=checkpoint_line,
            completed=is_completed,
            counts=dict(counts),
        )
        counts = Counter()
        batch_lines = 0

    for line_number, listen in iter_listens_from_zst(
        archive_path,
        skip_until_line=last_line,
    ):
        checkpoint_line = line_number
        batch_lines += 1
        stats.lines_processed += 1

        recording_mbid = recording_mbid_from_listen(listen)
        if recording_mbid:
            counts[recording_mbid] += 1
            stats.matched_listens += 1
        else:
            # Deliberately discard the raw event. No username, timestamp,
            # artist text or track title is persisted by this importer.
            stats.unlinked_listens += 1

        if batch_lines >= batch_size:
            flush(is_completed=False)

    # The checkpoint and the final full-snapshot activation are committed
    # atomically with the final aggregate batch.
    flush(is_completed=True)
    return stats


class PostgresListenBrainzStore:
    """Stores only per-recording aggregates and import checkpoints."""

    def __init__(self, connection: Any):
        self.connection = connection

    @classmethod
    def connect(cls, database_url: str) -> "PostgresListenBrainzStore":
        try:
            import psycopg
        except ImportError as error:
            raise RuntimeError(
                "Install tool/catalog_ingestion/requirements.txt to use PostgreSQL."
            ) from error
        return cls(psycopg.connect(database_url))

    def ensure_schema(self) -> None:
        schema = Path(__file__).with_name("schema.sql").read_text(
            encoding="utf-8"
        )
        with self.connection.transaction():
            self.connection.execute(schema)

    def get_checkpoint(self, snapshot_id: str, dump_kind: str) -> tuple[int, bool]:
        row = self.connection.execute(
            """
            SELECT last_line_number, completed
            FROM aurel_listenbrainz_import_checkpoints
            WHERE snapshot_id = %s AND dump_kind = %s
            """,
            (snapshot_id, dump_kind),
        ).fetchone()
        if row is None:
            return 0, False
        return int(row[0]), bool(row[1])

    def get_active_full_snapshot(self) -> str | None:
        row = self.connection.execute(
            """
            SELECT active_full_snapshot_id
            FROM aurel_listenbrainz_catalog_state
            WHERE state_key = 'public-listens'
            """
        ).fetchone()
        return str(row[0]) if row and row[0] else None

    def save_batch(
        self,
        snapshot_id: str,
        dump_kind: str,
        base_snapshot_id: str | None,
        last_line_number: int,
        completed: bool,
        counts: dict[str, int],
    ) -> None:
        if dump_kind == "full":
            table = "aurel_listenbrainz_full_popularity"
            conflict_columns = "snapshot_id, recording_mbid"
            insert_columns = "snapshot_id, recording_mbid, listen_count"
            rows = [
                (snapshot_id, mbid, count)
                for mbid, count in counts.items()
            ]
        elif dump_kind == "incremental":
            table = "aurel_listenbrainz_incremental_popularity"
            conflict_columns = "incremental_snapshot_id, recording_mbid"
            insert_columns = (
                "incremental_snapshot_id, base_snapshot_id, recording_mbid, listen_count"
            )
            rows = [
                (snapshot_id, base_snapshot_id, mbid, count)
                for mbid, count in counts.items()
            ]
        else:
            raise ValueError(f"Unsupported ListenBrainz dump kind: {dump_kind}")

        with self.connection.transaction():
            with self.connection.cursor() as cursor:
                if dump_kind == "incremental":
                    cursor.execute(
                        """
                        SELECT active_full_snapshot_id
                        FROM aurel_listenbrainz_catalog_state
                        WHERE state_key = 'public-listens'
                        FOR SHARE
                        """
                    )
                    active_row = cursor.fetchone()
                    active_snapshot = (
                        str(active_row[0]) if active_row and active_row[0] else None
                    )
                    if active_snapshot != base_snapshot_id:
                        raise RuntimeError(
                            "ListenBrainz base snapshot changed during import; "
                            "discard this batch and start against the new full snapshot."
                        )

                if rows:
                    if dump_kind == "full":
                        cursor.executemany(
                            f"""
                            INSERT INTO {table} ({insert_columns})
                            VALUES (%s, %s, %s)
                            ON CONFLICT ({conflict_columns}) DO UPDATE SET
                                listen_count = {table}.listen_count + EXCLUDED.listen_count
                            """,
                            rows,
                        )
                    else:
                        cursor.executemany(
                            f"""
                            INSERT INTO {table} ({insert_columns})
                            VALUES (%s, %s, %s, %s)
                            ON CONFLICT ({conflict_columns}) DO UPDATE SET
                                listen_count = {table}.listen_count + EXCLUDED.listen_count
                            """,
                            rows,
                        )

                cursor.execute(
                    """
                    INSERT INTO aurel_listenbrainz_import_checkpoints
                        (snapshot_id, dump_kind, base_snapshot_id,
                         last_line_number, completed, updated_at)
                    VALUES (%s, %s, %s, %s, %s, now())
                    ON CONFLICT (snapshot_id, dump_kind) DO UPDATE SET
                        base_snapshot_id = EXCLUDED.base_snapshot_id,
                        last_line_number = EXCLUDED.last_line_number,
                        completed = EXCLUDED.completed,
                        updated_at = now()
                    """,
                    (
                        snapshot_id,
                        dump_kind,
                        base_snapshot_id,
                        last_line_number,
                        completed,
                    ),
                )

                if dump_kind == "full" and completed:
                    cursor.execute(
                        """
                        INSERT INTO aurel_listenbrainz_catalog_state
                            (state_key, active_full_snapshot_id, updated_at)
                        VALUES ('public-listens', %s, now())
                        ON CONFLICT (state_key) DO UPDATE SET
                            active_full_snapshot_id = EXCLUDED.active_full_snapshot_id,
                            updated_at = now()
                        """,
                        (snapshot_id,),
                    )

    def close(self) -> None:
        self.connection.close()


def main() -> int:
    parser = argparse.ArgumentParser(
        description=(
            "Aggregate ListenBrainz public listens by MusicBrainz Recording MBID. "
            "Raw user-level events are never stored."
        )
    )
    parser.add_argument("--archive", type=Path, required=True)
    parser.add_argument("--snapshot-id", required=True)
    parser.add_argument("--kind", choices=("full", "incremental"), required=True)
    parser.add_argument("--base-snapshot-id")
    parser.add_argument("--batch-size", type=int, default=100_000)
    arguments = parser.parse_args()

    database_url = os.environ.get("AUREL_CATALOG_DATABASE_URL", "").strip()
    if not database_url:
        parser.error("Set AUREL_CATALOG_DATABASE_URL to a PostgreSQL connection URL.")
    if not arguments.archive.is_file():
        parser.error(f"ListenBrainz archive does not exist: {arguments.archive}")

    store = PostgresListenBrainzStore.connect(database_url)
    try:
        store.ensure_schema()
        stats = import_popularity_dump(
            store,
            arguments.archive,
            snapshot_id=arguments.snapshot_id,
            dump_kind=arguments.kind,
            base_snapshot_id=arguments.base_snapshot_id,
            batch_size=arguments.batch_size,
        )
        print(json.dumps(asdict(stats), ensure_ascii=False, indent=2))
    finally:
        store.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())


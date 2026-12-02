from __future__ import annotations

import argparse
import json
import os
import tarfile
from collections import Counter
from dataclasses import asdict, dataclass
from datetime import date, datetime, timedelta, timezone
from pathlib import Path, PurePosixPath
from typing import Any, Protocol

from tool.catalog_ingestion.musicbrainz_jsonl_importer import clean_mbid, DumpFormatError


RECENT_POPULARITY_WINDOW_DAYS = 90


@dataclass(slots=True)
class PopularityImportStats:
    snapshot_id: str
    dump_kind: str
    window_end_date: str
    lines_processed: int = 0
    matched_listens: int = 0
    unlinked_listens: int = 0
    recent_window_listens: int = 0
    invalid_timestamps: int = 0
    skipped_completed: bool = False
    activated_full_snapshot: bool = False


class PopularityStore(Protocol):
    def get_checkpoint(
        self,
        snapshot_id: str,
        dump_kind: str,
    ) -> tuple[int, bool, date | None]:
        ...

    def get_active_full_state(
        self,
    ) -> tuple[str | None, date | None, date | None]:
        ...

    def save_batch(
        self,
        snapshot_id: str,
        dump_kind: str,
        base_snapshot_id: str | None,
        window_end_date: date,
        last_line_number: int,
        completed: bool,
        counts: dict[str, int],
        daily_counts: dict[tuple[str, date], int],
    ) -> bool:
        ...


def parse_window_end_date(value: str | date) -> date:
    if isinstance(value, date) and not isinstance(value, datetime):
        return value
    try:
        return date.fromisoformat(str(value))
    except ValueError as error:
        raise ValueError("window_end_date must be an ISO UTC date (YYYY-MM-DD).") from error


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

    # A listen may carry the same match in several metadata locations. If
    # multiple valid fields disagree, do not guess which recording received
    # the listen: dropping one ambiguous event is safer than corrupting
    # popularity rankings for two different recordings.
    matched_mbids = {
        mbid
        for candidate in candidates
        if (mbid := clean_mbid(candidate)) is not None
    }
    if len(matched_mbids) != 1:
        return None
    return next(iter(matched_mbids))


def listen_date_from_listen(listen: dict[str, Any]) -> date | None:
    """Convert ListenBrainz's UTC Unix listened_at value into a UTC calendar day."""
    raw_timestamp = listen.get("listened_at")
    if isinstance(raw_timestamp, bool):
        return None

    # ListenBrainz listened_at is an integer Unix timestamp. Do not silently
    # truncate floating-point values or decimal strings into a different day.
    if isinstance(raw_timestamp, int):
        timestamp = raw_timestamp
    elif (
        isinstance(raw_timestamp, str)
        and raw_timestamp.strip().isascii()
        and raw_timestamp.strip().isdigit()
    ):
        timestamp = int(raw_timestamp.strip())
    else:
        return None

    if timestamp <= 0:
        return None
    try:
        return datetime.fromtimestamp(timestamp, tz=timezone.utc).date()
    except (OverflowError, OSError, ValueError):
        return None


def is_within_recent_window(event_date: date, window_end_date: date) -> bool:
    window_start = window_end_date - timedelta(
        days=RECENT_POPULARITY_WINDOW_DAYS - 1
    )
    return window_start <= event_date <= window_end_date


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
        with decompressor.stream_reader(
            compressed,
            read_across_frames=True,
        ) as tar_stream:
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
    window_end_date: str | date | None = None,
) -> PopularityImportStats:
    if dump_kind not in {"full", "incremental"}:
        raise ValueError("dump_kind must be 'full' or 'incremental'.")
    if batch_size <= 0:
        raise ValueError("batch_size must be greater than zero.")
    if window_end_date is None:
        raise ValueError("window_end_date is required for reproducible recent popularity.")
    anchor_date = parse_window_end_date(window_end_date)

    active_base, active_full_date, latest_incremental_date = (
        store.get_active_full_state()
    )
    if dump_kind == "incremental":
        if not base_snapshot_id:
            raise ValueError("An incremental dump requires --base-snapshot-id.")
        if active_base != base_snapshot_id:
            raise ValueError(
                "The requested incremental base does not match the active full "
                f"snapshot. Active={active_base!r}, requested={base_snapshot_id!r}."
            )
        if active_full_date is None:
            raise ValueError(
                "The active full snapshot has no recent-window anchor. "
                "Import a fresh full snapshot with --window-end-date first."
            )
        if anchor_date < active_full_date:
            raise ValueError(
                "An incremental window cannot predate its active full snapshot."
            )
        if latest_incremental_date and anchor_date < latest_incremental_date:
            raise ValueError(
                "This incremental dump is older than the latest imported "
                "incremental window. Import dumps in chronological order."
            )
    else:
        base_snapshot_id = None

    last_line, completed, checkpoint_date = store.get_checkpoint(
        snapshot_id,
        dump_kind,
    )
    if last_line > 0 and checkpoint_date is None:
        raise ValueError(
            "This checkpoint predates daily popularity tracking and cannot be "
            "resumed safely. Import a fresh full snapshot with a new snapshot_id."
        )
    if checkpoint_date is not None and checkpoint_date != anchor_date:
        raise ValueError(
            "The supplied window_end_date differs from the date recorded in "
            "the existing checkpoint. Resume with the original date."
        )

    stats = PopularityImportStats(
        snapshot_id=snapshot_id,
        dump_kind=dump_kind,
        window_end_date=anchor_date.isoformat(),
    )
    if completed:
        stats.skipped_completed = True
        if dump_kind == "full":
            active_snapshot, _, _ = store.get_active_full_state()
            stats.activated_full_snapshot = active_snapshot == snapshot_id
        return stats

    counts: Counter[str] = Counter()
    daily_counts: Counter[tuple[str, date]] = Counter()
    batch_lines = 0
    checkpoint_line = last_line
    snapshot_is_active = False

    def flush(is_completed: bool) -> None:
        nonlocal counts, daily_counts, batch_lines, snapshot_is_active
        snapshot_is_active = store.save_batch(
            snapshot_id=snapshot_id,
            dump_kind=dump_kind,
            base_snapshot_id=base_snapshot_id,
            window_end_date=anchor_date,
            last_line_number=checkpoint_line,
            completed=is_completed,
            counts=dict(counts),
            daily_counts=dict(daily_counts),
        )
        counts = Counter()
        daily_counts = Counter()
        batch_lines = 0

    for line_number, listen in iter_listens_from_zst(
        archive_path,
        skip_until_line=last_line,
    ):
        checkpoint_line = line_number
        batch_lines += 1
        stats.lines_processed += 1

        recording_mbid = recording_mbid_from_listen(listen)
        if not recording_mbid:
            # Discard unlinked events. No username, timestamp, artist text,
            # track title or raw listen event is persisted.
            stats.unlinked_listens += 1
        else:
            counts[recording_mbid] += 1
            stats.matched_listens += 1

            event_date = listen_date_from_listen(listen)
            if event_date is None:
                stats.invalid_timestamps += 1
            elif is_within_recent_window(event_date, anchor_date):
                daily_counts[(recording_mbid, event_date)] += 1
                stats.recent_window_listens += 1

        if batch_lines >= batch_size:
            flush(is_completed=False)

    # All-time counts and daily aggregates share one transaction with the
    # checkpoint. A full snapshot becomes active only after its final batch.
    flush(is_completed=True)
    stats.activated_full_snapshot = dump_kind == "full" and snapshot_is_active
    return stats


class PostgresListenBrainzStore:
    """Stores per-recording totals/daily aggregates and import checkpoints only."""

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
        return cls(psycopg.connect(database_url, autocommit=True))

    def ensure_schema(self) -> None:
        schema = Path(__file__).with_name("schema.sql").read_text(
            encoding="utf-8"
        )
        with self.connection.transaction():
            self.connection.execute(schema)

    def get_checkpoint(
        self,
        snapshot_id: str,
        dump_kind: str,
    ) -> tuple[int, bool, date | None]:
        row = self.connection.execute(
            """
            SELECT last_line_number, completed, window_end_date
            FROM aurel_listenbrainz_import_checkpoints
            WHERE snapshot_id = %s AND dump_kind = %s
            """,
            (snapshot_id, dump_kind),
        ).fetchone()
        if row is None:
            return 0, False, None
        checkpoint_date = row[2]
        if isinstance(checkpoint_date, datetime):
            checkpoint_date = checkpoint_date.date()
        return int(row[0]), bool(row[1]), checkpoint_date

    def get_active_full_state(
        self,
    ) -> tuple[str | None, date | None, date | None]:
        row = self.connection.execute(
            """
            SELECT
                active_full_snapshot_id,
                active_full_window_end_date,
                latest_incremental_window_end_date
            FROM aurel_listenbrainz_catalog_state
            WHERE state_key = 'public-listens'
            """
        ).fetchone()
        if row is None:
            return None, None, None

        full_date = row[1].date() if isinstance(row[1], datetime) else row[1]
        incremental_date = (
            row[2].date() if isinstance(row[2], datetime) else row[2]
        )
        return str(row[0]) if row[0] else None, full_date, incremental_date

    def save_batch(
        self,
        snapshot_id: str,
        dump_kind: str,
        base_snapshot_id: str | None,
        window_end_date: date,
        last_line_number: int,
        completed: bool,
        counts: dict[str, int],
        daily_counts: dict[tuple[str, date], int],
    ) -> bool:
        if dump_kind == "full":
            with self.connection.transaction():
                with self.connection.cursor() as cursor:
                    self._write_batch(
                        cursor,
                        snapshot_id=snapshot_id,
                        dump_kind=dump_kind,
                        base_snapshot_id=None,
                        window_end_date=window_end_date,
                        last_line_number=last_line_number,
                        completed=completed,
                        counts=counts,
                        daily_counts=daily_counts,
                    )
                    if completed:
                        cursor.execute(
                            """
                            INSERT INTO aurel_listenbrainz_catalog_state
                                (state_key, active_full_snapshot_id,
                                 active_full_window_end_date,
                                 latest_incremental_window_end_date, updated_at)
                            VALUES ('public-listens', %s, %s, NULL, now())
                            ON CONFLICT (state_key) DO UPDATE SET
                                active_full_snapshot_id = EXCLUDED.active_full_snapshot_id,
                                active_full_window_end_date = EXCLUDED.active_full_window_end_date,
                                latest_incremental_window_end_date = NULL,
                                updated_at = now()
                            WHERE aurel_listenbrainz_catalog_state.active_full_window_end_date IS NULL
                               OR EXCLUDED.active_full_window_end_date >
                                  aurel_listenbrainz_catalog_state.active_full_window_end_date
                            RETURNING active_full_snapshot_id
                            """,
                            (snapshot_id, window_end_date),
                        )
                        activated_row = cursor.fetchone()
                        if activated_row is not None:
                            return True
                        cursor.execute(
                            """
                            SELECT active_full_snapshot_id
                            FROM aurel_listenbrainz_catalog_state
                            WHERE state_key = 'public-listens'
                            """
                        )
                        active_row = cursor.fetchone()
                        return bool(active_row and str(active_row[0]) == snapshot_id)
            return False

        with self.connection.transaction():
            with self.connection.cursor() as cursor:
                cursor.execute(
                    """
                    SELECT active_full_snapshot_id, active_full_window_end_date,
                           latest_incremental_window_end_date
                    FROM aurel_listenbrainz_catalog_state
                    WHERE state_key = 'public-listens'
                    FOR UPDATE
                    """
                )
                active_row = cursor.fetchone()
                active_snapshot = (
                    str(active_row[0]) if active_row and active_row[0] else None
                )
                active_date = active_row[1] if active_row else None
                latest_date = active_row[2] if active_row else None
                if isinstance(active_date, datetime):
                    active_date = active_date.date()
                if isinstance(latest_date, datetime):
                    latest_date = latest_date.date()

                if active_snapshot != base_snapshot_id:
                    raise RuntimeError(
                        "ListenBrainz base snapshot changed during import; "
                        "discard this batch and start against the new full snapshot."
                    )
                if active_date is None:
                    raise RuntimeError(
                        "Active full snapshot has no recent-window anchor. "
                        "Re-import a full snapshot before applying incrementals."
                    )
                if window_end_date < active_date:
                    raise RuntimeError(
                        "Incremental popularity window predates its full snapshot."
                    )
                if latest_date and window_end_date < latest_date:
                    raise RuntimeError(
                        "Out-of-order ListenBrainz incremental batch rejected."
                    )

                self._write_batch(
                    cursor,
                    snapshot_id=snapshot_id,
                    dump_kind=dump_kind,
                    base_snapshot_id=base_snapshot_id,
                    window_end_date=window_end_date,
                    last_line_number=last_line_number,
                    completed=completed,
                    counts=counts,
                    daily_counts=daily_counts,
                )
                cursor.execute(
                    """
                    UPDATE aurel_listenbrainz_catalog_state
                    SET latest_incremental_window_end_date =
                        GREATEST(
                            COALESCE(latest_incremental_window_end_date, %s),
                            %s
                        ),
                        updated_at = now()
                    WHERE state_key = 'public-listens'
                    """,
                    (window_end_date, window_end_date),
                )
        return False

    def _write_batch(
        self,
        cursor,
        snapshot_id: str,
        dump_kind: str,
        base_snapshot_id: str | None,
        window_end_date: date,
        last_line_number: int,
        completed: bool,
        counts: dict[str, int],
        daily_counts: dict[tuple[str, date], int],
    ) -> None:
        if dump_kind == "full":
            if counts:
                cursor.executemany(
                    """
                    INSERT INTO aurel_listenbrainz_full_popularity
                        (snapshot_id, recording_mbid, listen_count)
                    VALUES (%s, %s, %s)
                    ON CONFLICT (snapshot_id, recording_mbid) DO UPDATE SET
                        listen_count =
                            aurel_listenbrainz_full_popularity.listen_count
                            + EXCLUDED.listen_count
                    """,
                    [
                        (snapshot_id, mbid, count)
                        for mbid, count in counts.items()
                    ],
                )
            if daily_counts:
                cursor.executemany(
                    """
                    INSERT INTO aurel_listenbrainz_full_daily_popularity
                        (snapshot_id, recording_mbid, listen_date, listen_count)
                    VALUES (%s, %s, %s, %s)
                    ON CONFLICT (snapshot_id, recording_mbid, listen_date)
                    DO UPDATE SET
                        listen_count =
                            aurel_listenbrainz_full_daily_popularity.listen_count
                            + EXCLUDED.listen_count
                    """,
                    [
                        (snapshot_id, mbid, event_date, count)
                        for (mbid, event_date), count in daily_counts.items()
                    ],
                )
        elif dump_kind == "incremental":
            if counts:
                cursor.executemany(
                    """
                    INSERT INTO aurel_listenbrainz_incremental_popularity
                        (incremental_snapshot_id, base_snapshot_id,
                         recording_mbid, listen_count)
                    VALUES (%s, %s, %s, %s)
                    ON CONFLICT (incremental_snapshot_id, recording_mbid)
                    DO UPDATE SET
                        listen_count =
                            aurel_listenbrainz_incremental_popularity.listen_count
                            + EXCLUDED.listen_count
                    """,
                    [
                        (snapshot_id, base_snapshot_id, mbid, count)
                        for mbid, count in counts.items()
                    ],
                )
            if daily_counts:
                cursor.executemany(
                    """
                    INSERT INTO aurel_listenbrainz_incremental_daily_popularity
                        (incremental_snapshot_id, base_snapshot_id,
                         recording_mbid, listen_date, listen_count)
                    VALUES (%s, %s, %s, %s, %s)
                    ON CONFLICT
                        (incremental_snapshot_id, recording_mbid, listen_date)
                    DO UPDATE SET
                        listen_count =
                            aurel_listenbrainz_incremental_daily_popularity.listen_count
                            + EXCLUDED.listen_count
                    """,
                    [
                        (snapshot_id, base_snapshot_id, mbid, event_date, count)
                        for (mbid, event_date), count in daily_counts.items()
                    ],
                )
        else:
            raise ValueError(f"Unsupported ListenBrainz dump kind: {dump_kind}")

        cursor.execute(
            """
            INSERT INTO aurel_listenbrainz_import_checkpoints
                (snapshot_id, dump_kind, base_snapshot_id, window_end_date,
                 last_line_number, completed, updated_at)
            VALUES (%s, %s, %s, %s, %s, %s, now())
            ON CONFLICT (snapshot_id, dump_kind) DO UPDATE SET
                base_snapshot_id = EXCLUDED.base_snapshot_id,
                window_end_date = EXCLUDED.window_end_date,
                last_line_number = EXCLUDED.last_line_number,
                completed = EXCLUDED.completed,
                updated_at = now()
            """,
            (
                snapshot_id,
                dump_kind,
                base_snapshot_id,
                window_end_date,
                last_line_number,
                completed,
            ),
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
    parser.add_argument(
        "--window-end-date",
        required=True,
        help="UTC date represented by the end of this full or incremental dump (YYYY-MM-DD).",
    )
    parser.add_argument("--batch-size", type=int, default=100_000)
    arguments = parser.parse_args()

    try:
        anchor_date = parse_window_end_date(arguments.window_end_date)
    except ValueError as error:
        parser.error(str(error))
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
            window_end_date=anchor_date,
        )
        from tool.catalog_ingestion.refresh_popularity_rankings import (
            refresh_popularity_views,
        )

        refreshed_views = refresh_popularity_views(store.connection)
        result = asdict(stats)
        result["ranked_popularity_views_refreshed"] = refreshed_views
        print(json.dumps(result, ensure_ascii=False, indent=2))
    finally:
        store.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

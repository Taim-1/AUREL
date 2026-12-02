"""Read-only integrity audit for AUREL's imported metadata catalogue.

This command never mutates the database. It checks active snapshot state,
entity references, identifier quality, popularity coverage and rights counters
before a new metadata snapshot is exported or promoted to a deployment.
"""
from __future__ import annotations

import argparse
import json
import os
from datetime import date, datetime
from typing import Any


MUSICBRAINZ_STATE_SQL = """
    SELECT
        state.active_snapshot_id,
        snapshot.activated_at,
        COUNT(DISTINCT checkpoint.dump_kind)
            FILTER (WHERE checkpoint.completed) AS completed_entity_dumps
    FROM aurel_mb_catalog_state AS state
    LEFT JOIN aurel_mb_catalog_snapshots AS snapshot
      ON snapshot.snapshot_id = state.active_snapshot_id
    LEFT JOIN aurel_catalog_import_checkpoints AS checkpoint
      ON checkpoint.snapshot_id = state.active_snapshot_id
     AND checkpoint.dump_kind IN ('artist', 'recording', 'release')
    WHERE state.state_key = 'musicbrainz-core'
    GROUP BY state.active_snapshot_id, snapshot.activated_at
"""

LISTENBRAINZ_STATE_SQL = """
    SELECT
        state.active_full_snapshot_id,
        state.active_full_window_end_date,
        COALESCE((
            SELECT checkpoint.completed
            FROM aurel_listenbrainz_import_checkpoints AS checkpoint
            WHERE checkpoint.snapshot_id = state.active_full_snapshot_id
              AND checkpoint.dump_kind = 'full'
        ), FALSE) AS full_snapshot_complete,
        state.latest_incremental_window_end_date
    FROM aurel_listenbrainz_catalog_state AS state
    WHERE state.state_key = 'public-listens'
"""

CANONICAL_STATE_SQL = """
    SELECT
        state.active_snapshot_id,
        checkpoint.completed,
        checkpoint.last_line_number
    FROM aurel_mb_canonical_catalog_state AS state
    LEFT JOIN aurel_mb_canonical_import_checkpoints AS checkpoint
      ON checkpoint.snapshot_id = state.active_snapshot_id
    WHERE state.state_key = 'recording-canonical'
"""

CATALOGUE_QUALITY_SQL = """
    SELECT
        (SELECT COUNT(*) FROM aurel_mb_recordings_current)::BIGINT
            AS unique_metadata_recordings,
        (SELECT COUNT(*) FROM aurel_mb_artists_current)::BIGINT
            AS indexed_artists,
        (SELECT COUNT(*) FROM aurel_mb_release_track_appearances_current)::BIGINT
            AS release_track_appearances,
        (
            SELECT COUNT(*)
            FROM aurel_mb_recordings_current AS recording
            WHERE recording.mbid !~*
                '^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$'
        )::BIGINT AS malformed_recording_mbids,
        (
            SELECT COUNT(*)
            FROM aurel_mb_recordings_current AS recording
            CROSS JOIN LATERAL unnest(recording.isrcs) AS isrc(value)
            WHERE isrc.value !~ '^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$'
        )::BIGINT AS malformed_isrcs,
        (
            SELECT COUNT(*)
            FROM aurel_mb_recordings_current AS recording
            CROSS JOIN LATERAL unnest(recording.artist_mbids) AS artist_ref(mbid)
            LEFT JOIN aurel_mb_artists_current AS artist
              ON artist.mbid = artist_ref.mbid
            WHERE artist.mbid IS NULL
        )::BIGINT AS unresolved_artist_references,
        (
            SELECT COUNT(*)
            FROM aurel_listenbrainz_canonical_recording_popularity AS popularity
            LEFT JOIN aurel_mb_recordings_current AS recording
              ON recording.mbid = popularity.canonical_recording_mbid
            WHERE recording.mbid IS NULL
        )::BIGINT AS popularity_without_active_recording,
        (
            SELECT COUNT(*)
            FROM aurel_catalog_playback_candidates AS candidate
            LEFT JOIN aurel_mb_recordings_current AS recording
              ON recording.mbid = candidate.recording_mbid
            WHERE recording.mbid IS NULL
        )::BIGINT AS rights_candidates_outside_active_snapshot,
        (SELECT COUNT(*) FROM aurel_listenbrainz_canonical_recording_popularity)::BIGINT
            AS popularity_backed_recordings,
        (SELECT COUNT(*) FROM aurel_catalog_playable_recordings)::BIGINT
            AS currently_playable_recordings,
        (SELECT COUNT(*) FROM aurel_catalog_downloadable_recordings)::BIGINT
            AS currently_downloadable_recordings
"""


def _fetch_one(connection: Any, query: str) -> Any:
    """Execute one fixed read-only audit query and return its first row."""
    return connection.execute(query).fetchone()


def _json_value(value: Any) -> Any:
    if isinstance(value, (datetime, date)):
        return value.isoformat()
    return value


def _count(value: Any) -> int:
    if isinstance(value, bool):
        return 0
    try:
        parsed = int(value)
    except (TypeError, ValueError, OverflowError):
        return 0
    return parsed if parsed >= 0 else 0


def run_catalogue_audit(connection: Any) -> dict[str, Any]:
    """Collect a bounded snapshot and integrity report without writing data."""
    musicbrainz_row = _fetch_one(connection, MUSICBRAINZ_STATE_SQL)
    listenbrainz_row = _fetch_one(connection, LISTENBRAINZ_STATE_SQL)
    canonical_row = _fetch_one(connection, CANONICAL_STATE_SQL)
    quality_row = _fetch_one(connection, CATALOGUE_QUALITY_SQL)

    errors: list[str] = []
    warnings: list[str] = []

    musicbrainz = None
    if musicbrainz_row is None:
        errors.append("No active complete MusicBrainz core snapshot is configured.")
    else:
        snapshot_id, activated_at, completed_dumps = musicbrainz_row
        completed_dumps = _count(completed_dumps)
        musicbrainz = {
            "active_snapshot_id": snapshot_id,
            "activated_at": _json_value(activated_at),
            "completed_entity_dumps": completed_dumps,
            "required_entity_dumps": 3,
        }
        if completed_dumps != 3 or activated_at is None:
            errors.append(
                "The active MusicBrainz snapshot is not backed by all three "
                "completed Artist, Recording and Release dumps."
            )

    listenbrainz = None
    if listenbrainz_row is None:
        warnings.append("No active ListenBrainz full popularity snapshot is configured.")
    else:
        full_id, full_date, full_complete, incremental_date = listenbrainz_row
        listenbrainz = {
            "active_full_snapshot_id": full_id,
            "full_window_end_date": _json_value(full_date),
            "full_snapshot_complete": bool(full_complete),
            "latest_incremental_window_end_date": _json_value(incremental_date),
        }
        if not full_complete:
            warnings.append(
                "The active ListenBrainz base snapshot has no completed full-import checkpoint."
            )

    canonical = None
    if canonical_row is None:
        warnings.append("No active MusicBrainz canonical-recording map is configured.")
    else:
        canonical_id, completed, last_line = canonical_row
        canonical = {
            "active_snapshot_id": canonical_id,
            "completed": bool(completed),
            "last_line_number": _count(last_line),
        }
        if not completed:
            warnings.append(
                "The active canonical-recording map is not marked complete."
            )

    if quality_row is None:
        errors.append("The catalogue integrity query returned no result.")
        quality = {}
    else:
        fields = (
            "unique_metadata_recordings",
            "indexed_artists",
            "release_track_appearances",
            "malformed_recording_mbids",
            "malformed_isrcs",
            "unresolved_artist_references",
            "popularity_without_active_recording",
            "rights_candidates_outside_active_snapshot",
            "popularity_backed_recordings",
            "currently_playable_recordings",
            "currently_downloadable_recordings",
        )
        quality = {field: _count(value) for field, value in zip(fields, quality_row)}

        for field in (
            "malformed_recording_mbids",
            "malformed_isrcs",
            "unresolved_artist_references",
            "popularity_without_active_recording",
            "rights_candidates_outside_active_snapshot",
        ):
            if quality[field] > 0:
                warnings.append(
                    f"{quality[field]} catalogue rows failed the {field} integrity check."
                )

        if quality["unique_metadata_recordings"] == 0:
            errors.append("The active MusicBrainz metadata snapshot contains no recordings.")

    status = "blocked" if errors else "attention" if warnings else "healthy"
    return {
        "status": status,
        "read_only": True,
        "musicbrainz": musicbrainz,
        "listenbrainz": listenbrainz,
        "canonical_recordings": canonical,
        "catalogue": quality,
        "errors": errors,
        "warnings": warnings,
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Audit AUREL's active metadata and popularity snapshots without writing data."
    )
    parser.add_argument(
        "--database-url",
        default=os.environ.get("AUREL_CATALOG_DATABASE_URL", ""),
        help="PostgreSQL URL; defaults to AUREL_CATALOG_DATABASE_URL.",
    )
    parser.add_argument(
        "--fail-on-warning",
        action="store_true",
        help="Return exit code 1 when the report contains warnings.",
    )
    arguments = parser.parse_args(argv)
    database_url = arguments.database_url.strip()
    if not database_url:
        parser.error("Set AUREL_CATALOG_DATABASE_URL or pass --database-url.")

    try:
        import psycopg
    except ImportError as error:
        raise SystemExit(
            "Install tool/catalog_ingestion/requirements.txt first."
        ) from error

    # Enforce read-only mode at the PostgreSQL session level as a second guard.
    with psycopg.connect(
        database_url,
        autocommit=True,
        kwargs={"options": "-c default_transaction_read_only=on"},
    ) as connection:
        report = run_catalogue_audit(connection)

    print(json.dumps(report, ensure_ascii=False, indent=2))
    if report["errors"]:
        return 2
    if arguments.fail_on_warning and report["warnings"]:
        return 1
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

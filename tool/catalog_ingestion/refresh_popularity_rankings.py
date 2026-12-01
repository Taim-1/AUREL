"""Refresh AUREL's indexed ListenBrainz popularity rankings.

Run after a MusicBrainz or ListenBrainz snapshot import and at least daily so
the rolling 30-day and 90-day windows advance. Uses concurrent refresh after
the materialized views have been initialized. It does not import user data or
modify song/audio records.
"""
from __future__ import annotations

import argparse
import json
import os
from typing import Any

VIEW_NAMES = (
    "aurel_listenbrainz_ranked_recording_popularity",
    "aurel_listenbrainz_ranked_recording_popularity_30d",
    "aurel_listenbrainz_ranked_recording_popularity_90d",
)


def refresh_popularity_views(connection: Any) -> list[str]:
    """Refresh all pre-ranked popularity views with low read interruption.

    The caller must provide an autocommit connection because PostgreSQL does
    not permit REFRESH MATERIALIZED VIEW CONCURRENTLY inside a transaction.
    All identifiers are fixed constants, never supplied by a caller.
    """
    rows = connection.execute(
        """
        SELECT matviewname, ispopulated
        FROM pg_matviews
        WHERE schemaname = current_schema()
          AND matviewname = ANY(%s)
        """,
        (list(VIEW_NAMES),),
    ).fetchall()
    states = {name: bool(populated) for name, populated in rows}
    missing = [name for name in VIEW_NAMES if name not in states]
    if missing:
        raise RuntimeError(
            "AUREL popularity materialized views are missing. "
            "Apply tool/catalog_ingestion/schema.sql first: "
            + ", ".join(missing)
        )

    refreshed: list[str] = []
    for name in VIEW_NAMES:
        concurrently = states[name]
        mode = "CONCURRENTLY " if concurrently else ""
        connection.execute(f"REFRESH MATERIALIZED VIEW {mode}{name}")
        refreshed.append(name)
    return refreshed


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(
        description="Refresh AUREL's indexed ListenBrainz popularity rankings."
    )
    parser.add_argument(
        "--database-url",
        default=os.environ.get("AUREL_CATALOG_DATABASE_URL", ""),
        help="Database URL; defaults to AUREL_CATALOG_DATABASE_URL.",
    )
    args = parser.parse_args(argv)
    database_url = args.database_url.strip()
    if not database_url:
        parser.error(
            "Set AUREL_CATALOG_DATABASE_URL or pass --database-url."
        )

    try:
        import psycopg
    except ImportError as error:
        raise SystemExit(
            "Install tool/catalog_ingestion/requirements.txt first."
        ) from error

    # Concurrent refresh must execute outside a transaction block.
    with psycopg.connect(database_url, autocommit=True) as connection:
        refreshed = refresh_popularity_views(connection)

    print(
        json.dumps(
            {"refreshed_views": refreshed, "count": len(refreshed)},
            ensure_ascii=False,
        )
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

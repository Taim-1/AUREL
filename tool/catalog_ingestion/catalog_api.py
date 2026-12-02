"""Read-only HTTP API for AUREL's remote recording metadata index."""
from __future__ import annotations

import base64
import binascii
import json
import logging
import re
import os
import threading
from dataclasses import dataclass
from decimal import Decimal, InvalidOperation
from typing import Any

from fastapi import FastAPI, HTTPException, Query, Request
from psycopg.rows import dict_row
from psycopg_pool import ConnectionPool

logger = logging.getLogger(__name__)

_MUSICBRAINZ_RECORDING_MBID = re.compile(
    r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$"
)
_CURSOR_TOKEN = re.compile(r"^[A-Za-z0-9_-]+$")


@dataclass(frozen=True)
class SearchCursor:
    rank_score: str
    recording_mbid: str
    query: str


def _normalize_query(value: str) -> str:
    return " ".join(value.strip().split()).casefold()


def _encode_cursor(rank_score: Any, recording_mbid: str, query: str) -> str:
    score = Decimal(str(rank_score))
    normalized_mbid = str(recording_mbid).strip().lower()
    if not score.is_finite() or score < 0:
        raise ValueError("Invalid catalogue rank score.")
    if not _MUSICBRAINZ_RECORDING_MBID.fullmatch(normalized_mbid):
        raise ValueError("Invalid MusicBrainz recording identifier.")
    payload = {
        "v": 1,
        "q": _normalize_query(query),
        "r": format(score, "f"),
        "id": normalized_mbid,
    }
    encoded = base64.urlsafe_b64encode(
        json.dumps(payload, separators=(",", ":"), ensure_ascii=True).encode()
    )
    return encoded.rstrip(b"=").decode("ascii")


def _decode_cursor(value: str, query: str) -> SearchCursor:
    if len(value) > 1024 or not _CURSOR_TOKEN.fullmatch(value):
        raise ValueError("Invalid catalogue cursor.")
    try:
        padded = value + ("=" * (-len(value) % 4))
        decoded = base64.b64decode(
            padded.encode("ascii"),
            altchars=b"-_",
            validate=True,
        )
        payload = json.loads(decoded)
        if not isinstance(payload, dict) or payload.get("v") != 1:
            raise ValueError("Invalid cursor version.")
        if payload.get("q") != _normalize_query(query):
            raise ValueError("Cursor belongs to a different search.")
        score = Decimal(str(payload.get("r")))
        if not score.is_finite() or score < 0:
            raise ValueError("Invalid cursor rank.")
        raw_recording_mbid = payload.get("id")
        if not isinstance(raw_recording_mbid, str):
            raise ValueError("Invalid recording identifier.")
        recording_mbid = raw_recording_mbid.strip().lower()
        if not _MUSICBRAINZ_RECORDING_MBID.fullmatch(recording_mbid):
            raise ValueError("Invalid recording identifier.")
        return SearchCursor(
            rank_score=format(score, "f"),
            recording_mbid=recording_mbid,
            query=_normalize_query(query),
        )
    except (
        ValueError,
        TypeError,
        KeyError,
        json.JSONDecodeError,
        UnicodeDecodeError,
        binascii.Error,
        InvalidOperation,
    ) as error:
        raise ValueError("Invalid catalogue cursor.") from error


def create_app(pool: ConnectionPool | None = None) -> FastAPI:
    app = FastAPI(
        title="AUREL Catalog API",
        version="1.0.0",
        description="Read-only metadata search; audio is served by approved providers.",
    )
    app.state.pool = pool
    app.state.pool_lock = threading.Lock()
    app.state.owns_pool = pool is None

    def get_pool(request: Request) -> ConnectionPool:
        current = request.app.state.pool
        if current is not None:
            return current

        database_url = os.environ.get("AUREL_CATALOG_DATABASE_URL", "").strip()
        if not database_url:
            raise HTTPException(
                status_code=503,
                detail="Remote catalogue database is not configured.",
            )

        with request.app.state.pool_lock:
            current = request.app.state.pool
            if current is None:
                try:
                    current = ConnectionPool(
                        conninfo=database_url,
                        min_size=1,
                        max_size=10,
                        timeout=10,
                        open=False,
                        kwargs={"options": "-c default_transaction_read_only=on"},
                    )
                    current.open(wait=True)
                    request.app.state.pool = current
                except Exception as error:
                    logger.exception("Could not open the AUREL catalogue pool.")
                    raise HTTPException(
                        status_code=503,
                        detail="Remote catalogue is temporarily unavailable.",
                    ) from error
        return current

    @app.get("/healthz")
    def health(request: Request) -> dict[str, str]:
        pool_instance = get_pool(request)
        try:
            with pool_instance.connection() as connection:
                connection.execute("SELECT 1")
        except Exception as error:
            logger.exception("AUREL catalogue health check failed.")
            raise HTTPException(
                status_code=503,
                detail="Remote catalogue is temporarily unavailable.",
            ) from error
        return {"status": "ok", "service": "aurel-catalog-metadata"}

    @app.get("/v1/catalog/search")
    def search(
        request: Request,
        q: str = Query(..., min_length=1, max_length=200),
        limit: int = Query(50, ge=1, le=50),
        cursor: str | None = Query(None, max_length=1024),
    ) -> dict[str, Any]:
        normalized = _normalize_query(q)
        if not normalized:
            raise HTTPException(status_code=422, detail="Search query is empty.")

        cursor_state: SearchCursor | None = None
        if cursor:
            try:
                cursor_state = _decode_cursor(cursor, normalized)
            except ValueError as error:
                raise HTTPException(status_code=400, detail=str(error)) from error

        search_sql = """
            WITH query_terms AS (
                SELECT plainto_tsquery('simple', %s) AS terms
            ),
            matched AS (
                SELECT
                    recording.mbid,
                    recording.title,
                    recording.artist_credit,
                    recording.length_ms,
                    recording.isrcs,
                    recording.first_release_date,
                    recording.disambiguation,
                    recording.snapshot_id,
                    CASE
                        WHEN upper(%s) = ANY(recording.isrcs)
                            THEN 1.0::numeric
                        ELSE round(
                            ts_rank_cd(
                                to_tsvector(
                                    'simple',
                                    coalesce(recording.title, '') || ' ' ||
                                    coalesce(recording.artist_credit, '')
                                ),
                                query_terms.terms
                            )::numeric,
                            12
                        )
                    END AS rank_score
                FROM aurel_mb_recordings_current AS recording
                CROSS JOIN query_terms
                WHERE
                    to_tsvector(
                        'simple',
                        coalesce(recording.title, '') || ' ' ||
                        coalesce(recording.artist_credit, '')
                    ) @@ query_terms.terms
                    OR upper(%s) = ANY(recording.isrcs)
            )
            SELECT
                mbid, title, artist_credit, length_ms, isrcs,
                first_release_date, disambiguation, snapshot_id, rank_score
            FROM matched
            WHERE
                %s::numeric IS NULL
                OR rank_score < %s::numeric
                OR (rank_score = %s::numeric AND mbid > %s::text)
            ORDER BY rank_score DESC, mbid ASC
            LIMIT %s
        """
        cursor_rank = cursor_state.rank_score if cursor_state else None
        cursor_mbid = cursor_state.recording_mbid if cursor_state else None
        parameters = (
            normalized,
            normalized.upper(),
            normalized.upper(),
            cursor_rank,
            cursor_rank,
            cursor_rank,
            cursor_mbid,
            limit + 1,
        )

        try:
            with get_pool(request).connection() as connection:
                with connection.cursor(row_factory=dict_row) as db_cursor:
                    db_cursor.execute(search_sql, parameters)
                    rows = db_cursor.fetchall()
        except HTTPException:
            raise
        except Exception as error:
            logger.exception("AUREL catalogue search failed.")
            raise HTTPException(
                status_code=503,
                detail="Remote catalogue search is temporarily unavailable.",
            ) from error

        has_more = len(rows) > limit
        page_rows = rows[:limit]
        items = [
            {
                "mbid": row["mbid"],
                "title": row["title"],
                "artist_credit": row["artist_credit"],
                "length_ms": row["length_ms"],
                "isrcs": row["isrcs"] or [],
                "first_release_date": row["first_release_date"],
                "disambiguation": row["disambiguation"],
                "snapshot_id": row["snapshot_id"],
            }
            for row in page_rows
        ]

        next_cursor = None
        if has_more and page_rows:
            last = page_rows[-1]
            next_cursor = _encode_cursor(last["rank_score"], last["mbid"], normalized)

        return {
            "items": items,
            "next_cursor": next_cursor,
            "returned": len(items),
            "catalogue": "metadata-only",
        }


    @app.get("/v1/catalog/popular")
    def popular(
        request: Request,
        window: str = Query("all_time", pattern="^(all_time|30d|90d)$"),
        limit: int = Query(50, ge=1, le=50),
        cursor: str | None = Query(None, max_length=1024),
    ) -> dict[str, Any]:
        # View names and columns come only from this fixed allowlist. No
        # caller-supplied SQL identifiers enter the query.
        popularity_sources = {
            "all_time": (
                "aurel_listenbrainz_ranked_recording_popularity",
                "listen_count",
            ),
            "30d": (
                "aurel_listenbrainz_ranked_recording_popularity_30d",
                "listen_events_30d",
            ),
            "90d": (
                "aurel_listenbrainz_ranked_recording_popularity_90d",
                "listen_events_90d",
            ),
        }
        source_view, source_column = popularity_sources[window]
        cursor_scope = "listenbrainz:" + window

        cursor_state: SearchCursor | None = None
        if cursor:
            try:
                cursor_state = _decode_cursor(cursor, cursor_scope)
            except ValueError as error:
                raise HTTPException(status_code=400, detail=str(error)) from error

        # ListenBrainz counts represent activity in its public community.
        # They are not worldwide streaming counts and are never added to song
        # totals. Ranked views expose canonical representative MBIDs so source
        # variants are rolled up once without rewriting source recording IDs.
        popular_sql = f"""
            WITH popularity AS (
                SELECT recording_mbid, {source_column} AS listen_count
                FROM {source_view}
            )
            SELECT
                recording.mbid,
                recording.title,
                recording.artist_credit,
                recording.length_ms,
                recording.isrcs,
                recording.first_release_date,
                recording.disambiguation,
                recording.snapshot_id,
                popularity.listen_count,
                popularity.source_recording_variants
            FROM popularity
            JOIN aurel_mb_recordings_current AS recording
              ON recording.mbid = popularity.recording_mbid
            WHERE
                popularity.listen_count > 0
                AND (
                    %s::numeric IS NULL
                    OR popularity.listen_count < %s::numeric
                    OR (
                        popularity.listen_count = %s::numeric
                        AND recording.mbid > %s::text
                    )
                )
            ORDER BY popularity.listen_count DESC, recording.mbid ASC
            LIMIT %s
        """
        cursor_rank = cursor_state.rank_score if cursor_state else None
        cursor_mbid = cursor_state.recording_mbid if cursor_state else None
        parameters = (
            cursor_rank,
            cursor_rank,
            cursor_rank,
            cursor_mbid,
            limit + 1,
        )

        try:
            with get_pool(request).connection() as connection:
                with connection.cursor(row_factory=dict_row) as db_cursor:
                    db_cursor.execute(popular_sql, parameters)
                    rows = db_cursor.fetchall()
        except HTTPException:
            raise
        except Exception as error:
            logger.exception("AUREL catalogue popularity query failed.")
            raise HTTPException(
                status_code=503,
                detail="Catalogue popularity is temporarily unavailable.",
            ) from error

        has_more = len(rows) > limit
        page_rows = rows[:limit]
        items = [
            {
                "mbid": row["mbid"],
                "title": row["title"],
                "artist_credit": row["artist_credit"],
                "length_ms": row["length_ms"],
                "isrcs": row["isrcs"] or [],
                "first_release_date": row["first_release_date"],
                "disambiguation": row["disambiguation"],
                "snapshot_id": row["snapshot_id"],
                "popularity_listen_count": int(row["listen_count"]),
                "popularity_source_recording_variants": int(
                    row["source_recording_variants"]
                ),
                "popularity_window": window,
                "popularity_source": "listenbrainz",
                "popularity_scope": "ListenBrainz public community",
            }
            for row in page_rows
        ]

        next_cursor = None
        if has_more and page_rows:
            last = page_rows[-1]
            next_cursor = _encode_cursor(
                last["listen_count"],
                last["mbid"],
                cursor_scope,
            )

        return {
            "items": items,
            "next_cursor": next_cursor,
            "returned": len(items),
            "catalogue": "metadata-only",
            "popularity_source": "listenbrainz",
            "popularity_scope": "ListenBrainz public community",
            "window": window,
        }

    @app.get("/v1/catalog/progress")
    def progress(request: Request) -> dict[str, Any]:
        try:
            with get_pool(request).connection() as connection:
                with connection.cursor(row_factory=dict_row) as db_cursor:
                    db_cursor.execute(
                        "SELECT to_jsonb(progress) AS counts "
                        "FROM aurel_catalog_target_progress AS progress"
                    )
                    row = db_cursor.fetchone()
        except HTTPException:
            raise
        except Exception as error:
            logger.exception("AUREL catalogue progress query failed.")
            raise HTTPException(
                status_code=503,
                detail="Catalogue progress is temporarily unavailable.",
            ) from error

        return {
            "catalogue": "metadata-and-rights-counters",
            "counts": row["counts"] if row else {},
        }

    @app.on_event("shutdown")
    def close_pool() -> None:
        if app.state.owns_pool and app.state.pool is not None:
            app.state.pool.close()

    return app


app = create_app()

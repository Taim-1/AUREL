from __future__ import annotations

import unittest
from contextlib import contextmanager
from decimal import Decimal
from types import SimpleNamespace

from fastapi import HTTPException
from starlette.requests import Request

from tool.catalog_ingestion.catalog_api import (
    _decode_cursor,
    _encode_cursor,
    create_app,
)


RECORDING_A = "12345678-1234-4234-8234-123456789abc"
RECORDING_B = "22345678-1234-4234-8234-123456789abc"


class FakeCursor:
    def __init__(self, connection, rows=None, failure=None):
        self.connection = connection
        self.rows = list(rows or [])
        self.failure = failure

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc_value, traceback):
        return False

    def execute(self, query, parameters=None):
        if self.failure is not None:
            raise self.failure
        self.connection.executed.append((query, parameters))

    def fetchall(self):
        return self.rows

    def fetchone(self):
        return self.rows[0] if self.rows else None


class FakeConnection:
    def __init__(self, rows=None, failure=None):
        self.rows = list(rows or [])
        self.failure = failure
        self.executed = []

    def __enter__(self):
        return self

    def __exit__(self, exc_type, exc_value, traceback):
        return False

    def cursor(self, row_factory=None):
        return FakeCursor(self, self.rows, self.failure)

    def execute(self, query, parameters=None):
        if self.failure is not None:
            raise self.failure
        self.executed.append((query, parameters))
        return FakeCursor(self, self.rows, self.failure)


class FakePool:
    def __init__(self, rows=None, failure=None):
        self.connection_instance = FakeConnection(rows=rows, failure=failure)

    @contextmanager
    def connection(self):
        yield self.connection_instance


def endpoint_for(app, path):
    return next(
        route.endpoint
        for route in app.routes
        if getattr(route, "path", None) == path
    )


def request_for(app):
    return Request(
        {
            "type": "http",
            "asgi": {"version": "3.0"},
            "http_version": "1.1",
            "method": "GET",
            "scheme": "http",
            "path": "/",
            "raw_path": b"/",
            "query_string": b"",
            "headers": [],
            "client": ("test", 1234),
            "server": ("test", 80),
            "app": app,
        }
    )


class CatalogApiCursorTests(unittest.TestCase):
    def test_round_trip_cursor_keeps_search_scope_and_keyset(self):
        cursor = _encode_cursor(
            "0.375000000000",
            RECORDING_A,
            "  Lana   Del Rey ",
        )
        decoded = _decode_cursor(cursor, "lana del rey")
        self.assertEqual(decoded.rank_score, "0.375000000000")
        self.assertEqual(decoded.recording_mbid, RECORDING_A)
        self.assertEqual(decoded.query, "lana del rey")

    def test_cursor_cannot_be_reused_for_another_query(self):
        cursor = _encode_cursor("0.25", RECORDING_A, "lana")
        with self.assertRaises(ValueError):
            _decode_cursor(cursor, "adele")

    def test_malformed_cursor_is_rejected(self):
        for value in ("not-a-valid-cursor", "%%%"):
            with self.subTest(value=value), self.assertRaises(ValueError):
                _decode_cursor(value, "lana")

    def test_negative_or_non_finite_scores_are_rejected(self):
        for score in ("-1", "NaN", "Infinity"):
            with self.subTest(score=score), self.assertRaises(ValueError):
                _encode_cursor(score, RECORDING_A, "lana")

    def test_cursor_requires_a_real_musicbrainz_uuid(self):
        for recording_mbid in ("x" * 36, "not-a-uuid", ""):
            with self.subTest(recording_mbid=recording_mbid):
                with self.assertRaises(ValueError):
                    _encode_cursor("1", recording_mbid, "lana")

    def test_decoded_cursor_rejects_non_uuid_recording_identifiers(self):
        cursor = _encode_cursor("1", RECORDING_A, "lana")
        import base64
        import json

        payload = json.loads(
            base64.urlsafe_b64decode(cursor + "=" * (-len(cursor) % 4))
        )
        payload["id"] = "z" * 36
        forged = base64.urlsafe_b64encode(
            json.dumps(payload, separators=(",", ":")).encode()
        ).decode().rstrip("=")
        with self.assertRaises(ValueError):
            _decode_cursor(forged, "lana")

    def test_popularity_windows_use_independent_cursor_scopes(self):
        cursor = _encode_cursor("120", RECORDING_A, "listenbrainz:30d")
        self.assertEqual(
            _decode_cursor(cursor, "listenbrainz:30d").rank_score,
            "120",
        )
        for scope in ("listenbrainz:90d", "listenbrainz:all_time"):
            with self.subTest(scope=scope), self.assertRaises(ValueError):
                _decode_cursor(cursor, scope)


class CatalogApiEndpointTests(unittest.TestCase):
    def test_search_uses_parameterized_keyset_and_returns_metadata_only(self):
        pool = FakePool(
            rows=[
                {
                    "mbid": RECORDING_A,
                    "title": "Video Games",
                    "artist_credit": "Lana Del Rey",
                    "length_ms": 281000,
                    "isrcs": ["GBUM71111621"],
                    "first_release_date": "2011-10-07",
                    "disambiguation": "",
                    "snapshot_id": "20261201-000000",
                    "rank_score": Decimal("0.875"),
                },
                {
                    "mbid": RECORDING_B,
                    "title": "Blue Jeans",
                    "artist_credit": "Lana Del Rey",
                    "length_ms": 210000,
                    "isrcs": [],
                    "first_release_date": "2012-01-01",
                    "disambiguation": "",
                    "snapshot_id": "20261201-000000",
                    "rank_score": Decimal("0.75"),
                },
            ]
        )
        app = create_app(pool=pool)
        endpoint = endpoint_for(app, "/v1/catalog/search")

        result = endpoint(
            request_for(app),
            q="  Lana   Del Rey ",
            limit=1,
            cursor=None,
        )

        self.assertEqual(result["returned"], 1)
        self.assertEqual(result["items"][0]["mbid"], RECORDING_A)
        self.assertEqual(result["items"][0]["title"], "Video Games")
        self.assertEqual(result["catalogue"], "metadata-only")
        self.assertNotIn("stream_url", result["items"][0])
        self.assertNotIn("download_url", result["items"][0])
        self.assertIsInstance(result["next_cursor"], str)

        query, parameters = pool.connection_instance.executed[0]
        self.assertIn("ORDER BY rank_score DESC, mbid ASC", query)
        self.assertIn("LIMIT %s", query)
        self.assertEqual(parameters[0], "lana del rey")
        self.assertEqual(parameters[-1], 2)
        decoded = _decode_cursor(result["next_cursor"], "lana del rey")
        self.assertEqual(decoded.recording_mbid, RECORDING_A)
        self.assertEqual(decoded.rank_score, "0.875")

    def test_search_rejects_whitespace_only_query_before_database_access(self):
        pool = FakePool()
        app = create_app(pool=pool)
        endpoint = endpoint_for(app, "/v1/catalog/search")

        with self.assertRaises(HTTPException) as raised:
            endpoint(request_for(app), q="   ", limit=10, cursor=None)

        self.assertEqual(raised.exception.status_code, 422)
        self.assertEqual(pool.connection_instance.executed, [])

    def test_popular_uses_fixed_view_allowlist_and_scoped_cursor(self):
        pool = FakePool(
            rows=[
                {
                    "mbid": RECORDING_A,
                    "title": "Video Games",
                    "artist_credit": "Lana Del Rey",
                    "length_ms": 281000,
                    "isrcs": ["GBUM71111621"],
                    "first_release_date": "2011-10-07",
                    "disambiguation": "",
                    "snapshot_id": "20261201-000000",
                    "listen_count": 123,
                    "source_recording_variants": 2,
                },
                {
                    "mbid": RECORDING_B,
                    "title": "Blue Jeans",
                    "artist_credit": "Lana Del Rey",
                    "length_ms": 210000,
                    "isrcs": [],
                    "first_release_date": "2012-01-01",
                    "disambiguation": "",
                    "snapshot_id": "20261201-000000",
                    "listen_count": 100,
                    "source_recording_variants": 1,
                },
            ]
        )
        app = create_app(pool=pool)
        endpoint = endpoint_for(app, "/v1/catalog/popular")

        result = endpoint(
            request_for(app),
            window="30d",
            limit=1,
            cursor=None,
        )

        self.assertEqual(result["returned"], 1)
        self.assertEqual(result["window"], "30d")
        self.assertEqual(result["items"][0]["popularity_listen_count"], 123)
        self.assertEqual(result["items"][0]["popularity_source"], "listenbrainz")
        self.assertEqual(result["items"][0]["popularity_scope"], "ListenBrainz public community")
        self.assertEqual(result["catalogue"], "metadata-only")
        self.assertIsInstance(result["next_cursor"], str)

        query, parameters = pool.connection_instance.executed[0]
        self.assertIn("aurel_listenbrainz_ranked_recording_popularity_30d", query)
        self.assertNotIn("30d", parameters)
        self.assertEqual(parameters[-1], 2)
        decoded = _decode_cursor(
            result["next_cursor"],
            "listenbrainz:30d",
        )
        self.assertEqual(decoded.recording_mbid, RECORDING_A)
        self.assertEqual(decoded.rank_score, "123")

    def test_database_errors_are_returned_as_generic_service_unavailable(self):
        pool = FakePool(failure=RuntimeError("secret database host and password"))
        app = create_app(pool=pool)
        endpoint = endpoint_for(app, "/v1/catalog/search")

        with self.assertRaises(HTTPException) as raised:
            endpoint(
                request_for(app),
                q="Lana",
                limit=10,
                cursor=None,
            )

        self.assertEqual(raised.exception.status_code, 503)
        self.assertEqual(
            raised.exception.detail,
            "Remote catalogue search is temporarily unavailable.",
        )
        self.assertNotIn("password", raised.exception.detail)


if __name__ == "__main__":
    unittest.main()

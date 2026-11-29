import unittest

from tool.catalog_ingestion.catalog_api import _decode_cursor, _encode_cursor


class CatalogApiCursorTests(unittest.TestCase):
    def test_round_trip_cursor_keeps_search_scope_and_keyset(self):
        cursor = _encode_cursor(
            "0.375000000000",
            "12345678-1234-4234-8234-123456789abc",
            "  Lana   Del Rey ",
        )
        decoded = _decode_cursor(cursor, "lana del rey")
        self.assertEqual(decoded.rank_score, "0.375000000000")
        self.assertEqual(
            decoded.recording_mbid,
            "12345678-1234-4234-8234-123456789abc",
        )
        self.assertEqual(decoded.query, "lana del rey")

    def test_cursor_cannot_be_reused_for_another_query(self):
        cursor = _encode_cursor(
            "0.25",
            "12345678-1234-4234-8234-123456789abc",
            "lana",
        )
        with self.assertRaises(ValueError):
            _decode_cursor(cursor, "adele")

    def test_malformed_cursor_is_rejected(self):
        with self.assertRaises(ValueError):
            _decode_cursor("not-a-valid-cursor", "lana")

    def test_negative_or_non_finite_scores_are_rejected(self):
        with self.assertRaises(ValueError):
            _encode_cursor(
                "-1",
                "12345678-1234-4234-8234-123456789abc",
                "lana",
            )
        with self.assertRaises(ValueError):
            _encode_cursor(
                "NaN",
                "12345678-1234-4234-8234-123456789abc",
                "lana",
            )


    def test_popularity_windows_use_independent_cursor_scopes(self):
        cursor = _encode_cursor(
            "120",
            "12345678-1234-4234-8234-123456789abc",
            "listenbrainz:30d",
        )
        self.assertEqual(
            _decode_cursor(cursor, "listenbrainz:30d").rank_score,
            "120",
        )
        with self.assertRaises(ValueError):
            _decode_cursor(cursor, "listenbrainz:90d")
        with self.assertRaises(ValueError):
            _decode_cursor(cursor, "listenbrainz:all_time")


if __name__ == "__main__":
    unittest.main()

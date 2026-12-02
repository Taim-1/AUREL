from __future__ import annotations

import unittest
from datetime import date, datetime, timezone

from tool.catalog_ingestion.catalog_integrity_audit import (
    run_catalogue_audit,
)


class FakeReadOnlyConnection:
    def __init__(self, rows):
        self.rows = iter(rows)
        self.queries = []

    def execute(self, query):
        self.queries.append(query)
        return self

    def fetchone(self):
        return next(self.rows)


class CatalogueIntegrityAuditTests(unittest.TestCase):
    def test_reports_complete_snapshots_and_metadata_integrity(self):
        connection = FakeReadOnlyConnection(
            [
                (
                    "20261201-010203",
                    datetime(2026, 12, 1, 1, 2, 3, tzinfo=timezone.utc),
                    3,
                ),
                (
                    "listenbrainz-full-20261201",
                    date(2026, 12, 1),
                    True,
                    date(2026, 12, 2),
                ),
                ("20261130-080000", True, 900000),
                (120000, 18000, 540000, 0, 0, 0, 15, 2, 75000, 0, 0),
            ]
        )

        report = run_catalogue_audit(connection)

        self.assertEqual(report["status"], "healthy")
        self.assertTrue(report["read_only"])
        self.assertEqual(
            report["musicbrainz"]["active_snapshot_id"],
            "20261201-010203",
        )
        self.assertEqual(report["musicbrainz"]["completed_entity_dumps"], 3)
        self.assertEqual(
            report["listenbrainz"]["active_full_snapshot_id"],
            "listenbrainz-full-20261201",
        )
        self.assertTrue(report["canonical_recordings"]["completed"])
        self.assertEqual(
            report["catalogue"]["unique_metadata_recordings"],
            120000,
        )
        self.assertEqual(report["catalogue"]["currently_playable_recordings"], 0)
        self.assertEqual(report["catalogue"]["currently_downloadable_recordings"], 0)
        self.assertEqual(report["errors"], [])
        self.assertEqual(report["warnings"], [])

        self.assertEqual(len(connection.queries), 4)
        for query in connection.queries:
            self.assertTrue(query.lstrip().upper().startswith("SELECT"))
            self.assertNotRegex(
                query,
                r"(?i)\b(INSERT|UPDATE|DELETE|TRUNCATE|ALTER|DROP)\b",
            )

    def test_blocks_an_incomplete_musicbrainz_snapshot(self):
        connection = FakeReadOnlyConnection(
            [
                ("20261201-010203", None, 2),
                None,
                None,
                (0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0),
            ]
        )

        report = run_catalogue_audit(connection)

        self.assertEqual(report["status"], "blocked")
        self.assertTrue(
            any("all three completed" in message for message in report["errors"])
        )
        self.assertTrue(
            any("contains no recordings" in message for message in report["errors"])
        )
        self.assertIsNone(report["listenbrainz"])
        self.assertIsNone(report["canonical_recordings"])

    def test_reports_integrity_warnings_without_claiming_health(self):
        connection = FakeReadOnlyConnection(
            [
                ("20261201-010203", datetime.now(timezone.utc), 3),
                ("full-1", date(2026, 12, 1), True, None),
                ("canonical-1", True, 100),
                (100, 25, 300, 0, 4, 2, 7, 1, 65, 0, 0),
            ]
        )

        report = run_catalogue_audit(connection)

        self.assertEqual(report["status"], "attention")
        self.assertEqual(report["errors"], [])
        self.assertEqual(len(report["warnings"]), 5)
        self.assertTrue(any("malformed_isrcs" in warning for warning in report["warnings"]))
        self.assertTrue(any("unresolved_artist_references" in warning for warning in report["warnings"]))


if __name__ == "__main__":
    unittest.main()

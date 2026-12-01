import json
import sqlite3
import unittest
from pathlib import Path


REPOSITORY_ROOT = Path(__file__).resolve().parents[3]
MIGRATION_PATH = (
    REPOSITORY_ROOT
    / "cloud"
    / "worker"
    / "migrations"
    / "0001_catalog.sql"
)


class CloudflareD1SchemaTests(unittest.TestCase):
    def setUp(self):
        self.connection = sqlite3.connect(":memory:")
        self.connection.executescript(MIGRATION_PATH.read_text(encoding="utf-8"))

    def tearDown(self):
        self.connection.close()

    def insert_recording(
        self,
        mbid="12345678-1234-4234-8234-123456789abc",
        title="Lana Del Rey",
        title_key="lana del rey",
        license_name="CC0-1.0",
    ):
        self.connection.execute(
            """
            INSERT INTO recordings (
                mbid, title, title_key, artist_credit, length_ms,
                isrcs_json, first_release_date, source_snapshot, source_license
            ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
            """,
            (
                mbid,
                title,
                title_key,
                title,
                180000,
                json.dumps(["USABC2600001"]),
                "2012-01-01",
                "test-snapshot",
                license_name,
            ),
        )

    def test_schema_creates_fts_and_index_structures(self):
        objects = {
            row[0]
            for row in self.connection.execute(
                "SELECT name FROM sqlite_master WHERE type IN ('table', 'view')"
            )
        }
        self.assertIn("recordings", objects)
        self.assertIn("recording_fts", objects)
        self.assertIn("recording_popularity", objects)

    def test_insert_update_and_delete_keep_fts_in_sync(self):
        self.insert_recording()
        first = self.connection.execute(
            """
            SELECT r.mbid
            FROM recording_fts
            JOIN recordings AS r ON r.mbid = recording_fts.mbid
            WHERE recording_fts MATCH ?
            """,
            ('"lana" "del rey"',),
        ).fetchall()
        self.assertEqual(len(first), 1)

        self.connection.execute(
            """
            UPDATE recordings
            SET title = ?, title_key = ?, artist_credit = ?
            WHERE mbid = ?
            """,
            ("New Artist", "new artist", "New Artist", "12345678-1234-4234-8234-123456789abc"),
        )
        old_results = self.connection.execute(
            "SELECT mbid FROM recording_fts WHERE recording_fts MATCH ?",
            ('"lana"',),
        ).fetchall()
        new_results = self.connection.execute(
            "SELECT mbid FROM recording_fts WHERE recording_fts MATCH ?",
            ('"new"',),
        ).fetchall()
        self.assertEqual(old_results, [])
        self.assertEqual(len(new_results), 1)

        self.connection.execute(
            "DELETE FROM recordings WHERE mbid = ?",
            ("12345678-1234-4234-8234-123456789abc",),
        )
        deleted_results = self.connection.execute(
            "SELECT mbid FROM recording_fts WHERE recording_fts MATCH ?",
            ('"new"',),
        ).fetchall()
        self.assertEqual(deleted_results, [])

    def test_only_cc0_core_metadata_is_accepted(self):
        with self.assertRaises(sqlite3.IntegrityError):
            self.insert_recording(license_name="CC-BY-NC-SA-3.0")

    def test_isrc_json_must_be_valid(self):
        with self.assertRaises(sqlite3.IntegrityError):
            self.connection.execute(
                """
                INSERT INTO recordings (
                    mbid, title, title_key, source_snapshot, isrcs_json
                ) VALUES (?, ?, ?, ?, ?)
                """,
                (
                    "22345678-1234-4234-8234-123456789abc",
                    "Invalid JSON",
                    "invalid json",
                    "test-snapshot",
                    "{not-json",
                ),
            )

    def test_popularity_rows_are_separate_from_recording_count(self):
        self.insert_recording()
        self.connection.execute(
            """
            INSERT INTO recording_popularity (
                recording_mbid, all_time_count, days_30_count,
                days_90_count, source_variant_count
            ) VALUES (?, ?, ?, ?, ?)
            """,
            ("12345678-1234-4234-8234-123456789abc", 1000, 20, 70, 2),
        )
        result = self.connection.execute(
            """
            SELECT COUNT(*), SUM(all_time_count)
            FROM recordings
            LEFT JOIN recording_popularity
              ON recordings.mbid = recording_popularity.recording_mbid
            """
        ).fetchone()
        self.assertEqual(result, (1, 1000))

    def test_catalogue_schema_does_not_store_audio_or_playback_urls(self):
        columns = {
            row[1]
            for row in self.connection.execute("PRAGMA table_info(recordings)")
        }
        forbidden = {
            "audio_bytes",
            "stream_url",
            "download_url",
            "signed_url",
            "playback_headers",
        }
        self.assertTrue(forbidden.isdisjoint(columns))


if __name__ == "__main__":
    unittest.main()

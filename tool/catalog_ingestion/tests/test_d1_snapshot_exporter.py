import sqlite3
import tempfile
import unittest
from pathlib import Path

from tool.catalog_ingestion.d1_snapshot_exporter import (
    HARD_MAX_RECORDS,
    SOURCE_QUERY,
    export_rows_to_sql,
    normalize_record,
    normalize_title_key,
    validate_export_limits,
)


REPOSITORY_ROOT = Path(__file__).resolve().parents[3]
D1_MIGRATION = (
    REPOSITORY_ROOT
    / "cloud"
    / "worker"
    / "migrations"
    / "0001_catalog.sql"
)

MBID_A = "12345678-1234-4234-8234-123456789abc"
MBID_B = "22345678-1234-4234-8234-123456789abc"
MBID_OLD = "32345678-1234-4234-8234-123456789abc"


def recording_row(
    mbid=MBID_A,
    title="Lána Del Rey",
    popularity=1250,
    license_name="CC0-1.0",
):
    return {
        "mbid": mbid,
        "title": title,
        "artist_credit": "O'Connor, The Test",
        "length_ms": 210000,
        "isrcs": ["US-ABC-26-00001", "invalid-isrc"],
        "first_release_date": "2026-01-01",
        "source_snapshot": "20261129-080000",
        "source_license": license_name,
        "all_time_count": popularity,
        "days_30_count": 100 if popularity else 0,
        "days_90_count": 450 if popularity else 0,
        "source_variant_count": 2 if popularity else 1,
    }


class D1SnapshotExporterTests(unittest.TestCase):
    def setUp(self):
        self.temp_dir = tempfile.TemporaryDirectory()
        self.output = Path(self.temp_dir.name) / "aurel-d1-snapshot.sql"

    def tearDown(self):
        self.temp_dir.cleanup()

    def test_generated_sql_replaces_d1_rows_and_keeps_fts_in_sync(self):
        # The exported SQL is tested against the real D1-compatible migration.
        connection = sqlite3.connect(":memory:")
        try:
            connection.executescript(D1_MIGRATION.read_text(encoding="utf-8"))
            connection.execute(
                """
                INSERT INTO recordings (
                    mbid, title, title_key, source_snapshot, source_license
                ) VALUES (?, ?, ?, ?, ?)
                """,
                (MBID_OLD, "Old Song", "old song", "old-snapshot", "CC0-1.0"),
            )
            connection.execute(
                """
                INSERT INTO recording_popularity (
                    recording_mbid, all_time_count
                ) VALUES (?, ?)
                """,
                (MBID_OLD, 10),
            )

            stats = export_rows_to_sql(
                [
                    recording_row(),
                    recording_row(
                        mbid=MBID_B,
                        title="Quiet Track",
                        popularity=0,
                    ),
                ],
                self.output,
                max_records=10,
            )

            sql = self.output.read_text(encoding="utf-8")
            connection.executescript(sql)

            recordings = connection.execute(
                "SELECT mbid, title_key, artist_credit, isrcs_json FROM recordings ORDER BY mbid"
            ).fetchall()
            self.assertEqual(len(recordings), 2)
            self.assertEqual(recordings[0][0], MBID_A)
            self.assertEqual(recordings[0][1], "lana del rey")
            self.assertEqual(recordings[0][2], "O'Connor, The Test")
            self.assertEqual(recordings[0][3], '["USABC2600001"]')
            self.assertNotIn(MBID_OLD, [row[0] for row in recordings])

            popularity = connection.execute(
                """
                SELECT recording_mbid, all_time_count, days_30_count,
                       days_90_count, source_variant_count
                FROM recording_popularity
                """
            ).fetchall()
            self.assertEqual(popularity, [(MBID_A, 1250, 100, 450, 2)])

            fts_rows = connection.execute(
                "SELECT mbid FROM recording_fts WHERE recording_fts MATCH ?",
                ('"lana" "del" "rey"',),
            ).fetchall()
            self.assertEqual(fts_rows, [(MBID_A,)])

            self.assertEqual(stats.rows_exported, 2)
            self.assertEqual(stats.popularity_rows_exported, 1)
            self.assertEqual(stats.source_snapshots, ("20261129-080000",))
            self.assertGreater(stats.estimated_d1_bytes, 0)
            self.assertEqual(stats.sql_file_bytes, self.output.stat().st_size)
            self.assertLessEqual(stats.max_statement_bytes, 80_000)

            # The metadata snapshot must never carry media URLs or audio bytes.
            for forbidden in ("stream_url", "download_url", "audio_bytes", "listened_at"):
                self.assertNotIn(forbidden, sql)
        finally:
            connection.close()

    def test_title_key_uses_unicode_normalization(self):
        self.assertEqual(normalize_title_key("  LÁNA   DEL REY  "), "lana del rey")
        self.assertEqual(normalize_title_key("東京 / 2026"), "東京 2026")

    def test_non_cc0_rows_are_rejected(self):
        with self.assertRaisesRegex(ValueError, "Refusing non-CC0"):
            normalize_record(recording_row(license_name="CC-BY-NC-SA-3.0"))
        self.assertFalse(self.output.exists())

    def test_invalid_mbid_is_rejected(self):
        with self.assertRaisesRegex(ValueError, "Invalid MusicBrainz"):
            normalize_record(recording_row(mbid="not-an-mbid"))

    def test_estimated_storage_cap_fails_before_creating_output(self):
        with self.assertRaisesRegex(ValueError, "storage estimate exceeds"):
            export_rows_to_sql(
                [recording_row()],
                self.output,
                max_estimated_d1_bytes=1,
            )
        self.assertFalse(self.output.exists())

    def test_row_cap_is_enforced_for_direct_export_callers(self):
        with self.assertRaisesRegex(ValueError, "more rows than the requested cap"):
            export_rows_to_sql(
                [recording_row(), recording_row(mbid=MBID_B)],
                self.output,
                max_records=1,
            )
        self.assertFalse(self.output.exists())

    def test_empty_source_does_not_create_a_destructive_export(self):
        with self.assertRaisesRegex(ValueError, "returned no CC0"):
            export_rows_to_sql([], self.output)
        self.assertFalse(self.output.exists())

    def test_existing_output_is_not_overwritten_without_explicit_flag(self):
        self.output.write_text("keep me", encoding="utf-8")
        with self.assertRaises(FileExistsError):
            export_rows_to_sql([recording_row()], self.output)
        self.assertEqual(self.output.read_text(encoding="utf-8"), "keep me")

    def test_sql_statement_batches_stay_under_configured_byte_limit(self):
        rows = [
            recording_row(
                mbid=mbid,
                title=("Long Track " + str(index) + " ") + ("x" * 400),
                popularity=10,
            )
            for index, (mbid, index) in enumerate(
                [
                    (MBID_A, 1),
                    (MBID_B, 2),
                    (MBID_OLD, 3),
                ]
            )
        ]
        stats = export_rows_to_sql(
            rows,
            self.output,
            max_records=10,
            max_statement_bytes=1500,
        )
        sql = self.output.read_text(encoding="utf-8")
        inserts = [
            statement.strip()
            for statement in sql.split(";")
            if statement.strip().startswith("INSERT INTO")
        ]
        self.assertGreater(len(inserts), 2)
        self.assertLessEqual(
            max(len((statement + ";").encode("utf-8")) for statement in inserts),
            1500,
        )
        self.assertLessEqual(stats.max_statement_bytes, 1500)

    def test_limits_cannot_be_raised_past_the_free_plan_safety_ceiling(self):
        with self.assertRaisesRegex(ValueError, "max_records"):
            validate_export_limits(
                HARD_MAX_RECORDS + 1,
                10_000,
                10_000,
                10_000,
            )


class D1SnapshotSourceQueryTests(unittest.TestCase):
    def test_query_reads_only_active_cc0_metadata_and_ranked_aggregates(self):
        self.assertIn("aurel_mb_recordings_current", SOURCE_QUERY)
        self.assertIn("source_license = 'CC0-1.0'", SOURCE_QUERY)
        self.assertIn("aurel_listenbrainz_ranked_recording_popularity", SOURCE_QUERY)
        self.assertIn("aurel_listenbrainz_ranked_recording_popularity_30d", SOURCE_QUERY)
        self.assertIn("aurel_listenbrainz_ranked_recording_popularity_90d", SOURCE_QUERY)
        self.assertIn("ORDER BY", SOURCE_QUERY)
        self.assertIn("recording.mbid ASC", SOURCE_QUERY)
        self.assertIn("LIMIT %s", SOURCE_QUERY)
        self.assertNotIn("aurel_catalog_playback_candidates", SOURCE_QUERY)
        self.assertNotIn("stream_url", SOURCE_QUERY)
        self.assertNotIn("download_url", SOURCE_QUERY)


if __name__ == "__main__":
    unittest.main()

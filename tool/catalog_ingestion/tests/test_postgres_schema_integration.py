from __future__ import annotations

import os
import unittest
from datetime import date, datetime, timedelta, timezone
from pathlib import Path


DATABASE_URL = os.environ.get("AUREL_CATALOG_DATABASE_URL", "").strip()
RECORDING_A = "22222222-2222-4222-8222-222222222222"
RECORDING_B = "33333333-3333-4333-8333-333333333333"
ARTIST_M = "44444444-4444-4444-8444-444444444444"
RELEASE_M = "55555555-5555-4555-8555-555555555555"


@unittest.skipUnless(DATABASE_URL, "PostgreSQL integration is enabled in CI only.")
class PostgreSQLCatalogueSchemaTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        import psycopg

        cls.connection = psycopg.connect(DATABASE_URL, autocommit=True)
        schema_path = Path(__file__).parents[1] / "schema.sql"
        schema = schema_path.read_text(encoding="utf-8")
        # Run twice to verify that schema installation and its migrations
        # are idempotent for a fresh database and an already-initialized one.
        cls.connection.execute(schema)
        cls.connection.execute(schema)

    @classmethod
    def tearDownClass(cls):
        cls.connection.close()


    def test_importers_commit_each_batch_after_initial_read_queries(self):
        import uuid

        from tool.catalog_ingestion.musicbrainz_jsonl_importer import (
            Batch,
            PostgresCatalogStore,
        )
        from tool.catalog_ingestion.musicbrainz_canonical_importer import (
            PostgresCanonicalRecordingStore,
        )
        from tool.catalog_ingestion.listenbrainz_popularity_importer import (
            PostgresListenBrainzStore,
        )

        suffix = uuid.uuid4().hex
        musicbrainz_snapshot = "mb-transaction-" + suffix
        canonical_snapshot = "canonical-transaction-" + suffix
        listenbrainz_snapshot = "lb-transaction-" + suffix

        # A standalone SELECT before the write used to leave an outer implicit
        # transaction open. The explicit batch transaction then became only a
        # savepoint and could be rolled back when the importer closed.
        mb_store = PostgresCatalogStore.connect(DATABASE_URL)
        try:
            self.assertTrue(mb_store.connection.autocommit)
            mb_store.ensure_schema()
            mb_store.get_checkpoint(musicbrainz_snapshot, "recording")
            mb_store.get_active_snapshot()
            mb_store.save_batch(
                musicbrainz_snapshot,
                "recording",
                last_line_number=1,
                completed=False,
                batch=Batch(last_line_number=1),
            )
        finally:
            mb_store.close()

        mb_checkpoint = self.connection.execute(
            """
            SELECT last_line_number, completed
            FROM aurel_catalog_import_checkpoints
            WHERE snapshot_id = %s AND dump_kind = 'recording'
            """,
            (musicbrainz_snapshot,),
        ).fetchone()
        self.assertEqual(mb_checkpoint, (1, False))

        canonical_store = PostgresCanonicalRecordingStore.connect(DATABASE_URL)
        try:
            self.assertTrue(canonical_store.connection.autocommit)
            canonical_store.get_checkpoint(canonical_snapshot)
            canonical_store.get_active_snapshot()
            canonical_store.save_batch(
                canonical_snapshot,
                last_line_number=2,
                completed=False,
                rows=[],
            )
        finally:
            canonical_store.close()

        canonical_checkpoint = self.connection.execute(
            """
            SELECT last_line_number, completed
            FROM aurel_mb_canonical_import_checkpoints
            WHERE snapshot_id = %s
            """,
            (canonical_snapshot,),
        ).fetchone()
        self.assertEqual(canonical_checkpoint, (2, False))

        listenbrainz_store = PostgresListenBrainzStore.connect(DATABASE_URL)
        try:
            self.assertTrue(listenbrainz_store.connection.autocommit)
            listenbrainz_store.get_checkpoint(listenbrainz_snapshot, "full")
            listenbrainz_store.get_active_full_state()
            listenbrainz_store.save_batch(
                snapshot_id=listenbrainz_snapshot,
                dump_kind="full",
                base_snapshot_id=None,
                window_end_date=date.today(),
                last_line_number=3,
                completed=False,
                counts={},
                daily_counts={},
            )
        finally:
            listenbrainz_store.close()

        listenbrainz_checkpoint = self.connection.execute(
            """
            SELECT last_line_number, completed
            FROM aurel_listenbrainz_import_checkpoints
            WHERE snapshot_id = %s AND dump_kind = 'full'
            """,
            (listenbrainz_snapshot,),
        ).fetchone()
        self.assertEqual(listenbrainz_checkpoint, (3, False))

        self.connection.execute(
            "DELETE FROM aurel_catalog_import_checkpoints WHERE snapshot_id = %s",
            (musicbrainz_snapshot,),
        )
        self.connection.execute(
            "DELETE FROM aurel_mb_catalog_snapshots WHERE snapshot_id = %s",
            (musicbrainz_snapshot,),
        )
        self.connection.execute(
            "DELETE FROM aurel_mb_canonical_import_checkpoints WHERE snapshot_id = %s",
            (canonical_snapshot,),
        )
        self.connection.execute(
            "DELETE FROM aurel_listenbrainz_import_checkpoints WHERE snapshot_id = %s",
            (listenbrainz_snapshot,),
        )

    def test_schema_metrics_and_rights_gates_are_consistent(self):
        connection = self.connection
        connection.execute(
            """
            INSERT INTO aurel_mb_artists (mbid, name, sort_name)
            VALUES (%s, %s, %s)
            """,
            (ARTIST_M, "AUREL Test Artist", "AUREL Test Artist"),
        )
        connection.execute(
            "INSERT INTO aurel_mb_catalog_snapshots (snapshot_id) VALUES ('test-snapshot')"
        )
        connection.execute(
            """
            INSERT INTO aurel_mb_catalog_state (state_key, active_snapshot_id)
            VALUES ('musicbrainz-core', 'test-snapshot')
            """
        )
        connection.execute(
            """
            INSERT INTO aurel_mb_artist_snapshot_rows (snapshot_id, mbid, name, sort_name)
            VALUES ('test-snapshot', %s, 'AUREL Test Artist', 'AUREL Test Artist')
            """,
            (ARTIST_M,),
        )
        with connection.cursor() as cursor:
            cursor.executemany(
                """
                INSERT INTO aurel_mb_recordings (mbid, title, source_snapshot)
                VALUES (%s, %s, 'test-snapshot')
                """,
                [
                    (RECORDING_A, "Test Recording A"),
                    (RECORDING_B, "Test Recording B"),
                ],
            )
            cursor.executemany(
                """
                INSERT INTO aurel_mb_recording_snapshot_rows
                    (snapshot_id, mbid, title, source_license)
                VALUES ('test-snapshot', %s, %s, 'CC0-1.0')
                """,
                [
                    (RECORDING_A, "Test Recording A"),
                    (RECORDING_B, "Test Recording B"),
                ],
            )
        connection.execute(
            """
            INSERT INTO aurel_mb_releases (mbid, title, source_snapshot)
            VALUES (%s, %s, 'test-snapshot')
            """,
            (RELEASE_M, "Test Release"),
        )
        connection.execute(
            """
            INSERT INTO aurel_mb_release_snapshot_rows (snapshot_id, mbid, title)
            VALUES ('test-snapshot', %s, 'Test Release')
            """,
            (RELEASE_M,),
        )
        connection.execute(
            """
            INSERT INTO aurel_mb_release_track_appearances
                (release_mbid, medium_position, track_position, recording_mbid,
                 title, source_snapshot)
            VALUES (%s, 1, 1, %s, %s, 'test-snapshot')
            """,
            (RELEASE_M, RECORDING_A, "Test Recording A"),
        )
        connection.execute(
            """
            INSERT INTO aurel_mb_appearance_snapshot_rows
                (snapshot_id, release_mbid, medium_position, track_position,
                 recording_mbid, title)
            VALUES ('test-snapshot', %s, 1, 1, %s, %s)
            """,
            (RELEASE_M, RECORDING_A, "Test Recording A"),
        )

        today_utc = datetime.now(timezone.utc).date()
        event_day = today_utc - timedelta(days=1)
        connection.execute(
            """
            INSERT INTO aurel_listenbrainz_catalog_state
                (state_key, active_full_snapshot_id, active_full_window_end_date,
                 latest_incremental_window_end_date)
            VALUES ('public-listens', 'full-test', %s, %s)
            """,
            (today_utc, today_utc),
        )
        connection.execute(
            """
            INSERT INTO aurel_mb_canonical_catalog_state
                (state_key, active_snapshot_id)
            VALUES ('recording-canonical', 'canonical-test')
            ON CONFLICT (state_key) DO UPDATE
            SET active_snapshot_id = EXCLUDED.active_snapshot_id,
                updated_at = now()
            """
        )
        connection.execute(
            """
            INSERT INTO aurel_mb_canonical_recording_redirects
                (snapshot_id, recording_mbid, canonical_recording_mbid,
                 canonical_release_mbid)
            VALUES ('canonical-test', %s, %s, %s)
            ON CONFLICT (snapshot_id, recording_mbid) DO UPDATE
            SET canonical_recording_mbid = EXCLUDED.canonical_recording_mbid,
                canonical_release_mbid = EXCLUDED.canonical_release_mbid
            """,
            (RECORDING_B, RECORDING_A, RELEASE_M),
        )
        connection.execute(
            """
            INSERT INTO aurel_listenbrainz_full_popularity
                (snapshot_id, recording_mbid, listen_count)
            VALUES ('full-test', %s, 100)
            """,
            (RECORDING_A,),
        )
        connection.execute(
            """
            INSERT INTO aurel_listenbrainz_incremental_popularity
                (incremental_snapshot_id, base_snapshot_id, recording_mbid, listen_count)
            VALUES ('incremental-test', 'full-test', %s, 20)
            """,
            (RECORDING_A,),
        )
        connection.execute(
            """
            INSERT INTO aurel_listenbrainz_full_popularity
                (snapshot_id, recording_mbid, listen_count)
            VALUES ('full-test', %s, 30)
            """,
            (RECORDING_B,),
        )
        connection.execute(
            """
            INSERT INTO aurel_listenbrainz_incremental_popularity
                (incremental_snapshot_id, base_snapshot_id, recording_mbid, listen_count)
            VALUES ('incremental-test', 'full-test', %s, 10)
            """,
            (RECORDING_B,),
        )
        connection.execute(
            """
            INSERT INTO aurel_listenbrainz_full_daily_popularity
                (snapshot_id, recording_mbid, listen_date, listen_count)
            VALUES ('full-test', %s, %s, 70)
            """,
            (RECORDING_A, event_day),
        )
        connection.execute(
            """
            INSERT INTO aurel_listenbrainz_incremental_daily_popularity
                (incremental_snapshot_id, base_snapshot_id, recording_mbid,
                 listen_date, listen_count)
            VALUES ('incremental-test', 'full-test', %s, %s, 30)
            """,
            (RECORDING_A, event_day),
        )
        connection.execute(
            """
            INSERT INTO aurel_listenbrainz_full_daily_popularity
                (snapshot_id, recording_mbid, listen_date, listen_count)
            VALUES ('full-test', %s, %s, 25)
            """,
            (RECORDING_B, event_day),
        )
        connection.execute(
            """
            INSERT INTO aurel_listenbrainz_incremental_daily_popularity
                (incremental_snapshot_id, base_snapshot_id, recording_mbid,
                 listen_date, listen_count)
            VALUES ('incremental-test', 'full-test', %s, %s, 15)
            """,
            (RECORDING_B, event_day),
        )
        # An incremental from an obsolete full base must not be counted.
        connection.execute(
            """
            INSERT INTO aurel_listenbrainz_incremental_daily_popularity
                (incremental_snapshot_id, base_snapshot_id, recording_mbid,
                 listen_date, listen_count)
            VALUES ('obsolete-incremental', 'old-full', %s, %s, 999)
            """,
            (RECORDING_A, event_day),
        )

        with connection.cursor() as cursor:
            cursor.executemany(
                """
                INSERT INTO aurel_catalog_provider_policies
                    (provider_id, policy_url, policy_revision, review_status,
                     public_app_playback_allowed, public_app_download_allowed,
                     commercial_use_allowed, reviewed_at)
                VALUES (%s, %s, %s, 'approved', TRUE, TRUE, TRUE, %s)
                """,
                [
                    (
                        "approved-provider",
                        "https://provider.example/terms",
                        "terms-v1",
                        datetime.now(timezone.utc),
                    ),
                    (
                        "stale-provider",
                        "https://stale.example/terms",
                        "terms-v1",
                        datetime.now(timezone.utc) - timedelta(days=91),
                    ),
                ],
            )
        connection.execute(
            "INSERT INTO aurel_mb_catalog_snapshots (snapshot_id) VALUES ('20261130-001001')"
        )
        connection.execute(
            "INSERT INTO aurel_mb_recordings (mbid, title, source_snapshot) VALUES (%s, 'Staged track', '20261130-001001')",
            ( "66666666-6666-4666-8666-666666666666", ),
        )
        connection.execute(
            """
            INSERT INTO aurel_mb_recording_snapshot_rows
                (snapshot_id, mbid, title)
            VALUES ('20261130-001001', %s, 'Staged track')
            """,
            ( "66666666-6666-4666-8666-666666666666", ),
        )
        now = datetime.now(timezone.utc)
        common = {
            "source_page_url": "https://provider.example/track",
            "rights_evidence_url": "https://provider.example/license-evidence",
            "license_name": "CC BY 4.0",
            "license_url": "https://creativecommons.org/licenses/by/4.0/",
            "attribution_text": "AUREL Test Artist",
            "external_isrc": "",
            "match_method": "recording_mbid",
            "match_confidence": 1.0,
            "playback_rights": "allowed",
            "download_rights": "allowed",
            "availability_status": "available",
            "rights_checked_at": now,
            "availability_checked_at": now,
            "availability_expires_at": now + timedelta(days=1),
        }
        candidate_rows = [
            (
                "approved-provider", "inactive-snapshot-track", "66666666-6666-4666-8666-666666666666",
                "terms-v1", "full_recording",
            ),
            (
                "approved-provider", "full-a", RECORDING_A,
                "terms-v1", "full_recording",
            ),
            (
                "approved-provider", "wrong-policy-revision", RECORDING_B,
                "terms-old", "full_recording",
            ),
            (
                "stale-provider", "stale-policy", RECORDING_B,
                "terms-v1", "full_recording",
            ),
            (
                "approved-provider", "preview-only", RECORDING_B,
                "terms-v1", "preview",
            ),
        ]
        for provider_id, provider_track_id, recording_mbid, revision, media_kind in candidate_rows:
            connection.execute(
                """
                INSERT INTO aurel_catalog_playback_candidates (
                    provider_id, provider_track_id, recording_mbid,
                    source_page_url, rights_evidence_url, license_name,
                    license_url, attribution_text, external_isrc, match_method,
                    match_confidence, media_kind, playback_rights, download_rights,
                    availability_status, provider_terms_revision, rights_checked_at,
                    availability_checked_at, availability_expires_at
                ) VALUES (
                    %s, %s, %s, %s, %s, %s, %s, %s, %s, %s,
                    %s, %s, %s, %s, %s, %s, %s, %s, %s
                )
                """,
                (
                    provider_id, provider_track_id, recording_mbid,
                    common["source_page_url"], common["rights_evidence_url"],
                    common["license_name"], common["license_url"],
                    common["attribution_text"], common["external_isrc"],
                    common["match_method"], common["match_confidence"],
                    media_kind, common["playback_rights"], common["download_rights"],
                    common["availability_status"], revision,
                    common["rights_checked_at"], common["availability_checked_at"],
                    common["availability_expires_at"],
                ),
            )

        playable = {
            row[0]
            for row in connection.execute(
                "SELECT recording_mbid FROM aurel_catalog_playable_recordings"
            ).fetchall()
        }
        downloadable = {
            row[0]
            for row in connection.execute(
                "SELECT recording_mbid FROM aurel_catalog_downloadable_recordings"
            ).fetchall()
        }
        self.assertEqual(playable, {RECORDING_A})
        self.assertEqual(downloadable, {RECORDING_A})

        cursor = connection.execute("SELECT * FROM aurel_catalog_target_progress")
        row = cursor.fetchone()
        progress = dict(zip((column.name for column in cursor.description), row))
        self.assertEqual(progress["unique_metadata_recordings"], 2)
        self.assertEqual(progress["release_track_appearances"], 1)
        self.assertEqual(progress["indexed_artists"], 1)
        self.assertEqual(progress["listenbrainz_popularity_backed_recordings"], 1)
        self.assertEqual(progress["listenbrainz_recent_30d_recordings"], 1)
        self.assertEqual(progress["listenbrainz_recent_90d_recordings"], 1)
        self.assertEqual(progress["provider_track_copies"], 5)
        self.assertEqual(progress["unique_currently_playable_recordings"], 1)
        self.assertEqual(progress["unique_currently_downloadable_recordings"], 1)

        daily_cursor = connection.execute(
            """
            SELECT listen_count
            FROM aurel_listenbrainz_current_daily_recording_popularity
            WHERE recording_mbid = %s AND listen_date = %s
            """,
            (RECORDING_A, event_day),
        )
        self.assertEqual(daily_cursor.fetchone()[0], 100)

        raw_popularity = connection.execute(
            """
            SELECT recording_mbid, listen_count
            FROM aurel_listenbrainz_current_recording_popularity
            ORDER BY recording_mbid
            """
        ).fetchall()
        self.assertEqual(
            raw_popularity,
            [(RECORDING_A, 120), (RECORDING_B, 40)],
        )

        canonical_popularity = connection.execute(
            """
            SELECT canonical_recording_mbid, community_listen_events,
                   source_recording_variants
            FROM aurel_listenbrainz_canonical_recording_popularity
            """
        ).fetchall()
        self.assertEqual(canonical_popularity, [(RECORDING_A, 160, 2)])

        # The API reads pre-ranked materialized views rather than re-running
        # large aggregations for each mobile discovery request.
        from tool.catalog_ingestion.refresh_popularity_rankings import (
            VIEW_NAMES,
            refresh_popularity_views,
        )

        refreshed = refresh_popularity_views(connection)
        self.assertEqual(tuple(refreshed), VIEW_NAMES)

        ranked_all_time = connection.execute(
            """
            SELECT recording_mbid, listen_count, source_recording_variants
            FROM aurel_listenbrainz_ranked_recording_popularity
            ORDER BY listen_count DESC, recording_mbid ASC
            """
        ).fetchall()
        self.assertEqual(ranked_all_time, [(RECORDING_A, 160, 2)])

        ranked_30d = connection.execute(
            """
            SELECT recording_mbid, listen_events_30d, source_recording_variants
            FROM aurel_listenbrainz_ranked_recording_popularity_30d
            """
        ).fetchall()
        self.assertEqual(ranked_30d, [(RECORDING_A, 140, 2)])

        ranked_90d = connection.execute(
            """
            SELECT recording_mbid, listen_events_90d, source_recording_variants
            FROM aurel_listenbrainz_ranked_recording_popularity_90d
            """
        ).fetchall()
        self.assertEqual(ranked_90d, [(RECORDING_A, 140, 2)])

        popularity_indexes = {
            row[0]
            for row in connection.execute(
                """
                SELECT indexname
                FROM pg_indexes
                WHERE schemaname = current_schema()
                  AND tablename = ANY(%s)
                """,
                ([*VIEW_NAMES],),
            ).fetchall()
        }
        expected_unique_indexes = {name + "_uidx" for name in VIEW_NAMES}
        expected_order_indexes = {
            name + "_order_idx" for name in VIEW_NAMES
        }
        self.assertTrue(expected_unique_indexes.issubset(popularity_indexes))
        self.assertTrue(expected_order_indexes.issubset(popularity_indexes))


    def test_read_only_catalogue_audit_executes_on_postgres_and_cannot_write(self):
        import uuid
        import psycopg

        from tool.catalog_ingestion.catalog_integrity_audit import (
            run_catalogue_audit,
        )

        connection = psycopg.connect(
            DATABASE_URL,
            autocommit=True,
            options="-c default_transaction_read_only=on",
        )
        try:
            report = run_catalogue_audit(connection)

            self.assertTrue(report["read_only"])
            self.assertIn(report["status"], {"healthy", "attention", "blocked"})
            self.assertIn("unique_metadata_recordings", report["catalogue"])
            self.assertIn("currently_downloadable_recordings", report["catalogue"])
            self.assertGreaterEqual(
                report["catalogue"]["unique_metadata_recordings"],
                0,
            )

            # This connection-level guard is independent of the audit code.
            # Even an accidental DML statement from a future edit must fail.
            with self.assertRaises(psycopg.errors.ReadOnlySqlTransaction):
                connection.execute(
                    """
                    INSERT INTO aurel_catalog_import_checkpoints
                        (snapshot_id, dump_kind)
                    VALUES (%s, 'audit-write-guard')
                    """,
                    ("audit-readonly-" + uuid.uuid4().hex,),
                )
        finally:
            connection.close()


if __name__ == "__main__":
    unittest.main()

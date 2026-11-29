from __future__ import annotations

import csv
import io
import tarfile
import tempfile
import unittest
from pathlib import Path
from unittest.mock import patch

import zstandard

from tool.catalog_ingestion.musicbrainz_canonical_importer import (
    CanonicalRecordingRedirect,
    calculate_sha256,
    import_canonical_recordings,
    iter_canonical_redirects_from_tar_stream,
    parse_redirect_row,
    verify_archive_sha256,
)
from tool.catalog_ingestion.musicbrainz_jsonl_importer import DumpFormatError


RECORDING_A = "11111111-1111-4111-8111-111111111111"
RECORDING_B = "22222222-2222-4222-8222-222222222222"
CANONICAL_A = "33333333-3333-4333-8333-333333333333"
RELEASE_A = "44444444-4444-4444-8444-444444444444"


def make_tar_stream(rows: list[dict[str, str]]) -> io.BytesIO:
    output = io.BytesIO()
    csv_content = io.StringIO(newline="")
    writer = csv.DictWriter(
        csv_content,
        fieldnames=[
            "recording_mbid",
            "canonical_recording_mbid",
            "canonical_release_mbid",
        ],
    )
    writer.writeheader()
    writer.writerows(rows)
    payload = csv_content.getvalue().encode("utf-8")

    info = tarfile.TarInfo(
        "musicbrainz-canonical-dump-test/canonical_recording_redirect.csv"
    )
    info.size = len(payload)
    with tarfile.open(fileobj=output, mode="w") as archive:
        archive.addfile(info, io.BytesIO(payload))
    output.seek(0)
    return output


def row(recording_mbid, canonical_mbid, release_mbid=RELEASE_A):
    return {
        "recording_mbid": recording_mbid,
        "canonical_recording_mbid": canonical_mbid,
        "canonical_release_mbid": release_mbid,
    }


class MemoryCanonicalStore:
    def __init__(self):
        self.redirects = {}
        self.checkpoints = {}
        self.active_snapshot = None

    def get_checkpoint(self, snapshot_id):
        return self.checkpoints.get(snapshot_id, (0, False))

    def get_active_snapshot(self):
        return self.active_snapshot

    def save_batch(
        self,
        snapshot_id,
        last_line_number,
        completed,
        rows,
    ):
        for item in rows:
            self.redirects[(snapshot_id, item.recording_mbid)] = item
        self.checkpoints[snapshot_id] = (last_line_number, completed)
        if completed and (
            self.active_snapshot is None or snapshot_id > self.active_snapshot
        ):
            self.active_snapshot = snapshot_id
        return self.active_snapshot == snapshot_id


class CanonicalRecordingImporterTests(unittest.TestCase):
    def test_parser_keeps_source_identity_and_canonical_identity_separate(self):
        parsed = parse_redirect_row(row(RECORDING_A, CANONICAL_A), 1)
        self.assertEqual(parsed.recording_mbid, RECORDING_A)
        self.assertEqual(parsed.canonical_recording_mbid, CANONICAL_A)
        self.assertEqual(parsed.canonical_release_mbid, RELEASE_A)

    def test_parser_rejects_invalid_recording_ids(self):
        with self.assertRaises(DumpFormatError):
            parse_redirect_row(
                row("invalid", CANONICAL_A),
                1,
            )

    def test_reads_csv_member_without_extracting_the_archive(self):
        tar_stream = make_tar_stream([
            row(RECORDING_A, CANONICAL_A),
            row(RECORDING_B, RECORDING_B),
        ])
        parsed = list(iter_canonical_redirects_from_tar_stream(tar_stream))
        self.assertEqual(len(parsed), 2)
        self.assertEqual(parsed[0][0], 1)
        self.assertEqual(parsed[0][1].canonical_recording_mbid, CANONICAL_A)
        self.assertEqual(parsed[1][1].recording_mbid, RECORDING_B)

    def test_resumes_after_the_last_committed_csv_data_row(self):
        tar_bytes = make_tar_stream([
            row(RECORDING_A, CANONICAL_A),
            row(RECORDING_B, RECORDING_B),
        ]).getvalue()
        compressed = zstandard.ZstdCompressor().compress(tar_bytes)

        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "musicbrainz-canonical-dump-20261117-080003.tar.zst"
            archive.write_bytes(compressed)
            store = MemoryCanonicalStore()

            def interrupted_stream(path, skip_until_line=0):
                if skip_until_line < 1:
                    yield 1, CanonicalRecordingRedirect(
                        RECORDING_A,
                        CANONICAL_A,
                        RELEASE_A,
                    )
                raise RuntimeError("simulated interruption after first batch")

            with patch(
                "tool.catalog_ingestion.musicbrainz_canonical_importer."
                "iter_canonical_redirects_from_zst",
                interrupted_stream,
            ):
                with self.assertRaises(RuntimeError):
                    import_canonical_recordings(
                        store,
                        archive,
                        "20261117-080003",
                        batch_size=1,
                    )

            self.assertEqual(store.checkpoints["20261117-080003"], (1, False))

            def resumed_stream(path, skip_until_line=0):
                if skip_until_line < 1:
                    yield 1, CanonicalRecordingRedirect(
                        RECORDING_A,
                        CANONICAL_A,
                        RELEASE_A,
                    )
                if skip_until_line < 2:
                    yield 2, CanonicalRecordingRedirect(
                        RECORDING_B,
                        RECORDING_B,
                        RELEASE_A,
                    )

            with patch(
                "tool.catalog_ingestion.musicbrainz_canonical_importer."
                "iter_canonical_redirects_from_zst",
                resumed_stream,
            ):
                stats = import_canonical_recordings(
                    store,
                    archive,
                    "20261117-080003",
                    batch_size=1,
                )

            self.assertEqual(stats.rows_processed, 1)
            self.assertTrue(stats.activated_snapshot)
            self.assertEqual(len(store.redirects), 2)
            self.assertEqual(store.checkpoints["20261117-080003"], (2, True))
            self.assertEqual(store.active_snapshot, "20261117-080003")

    def test_older_completed_snapshot_does_not_replace_newer_active_map(self):
        store = MemoryCanonicalStore()
        store.active_snapshot = "20261118-080003"

        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "older.tar.zst"
            archive.write_bytes(b"test only")

            def empty_stream(path, skip_until_line=0):
                if False:
                    yield 0, None

            with patch(
                "tool.catalog_ingestion.musicbrainz_canonical_importer."
                "iter_canonical_redirects_from_zst",
                empty_stream,
            ):
                stats = import_canonical_recordings(
                    store,
                    archive,
                    "20261117-080003",
                )

        self.assertFalse(stats.activated_snapshot)
        self.assertEqual(store.active_snapshot, "20261118-080003")

    def test_completed_snapshot_is_not_counted_twice(self):
        store = MemoryCanonicalStore()
        store.checkpoints["20261117-080003"] = (100, True)
        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "archive.tar.zst"
            archive.write_bytes(b"test only")
            stats = import_canonical_recordings(
                store,
                archive,
                "20261117-080003",
            )
        self.assertTrue(stats.skipped_completed)
        self.assertEqual(stats.rows_processed, 0)

    def test_snapshot_ids_must_be_official_time_ordered_ids(self):
        store = MemoryCanonicalStore()
        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "archive.tar.zst"
            archive.write_bytes(b"test only")
            with self.assertRaises(ValueError):
                import_canonical_recordings(store, archive, "not-a-snapshot")

    def test_sha256_sidecar_and_archive_are_checked(self):
        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "musicbrainz-canonical-dump.tar.zst"
            archive.write_bytes(b"canonical test payload")
            checksum = Path(temporary) / "musicbrainz-canonical-dump.tar.zst.sha256"
            digest = calculate_sha256(archive)
            checksum.write_text(
                f"{digest}  {archive.name}\n",
                encoding="utf-8",
            )
            self.assertEqual(verify_archive_sha256(archive, checksum), digest)

            checksum.write_text(f"{'0' * 64}  {archive.name}\n", encoding="utf-8")
            with self.assertRaises(DumpFormatError):
                verify_archive_sha256(archive, checksum)

    def test_rejects_checksum_sidecar_for_another_filename(self):
        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "actual.tar.zst"
            archive.write_bytes(b"payload")
            checksum = Path(temporary) / "actual.tar.zst.sha256"
            checksum.write_text(
                f"{calculate_sha256(archive)}  different.tar.zst\n",
                encoding="utf-8",
            )
            with self.assertRaises(DumpFormatError):
                verify_archive_sha256(archive, checksum)


if __name__ == "__main__":
    unittest.main()

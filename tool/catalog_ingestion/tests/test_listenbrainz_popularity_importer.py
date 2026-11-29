from __future__ import annotations

import io
import json
import tarfile
import tempfile
import unittest
from collections import Counter
from pathlib import Path

from tool.catalog_ingestion.listenbrainz_popularity_importer import (
    import_popularity_dump,
    iter_listens_from_tar_stream,
    recording_mbid_from_listen,
)


RECORDING_A = "22222222-2222-4222-8222-222222222222"
RECORDING_B = "33333333-3333-4333-8333-333333333333"


def listen(recording_mbid=None, user_name="private-example-user"):
    additional_info = {}
    if recording_mbid:
        additional_info["recording_mbid"] = recording_mbid
    return {
        "user_name": user_name,
        "listened_at": 1_700_000_000,
        "track_metadata": {
            "artist_name": "Example Artist",
            "track_name": "Example Track",
            "additional_info": additional_info,
        },
    }


def archive_bytes():
    first = (
        json.dumps(listen(RECORDING_A)).encode("utf-8")
        + b"\n"
        + json.dumps(listen(RECORDING_A, user_name="another-private-user")).encode("utf-8")
        + b"\n"
    )
    second = (
        json.dumps(listen(RECORDING_B)).encode("utf-8")
        + b"\n"
        + json.dumps(listen(None)).encode("utf-8")
        + b"\n"
    )
    result = io.BytesIO()
    with tarfile.open(fileobj=result, mode="w") as archive:
        for name, content in (
            ("listenbrainz-public-full/listens/0.listens", first),
            ("listenbrainz-public-full/listens/1.listens", second),
        ):
            info = tarfile.TarInfo(name)
            info.size = len(content)
            archive.addfile(info, io.BytesIO(content))
    result.seek(0)
    return result


class MemoryPopularityStore:
    def __init__(self):
        self.full = {}
        self.incremental = {}
        self.checkpoints = {}
        self.active_full = None

    def get_checkpoint(self, snapshot_id, dump_kind):
        return self.checkpoints.get((snapshot_id, dump_kind), (0, False))

    def get_active_full_snapshot(self):
        return self.active_full

    def save_batch(
        self,
        snapshot_id,
        dump_kind,
        base_snapshot_id,
        last_line_number,
        completed,
        counts,
    ):
        target = self.full if dump_kind == "full" else self.incremental
        for mbid, count in counts.items():
            key = (
                (snapshot_id, mbid)
                if dump_kind == "full"
                else (snapshot_id, base_snapshot_id, mbid)
            )
            target[key] = target.get(key, 0) + count
        self.checkpoints[(snapshot_id, dump_kind)] = (
            last_line_number,
            completed,
        )
        if dump_kind == "full" and completed:
            self.active_full = snapshot_id

    def current_counts(self):
        result = {
            mbid: count
            for (snapshot_id, mbid), count in self.full.items()
            if snapshot_id == self.active_full
        }
        for (increment_id, base_id, mbid), count in self.incremental.items():
            if base_id == self.active_full:
                result[mbid] = result.get(mbid, 0) + count
        return result


class ListenBrainzPopularityTests(unittest.TestCase):
    def test_extracts_only_valid_recording_mbid(self):
        self.assertEqual(recording_mbid_from_listen(listen(RECORDING_A)), RECORDING_A)
        self.assertIsNone(recording_mbid_from_listen(listen(None)))
        self.assertIsNone(
            recording_mbid_from_listen(
                {"track_metadata": {"additional_info": {"recording_mbid": "bad-id"}}}
            )
        )

    def test_can_read_multiple_listens_members_without_extracting_users(self):
        records = list(iter_listens_from_tar_stream(archive_bytes()))
        self.assertEqual([line for line, _ in records], [1, 2, 3, 4])
        self.assertEqual(
            [recording_mbid_from_listen(item) for _, item in records],
            [RECORDING_A, RECORDING_A, RECORDING_B, None],
        )
        # The parser exposes the JSON input for the current line only; the
        # storage contract receives recording MBID counters, not user fields.
        self.assertIn("user_name", records[0][1])

    def test_full_snapshot_aggregates_by_recording_only(self):
        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "listens.tar.zst"
            archive.write_bytes(b"test archive path only")
            store = MemoryPopularityStore()

            # Exercise the aggregation path with a deterministic in-memory
            # iterator by replacing the module-level stream function.
            from unittest.mock import patch
            from tool.catalog_ingestion import listenbrainz_popularity_importer as module

            def fake_stream(_path, skip_until_line=0):
                for line, payload in list(enumerate(
                    [listen(RECORDING_A), listen(RECORDING_A), listen(RECORDING_B), listen(None)],
                    start=1,
                )):
                    if line > skip_until_line:
                        yield line, payload

            with patch.object(module, "iter_listens_from_zst", fake_stream):
                stats = import_popularity_dump(
                    store,
                    archive,
                    snapshot_id="full-20261115",
                    dump_kind="full",
                    batch_size=2,
                )

            self.assertEqual(stats.lines_processed, 4)
            self.assertEqual(stats.matched_listens, 3)
            self.assertEqual(stats.unlinked_listens, 1)
            self.assertEqual(
                store.current_counts(),
                {RECORDING_A: 2, RECORDING_B: 1},
            )
            self.assertEqual(len(store.full), 2)
            self.assertEqual(store.active_full, "full-20261115")

    def test_incremental_counts_require_the_active_full_snapshot(self):
        store = MemoryPopularityStore()
        store.active_full = "full-current"

        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "incremental.tar.zst"
            archive.write_bytes(b"test archive path only")

            from unittest.mock import patch
            from tool.catalog_ingestion import listenbrainz_popularity_importer as module

            def fake_stream(_path, skip_until_line=0):
                yield 1, listen(RECORDING_A)

            with patch.object(module, "iter_listens_from_zst", fake_stream):
                with self.assertRaises(ValueError):
                    import_popularity_dump(
                        store,
                        archive,
                        snapshot_id="increment-1",
                        dump_kind="incremental",
                        base_snapshot_id="old-full",
                    )

                import_popularity_dump(
                    store,
                    archive,
                    snapshot_id="increment-1",
                    dump_kind="incremental",
                    base_snapshot_id="full-current",
                )

            self.assertEqual(store.current_counts(), {RECORDING_A: 1})

    def test_resume_after_a_committed_batch_does_not_double_count(self):
        store = MemoryPopularityStore()

        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "full.tar.zst"
            archive.write_bytes(b"test archive path only")

            from unittest.mock import patch
            from tool.catalog_ingestion import listenbrainz_popularity_importer as module

            def interrupted_stream(_path, skip_until_line=0):
                if skip_until_line < 1:
                    yield 1, listen(RECORDING_A)
                raise RuntimeError("simulated interruption after first batch")

            with patch.object(module, "iter_listens_from_zst", interrupted_stream):
                with self.assertRaises(RuntimeError):
                    import_popularity_dump(
                        store,
                        archive,
                        snapshot_id="full-resume",
                        dump_kind="full",
                        batch_size=1,
                    )

            self.assertEqual(store.full, {("full-resume", RECORDING_A): 1})
            self.assertEqual(
                store.get_checkpoint("full-resume", "full"),
                (1, False),
            )

            def resumed_stream(_path, skip_until_line=0):
                for line, payload in (
                    (1, listen(RECORDING_A)),
                    (2, listen(RECORDING_B)),
                ):
                    if line > skip_until_line:
                        yield line, payload

            with patch.object(module, "iter_listens_from_zst", resumed_stream):
                stats = import_popularity_dump(
                    store,
                    archive,
                    snapshot_id="full-resume",
                    dump_kind="full",
                    batch_size=1,
                )

            self.assertEqual(stats.lines_processed, 1)
            self.assertEqual(
                store.current_counts(),
                {RECORDING_A: 1, RECORDING_B: 1},
            )
            self.assertEqual(
                store.get_checkpoint("full-resume", "full"),
                (2, True),
            )

    def test_new_full_snapshot_replaces_old_base_and_its_increments(self):
        store = MemoryPopularityStore()
        store.active_full = "full-old"
        store.full[("full-old", RECORDING_A)] = 20
        store.incremental[("inc-old", "full-old", RECORDING_A)] = 5

        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "full-new.tar.zst"
            archive.write_bytes(b"test archive path only")

            from unittest.mock import patch
            from tool.catalog_ingestion import listenbrainz_popularity_importer as module

            def new_full_stream(_path, skip_until_line=0):
                if skip_until_line < 1:
                    yield 1, listen(RECORDING_B)

            with patch.object(module, "iter_listens_from_zst", new_full_stream):
                import_popularity_dump(
                    store,
                    archive,
                    snapshot_id="full-new",
                    dump_kind="full",
                )

        self.assertEqual(store.active_full, "full-new")
        self.assertEqual(store.current_counts(), {RECORDING_B: 1})

    def test_completed_snapshot_is_not_counted_twice(self):
        store = MemoryPopularityStore()
        store.active_full = "full-1"
        store.checkpoints[("full-1", "full")] = (10, True)

        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "full.tar.zst"
            archive.write_bytes(b"test archive path only")
            stats = import_popularity_dump(
                store,
                archive,
                snapshot_id="full-1",
                dump_kind="full",
            )

        self.assertTrue(stats.skipped_completed)
        self.assertEqual(store.current_counts(), {})


if __name__ == "__main__":
    unittest.main()


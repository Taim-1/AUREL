from __future__ import annotations

import io
import json
import tarfile
import tempfile
import unittest
from datetime import date, datetime, timezone
from pathlib import Path

from tool.catalog_ingestion.listenbrainz_popularity_importer import (
    RECENT_POPULARITY_WINDOW_DAYS,
    import_popularity_dump,
    iter_listens_from_tar_stream,
    listen_date_from_listen,
    parse_window_end_date,
    recording_mbid_from_listen,
)
from tool.catalog_ingestion.musicbrainz_jsonl_importer import DumpFormatError


RECORDING_A = "22222222-2222-4222-8222-222222222222"
RECORDING_B = "33333333-3333-4333-8333-333333333333"
WINDOW_END = date(2023, 11, 15)


def epoch_for(value: date) -> int:
    return int(
        datetime(
            value.year,
            value.month,
            value.day,
            tzinfo=timezone.utc,
        ).timestamp()
    )


def listen(
    recording_mbid=None,
    user_name="private-example-user",
    listened_at=None,
):
    additional_info = {}
    if recording_mbid:
        additional_info["recording_mbid"] = recording_mbid
    if listened_at is None:
        listened_at = epoch_for(date(2023, 11, 14))
    return {
        "user_name": user_name,
        "listened_at": listened_at,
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
        + json.dumps(
            listen(
                RECORDING_A,
                user_name="another-private-user",
                listened_at=epoch_for(date(2023, 11, 15)),
            )
        ).encode("utf-8")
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
        self.full_daily = {}
        self.incremental_daily = {}
        self.checkpoints = {}
        self.active_full = None
        self.active_full_date = None
        self.latest_incremental_date = None

    def get_checkpoint(self, snapshot_id, dump_kind):
        return self.checkpoints.get(
            (snapshot_id, dump_kind),
            (0, False, None),
        )

    def get_active_full_state(self):
        return (
            self.active_full,
            self.active_full_date,
            self.latest_incremental_date,
        )

    def save_batch(
        self,
        snapshot_id,
        dump_kind,
        base_snapshot_id,
        window_end_date,
        last_line_number,
        completed,
        counts,
        daily_counts,
    ):
        if dump_kind == "incremental":
            if base_snapshot_id != self.active_full:
                raise RuntimeError("The incremental base is no longer active.")
            if window_end_date < self.active_full_date:
                raise RuntimeError("The incremental is older than the base.")
            if (
                self.latest_incremental_date is not None
                and window_end_date < self.latest_incremental_date
            ):
                raise RuntimeError("Incremental dump is out of order.")

        target = self.full if dump_kind == "full" else self.incremental
        for mbid, count in counts.items():
            key = (
                (snapshot_id, mbid)
                if dump_kind == "full"
                else (snapshot_id, base_snapshot_id, mbid)
            )
            target[key] = target.get(key, 0) + count

        daily_target = (
            self.full_daily if dump_kind == "full" else self.incremental_daily
        )
        for (mbid, event_date), count in daily_counts.items():
            key = (
                (snapshot_id, mbid, event_date)
                if dump_kind == "full"
                else (snapshot_id, base_snapshot_id, mbid, event_date)
            )
            daily_target[key] = daily_target.get(key, 0) + count

        self.checkpoints[(snapshot_id, dump_kind)] = (
            last_line_number,
            completed,
            window_end_date,
        )

        if dump_kind == "full" and completed:
            if (
                self.active_full_date is None
                or window_end_date > self.active_full_date
            ):
                self.active_full = snapshot_id
                self.active_full_date = window_end_date
                self.latest_incremental_date = None

        if dump_kind == "incremental":
            if (
                self.latest_incremental_date is None
                or window_end_date > self.latest_incremental_date
            ):
                self.latest_incremental_date = window_end_date

        return self.active_full == snapshot_id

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

    def current_daily_counts(self):
        result = {
            (mbid, event_date): count
            for (snapshot_id, mbid, event_date), count in self.full_daily.items()
            if snapshot_id == self.active_full
        }
        for (
            increment_id,
            base_id,
            mbid,
            event_date,
        ), count in self.incremental_daily.items():
            if base_id == self.active_full:
                key = (mbid, event_date)
                result[key] = result.get(key, 0) + count
        return result


class ListenBrainzPopularityTests(unittest.TestCase):
    def test_extracts_only_valid_recording_mbid(self):
        self.assertEqual(
            recording_mbid_from_listen(listen(RECORDING_A)),
            RECORDING_A,
        )
        self.assertIsNone(recording_mbid_from_listen(listen(None)))
        self.assertIsNone(
            recording_mbid_from_listen(
                {"track_metadata": {"additional_info": {"recording_mbid": "bad-id"}}}
            )
        )

    def test_rejects_conflicting_valid_recording_mbid_fields(self):
        event = listen(RECORDING_A)
        event["track_metadata"]["recording_mbid"] = RECORDING_B
        event["track_metadata"]["mbid_mapping"] = {
            "recording_mbid": RECORDING_A.upper(),
        }

        self.assertIsNone(recording_mbid_from_listen(event))

    def test_accepts_agreeing_recording_mbid_fields_case_insensitively(self):
        event = listen(RECORDING_A)
        event["track_metadata"]["recording_mbid"] = RECORDING_A.upper()
        event["track_metadata"]["mbid_mapping"] = {
            "recording_mbid": RECORDING_A,
        }

        self.assertEqual(recording_mbid_from_listen(event), RECORDING_A)

    def test_ignores_invalid_extra_ids_when_one_valid_id_remains(self):
        event = listen(RECORDING_A)
        event["track_metadata"]["recording_mbid"] = "not-a-recording-mbid"
        event["track_metadata"]["mbid_mapping"] = {
            "recording_mbid": None,
        }

        self.assertEqual(recording_mbid_from_listen(event), RECORDING_A)

    def test_converts_listened_at_to_a_utc_day(self):
        self.assertEqual(
            listen_date_from_listen(listen(RECORDING_A)),
            date(2023, 11, 14),
        )
        self.assertIsNone(
            listen_date_from_listen(
                {"listened_at": "not-a-timestamp", "track_metadata": {}}
            )
        )
        self.assertIsNone(
            listen_date_from_listen(
                {"listened_at": True, "track_metadata": {}}
            )
        )

        self.assertIsNone(
            listen_date_from_listen(
                {"listened_at": 1700000000.75, "track_metadata": {}}
            )
        )
        self.assertIsNone(
            listen_date_from_listen(
                {"listened_at": "1700000000.75", "track_metadata": {}}
            )
        )
        self.assertEqual(
            listen_date_from_listen(
                {"listened_at": "1700000000", "track_metadata": {}}
            ),
            date(2023, 11, 14),
        )

    def test_window_end_date_is_explicit_and_iso_formatted(self):
        self.assertEqual(parse_window_end_date("2023-11-15"), WINDOW_END)
        self.assertEqual(parse_window_end_date(WINDOW_END), WINDOW_END)
        with self.assertRaises(ValueError):
            parse_window_end_date("15/11/2023")

    def test_can_read_multiple_listens_members_without_extracting_users(self):
        records = list(iter_listens_from_tar_stream(archive_bytes()))
        self.assertEqual([line for line, _ in records], [1, 2, 3, 4])
        self.assertEqual(
            [recording_mbid_from_listen(item) for _, item in records],
            [RECORDING_A, RECORDING_A, RECORDING_B, None],
        )
        # Raw fields exist only in the transient parser value. The store
        # receives MBID counters and daily counts, not usernames or events.
        self.assertIn("user_name", records[0][1])

    def test_full_snapshot_aggregates_all_time_and_recent_daily_counts(self):
        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "listens.tar.zst"
            archive.write_bytes(b"test archive path only")
            store = MemoryPopularityStore()

            from unittest.mock import patch
            from tool.catalog_ingestion import listenbrainz_popularity_importer as module

            def fake_stream(_path, skip_until_line=0):
                rows = [
                    listen(RECORDING_A, listened_at=epoch_for(WINDOW_END)),
                    listen(RECORDING_A, listened_at=epoch_for(date(2023, 11, 14))),
                    listen(RECORDING_B, listened_at=epoch_for(date(2023, 8, 18))),
                    listen(RECORDING_B, listened_at=epoch_for(date(2023, 8, 17))),
                    listen(RECORDING_B, listened_at=epoch_for(date(2023, 11, 16))),
                    listen(None),
                ]
                for line, payload in enumerate(rows, start=1):
                    if line > skip_until_line:
                        yield line, payload

            with patch.object(module, "iter_listens_from_zst", fake_stream):
                stats = import_popularity_dump(
                    store,
                    archive,
                    snapshot_id="full-20261115",
                    dump_kind="full",
                    batch_size=2,
                    window_end_date=WINDOW_END,
                )

            self.assertEqual(stats.lines_processed, 6)
            self.assertEqual(stats.matched_listens, 5)
            self.assertEqual(stats.unlinked_listens, 1)
            self.assertEqual(stats.recent_window_listens, 3)
            self.assertEqual(stats.invalid_timestamps, 0)
            self.assertEqual(
                store.current_counts(),
                {RECORDING_A: 2, RECORDING_B: 3},
            )
            self.assertEqual(
                store.current_daily_counts(),
                {
                    (RECORDING_A, date(2023, 11, 15)): 1,
                    (RECORDING_A, date(2023, 11, 14)): 1,
                    (RECORDING_B, date(2023, 8, 18)): 1,
                },
            )
            self.assertEqual(store.active_full, "full-20261115")

    def test_incremental_counts_add_only_recent_daily_events(self):
        store = MemoryPopularityStore()
        store.active_full = "full-current"
        store.active_full_date = date(2023, 11, 15)

        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "incremental.tar.zst"
            archive.write_bytes(b"test archive path only")

            from unittest.mock import patch
            from tool.catalog_ingestion import listenbrainz_popularity_importer as module

            def fake_stream(_path, skip_until_line=0):
                rows = [
                    listen(RECORDING_A, listened_at=epoch_for(date(2023, 11, 16))),
                    listen(RECORDING_A, listened_at=epoch_for(date(2023, 8, 19))),
                    listen(RECORDING_B, listened_at=epoch_for(date(2023, 8, 18))),
                ]
                for line, payload in enumerate(rows, start=1):
                    if line > skip_until_line:
                        yield line, payload

            with patch.object(module, "iter_listens_from_zst", fake_stream):
                stats = import_popularity_dump(
                    store,
                    archive,
                    snapshot_id="increment-20261116",
                    dump_kind="incremental",
                    base_snapshot_id="full-current",
                    window_end_date=date(2023, 11, 16),
                    batch_size=1,
                )

            self.assertEqual(stats.matched_listens, 3)
            self.assertEqual(stats.recent_window_listens, 2)
            self.assertEqual(
                store.current_daily_counts(),
                {
                    (RECORDING_A, date(2023, 11, 16)): 1,
                    (RECORDING_A, date(2023, 8, 19)): 1,
                },
            )

    def test_incremental_counts_require_the_active_full_snapshot(self):
        store = MemoryPopularityStore()
        store.active_full = "full-current"
        store.active_full_date = date(2023, 11, 15)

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
                        window_end_date=date(2023, 11, 16),
                    )

                with self.assertRaises(ValueError):
                    import_popularity_dump(
                        store,
                        archive,
                        snapshot_id="increment-old",
                        dump_kind="incremental",
                        base_snapshot_id="full-current",
                        window_end_date=date(2023, 11, 14),
                    )

                import_popularity_dump(
                    store,
                    archive,
                    snapshot_id="increment-1",
                    dump_kind="incremental",
                    base_snapshot_id="full-current",
                    window_end_date=date(2023, 11, 16),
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
                        window_end_date=WINDOW_END,
                    )

            self.assertEqual(
                store.checkpoints[("full-resume", "full")],
                (1, False, WINDOW_END),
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
                    window_end_date=WINDOW_END,
                )

            self.assertEqual(stats.lines_processed, 1)
            self.assertEqual(
                store.current_counts(),
                {RECORDING_A: 1, RECORDING_B: 1},
            )
            self.assertEqual(
                store.checkpoints[("full-resume", "full")],
                (2, True, WINDOW_END),
            )

    def test_cannot_resume_a_checkpoint_with_another_window_anchor(self):
        store = MemoryPopularityStore()

        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "full.tar.zst"
            archive.write_bytes(b"test archive path only")
            store.checkpoints[("full-resume", "full")] = (
                3,
                False,
                WINDOW_END,
            )
            with self.assertRaises(ValueError):
                import_popularity_dump(
                    store,
                    archive,
                    snapshot_id="full-resume",
                    dump_kind="full",
                    window_end_date=date(2023, 11, 16),
                )

    def test_new_full_snapshot_replaces_old_base_and_its_increments(self):
        store = MemoryPopularityStore()
        store.active_full = "full-old"
        store.active_full_date = date(2023, 11, 14)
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
                stats = import_popularity_dump(
                    store,
                    archive,
                    snapshot_id="full-new",
                    dump_kind="full",
                    window_end_date=WINDOW_END,
                )

        self.assertTrue(stats.activated_full_snapshot)
        self.assertEqual(store.active_full, "full-new")
        self.assertEqual(store.current_counts(), {RECORDING_B: 1})
        self.assertEqual(store.current_daily_counts(), {(RECORDING_B, date(2023, 11, 14)): 1})

    def test_older_full_snapshot_cannot_replace_a_newer_active_base(self):
        store = MemoryPopularityStore()
        store.active_full = "full-newer"
        store.active_full_date = date(2023, 11, 16)

        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "full-older.tar.zst"
            archive.write_bytes(b"test archive path only")

            from unittest.mock import patch
            from tool.catalog_ingestion import listenbrainz_popularity_importer as module

            def empty_stream(_path, skip_until_line=0):
                if False:
                    yield 0, {}

            with patch.object(module, "iter_listens_from_zst", empty_stream):
                stats = import_popularity_dump(
                    store,
                    archive,
                    snapshot_id="full-older",
                    dump_kind="full",
                    window_end_date=date(2023, 11, 15),
                )

        self.assertFalse(stats.activated_full_snapshot)
        self.assertEqual(store.active_full, "full-newer")

    def test_completed_snapshot_is_not_counted_twice(self):
        store = MemoryPopularityStore()
        store.active_full = "full-1"
        store.active_full_date = WINDOW_END
        store.checkpoints[("full-1", "full")] = (
            10,
            True,
            WINDOW_END,
        )

        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "full.tar.zst"
            archive.write_bytes(b"test archive path only")
            stats = import_popularity_dump(
                store,
                archive,
                snapshot_id="full-1",
                dump_kind="full",
                window_end_date=WINDOW_END,
            )

        self.assertTrue(stats.skipped_completed)
        self.assertTrue(stats.activated_full_snapshot)
        self.assertEqual(store.current_counts(), {})


if __name__ == "__main__":
    unittest.main()

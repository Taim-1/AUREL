from __future__ import annotations

import io
import json
import tarfile
import tempfile
import unittest
from pathlib import Path

from tool.catalog_ingestion.musicbrainz_jsonl_importer import (
    AppearanceRow,
    ArtistRow,
    Batch,
    ImportStats,
    clean_mbid,
    clean_isrcs,
    import_entity_dump,
    handle_artist,
    handle_recording,
    handle_release,
    iter_jsonl_member,
    parse_recording_entity,
)


ARTIST_A = "11111111-1111-4111-8111-111111111111"
RECORDING_A = "22222222-2222-4222-8222-222222222222"
RECORDING_B = "33333333-3333-4333-8333-333333333333"
RELEASE_A = "44444444-4444-4444-8444-444444444444"
RELEASE_B = "55555555-5555-4555-8555-555555555555"


def artist_credit():
    return [
        {
            "name": "Example Artist",
            "artist": {
                "id": ARTIST_A,
                "name": "Example Artist",
                "sort-name": "Artist, Example",
                "type": "Person",
            },
            "joinphrase": "",
        }
    ]


def recording(mbid, title):
    return {
        "id": mbid,
        "title": title,
        "length": 210000,
        "artist-credit": artist_credit(),
        "isrcs": ["US-ABC-24-00001"],
        "annotation": "must not be indexed",
        "genres": [{"name": "restricted-derived-field"}],
        "ratings": {"rating": 5},
        "tags": [{"name": "tag"}],
    }


def release(mbid, title, recording_items):
    return {
        "id": mbid,
        "title": title,
        "date": "2024",
        "country": "US",
        "status": "Official",
        "release-group": {
            "id": "66666666-6666-4666-8666-666666666666"
        },
        "artist-credit": artist_credit(),
        "media": [
            {
                "position": 1,
                "tracks": [
                    {
                        "id": "77777777-7777-4777-8777-777777777777",
                        "position": index,
                        "number": str(index),
                        "title": item["title"],
                        "length": item["length"],
                        "recording": item,
                    }
                    for index, item in enumerate(recording_items, start=1)
                ],
            }
        ],
    }


def make_archive(path: Path, entity_name: str, entities: list[dict]):
    content = b"".join(
        json.dumps(entity).encode("utf-8") + b"\n" for entity in entities
    )
    info = tarfile.TarInfo(f"mbdump/{entity_name}")
    info.size = len(content)
    with tarfile.open(path, mode="w:xz") as archive:
        archive.addfile(info, io.BytesIO(content))


class MemoryStore:
    def __init__(self):
        self.artists = {}
        self.recordings = {}
        self.releases = {}
        self.appearances = {}
        self.checkpoints = {}
        self.artist_snapshots = {}
        self.recording_snapshots = {}
        self.release_snapshots = {}
        self.appearance_snapshots = {}
        self.active_snapshot_id = None

    def get_checkpoint(self, snapshot_id, dump_kind):
        return self.checkpoints.get((snapshot_id, dump_kind), (0, False))

    def get_active_snapshot(self):
        return self.active_snapshot_id

    def save_batch(
        self, snapshot_id, dump_kind, last_line_number, completed, batch
    ):
        self.artists.update(batch.artists)
        self.recordings.update(batch.recordings)
        self.releases.update(batch.releases)
        self.appearances.update(batch.appearances)
        self.artist_snapshots.setdefault(snapshot_id, {}).update(batch.artists)
        self.recording_snapshots.setdefault(snapshot_id, {}).update(batch.recordings)
        self.release_snapshots.setdefault(snapshot_id, {}).update(batch.releases)
        self.appearance_snapshots.setdefault(snapshot_id, {}).update(batch.appearances)
        self.checkpoints[(snapshot_id, dump_kind)] = (last_line_number, completed)
        done = {
            kind
            for (saved_snapshot, kind), (_, is_done) in self.checkpoints.items()
            if saved_snapshot == snapshot_id and is_done
        }
        if done == {"artist", "recording", "release"}:
            if self.active_snapshot_id is None or snapshot_id > self.active_snapshot_id:
                self.active_snapshot_id = snapshot_id
        return self.active_snapshot_id == snapshot_id

    @property
    def current_recordings(self):
        return self.recording_snapshots.get(self.active_snapshot_id, {})


class MusicBrainzImporterTests(unittest.TestCase):
    def test_invalid_mbid_is_rejected(self):
        self.assertIsNone(clean_mbid("not-an-mbid"))
        self.assertEqual(clean_mbid(RECORDING_A), RECORDING_A)

    def test_isrc_cleaning_requires_standard_shape_and_deduplicates(self):
        self.assertEqual(
            clean_isrcs(
                [
                    "US-ABC-24-00001",
                    "usabc2400001",
                    "123456789012",
                    "USABC2X00001",
                    "US-ABC-24-0000A",
                    None,
                ]
            ),
            ("USABC2400001",),
        )

    def test_isrc_cleaning_rejects_non_list_payloads(self):
        self.assertEqual(clean_isrcs(None), ())
        self.assertEqual(clean_isrcs("USABC2400001"), ())

    def test_only_cc0_core_fields_are_selected(self):
        row, artists = parse_recording_entity(
            recording(RECORDING_A, "Original Version"),
            "20261128-001001",
        )
        self.assertIsNotNone(row)
        self.assertEqual(row.title, "Original Version")
        self.assertEqual(row.isrcs, ("USABC2400001",))
        self.assertEqual(row.artist_mbids, (ARTIST_A,))
        self.assertEqual(len(artists), 1)
        self.assertFalse(hasattr(row, "annotation"))
        self.assertFalse(hasattr(row, "genres"))
        self.assertFalse(hasattr(row, "ratings"))
        self.assertFalse(hasattr(row, "tags"))

    def test_release_dump_deduplicates_recordings_but_keeps_appearances(self):
        with tempfile.TemporaryDirectory() as temporary:
            root = Path(temporary)
            recording_dump = root / "recording.tar.xz"
            release_dump = root / "release.tar.xz"

            make_archive(
                recording_dump,
                "recording",
                [recording(RECORDING_A, "Original Version")],
            )
            make_archive(
                release_dump,
                "release",
                [
                    release(
                        RELEASE_A,
                        "First Album",
                        [recording(RECORDING_A, "Original Version")],
                    ),
                    release(
                        RELEASE_B,
                        "Second Album",
                        [
                            recording(RECORDING_A, "Original Version"),
                            recording(RECORDING_B, "Live Version"),
                        ],
                    ),
                ],
            )

            store = MemoryStore()
            import_entity_dump(
                store,
                recording_dump,
                "recording",
                "20261128-001001",
                1,
                handle_recording,
            )
            import_entity_dump(
                store,
                release_dump,
                "release",
                "20261128-001001",
                1,
                handle_release,
            )

            self.assertEqual(len(store.recordings), 2)
            self.assertEqual(len(store.releases), 2)
            self.assertEqual(len(store.appearances), 3)
            self.assertIn(RECORDING_A, store.recordings)
            self.assertIn(RECORDING_B, store.recordings)
            self.assertEqual(
                store.recordings[RECORDING_B].title,
                "Live Version",
            )
            self.assertEqual(len(store.artists), 1)

    def test_different_recording_ids_remain_distinct_versions(self):
        original, _ = parse_recording_entity(
            recording(RECORDING_A, "Song"),
            "snapshot",
        )
        remix, _ = parse_recording_entity(
            recording(RECORDING_B, "Song (Remix)"),
            "snapshot",
        )
        self.assertNotEqual(original.mbid, remix.mbid)

    def test_incomplete_snapshot_does_not_replace_active_catalog(self):
        store = MemoryStore()
        old_batch = Batch(last_line_number=1)
        old_batch.add_recording(
            parse_recording_entity(
                recording(RECORDING_A, "Old Active Track"),
                "20261127-001001",
            )[0]
        )
        for kind, batch in (
            ("artist", Batch(last_line_number=1)),
            ("recording", old_batch),
            ("release", Batch(last_line_number=1)),
        ):
            store.save_batch("20261127-001001", kind, 1, True, batch)
        self.assertEqual(store.active_snapshot_id, "20261127-001001")

        new_batch = Batch(last_line_number=1)
        new_batch.add_recording(
            parse_recording_entity(
                recording(RECORDING_B, "New Staged Track"),
                "20261128-001001",
            )[0]
        )
        store.save_batch("20261128-001001", "artist", 1, True, Batch(last_line_number=1))
        store.save_batch("20261128-001001", "recording", 1, True, new_batch)
        self.assertEqual(store.active_snapshot_id, "20261127-001001")
        self.assertNotIn(RECORDING_B, store.current_recordings)

        store.save_batch("20261128-001001", "release", 1, True, Batch(last_line_number=1))
        self.assertEqual(store.active_snapshot_id, "20261128-001001")
        self.assertIn(RECORDING_B, store.current_recordings)
        self.assertNotIn(RECORDING_A, store.current_recordings)

    def test_older_snapshot_cannot_roll_active_catalog_back(self):
        store = MemoryStore()
        for kind in ("artist", "recording", "release"):
            store.save_batch("20261128-001001", kind, 1, True, Batch(last_line_number=1))
        for kind in ("artist", "recording", "release"):
            store.save_batch("20261127-001001", kind, 1, True, Batch(last_line_number=1))
        self.assertEqual(store.active_snapshot_id, "20261128-001001")

    def test_checkpoint_makes_import_idempotent(self):
        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "artist.tar.xz"
            make_archive(
                archive,
                "artist",
                [
                    {
                        "id": ARTIST_A,
                        "name": "Example Artist",
                        "sort-name": "Artist, Example",
                    }
                ],
            )
            store = MemoryStore()
            first = import_entity_dump(
                store, archive, "artist", "20261128-001001", 1, handle_artist
            )
            second = import_entity_dump(
                store, archive, "artist", "20261128-001001", 1, handle_artist
            )

            self.assertEqual(first.lines_processed, 1)
            self.assertFalse(first.skipped_completed)
            self.assertTrue(second.skipped_completed)
            self.assertEqual(len(store.artists), 1)

    def test_stream_reader_requires_expected_archive_member(self):
        with tempfile.TemporaryDirectory() as temporary:
            archive = Path(temporary) / "wrong.tar.xz"
            make_archive(archive, "release", [])
            with self.assertRaises(Exception):
                list(iter_jsonl_member(archive, "recording"))


if __name__ == "__main__":
    unittest.main()


from __future__ import annotations

import argparse
import json
import os
import re
import subprocess
import tarfile
import uuid
from dataclasses import asdict, dataclass, field
from pathlib import Path, PurePosixPath
from typing import Any, Protocol


MUSICBRAINZ_SIGNING_FINGERPRINT = "D5E63B4BDCCE195642948684B8FC2375C777580F"
ENTITY_MEMBER_PREFIX = "mbdump/"
SNAPSHOT_ID_PATTERN = re.compile(r"^\d{8}-\d{6}$")
ISRC_PATTERN = re.compile(r"^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$")


class DumpFormatError(RuntimeError):
    """Raised when an official JSON dump is malformed or incomplete."""


def clean_mbid(value: Any) -> str | None:
    if not isinstance(value, str):
        return None
    candidate = value.strip().lower()
    try:
        return str(uuid.UUID(candidate))
    except (ValueError, AttributeError):
        return None


def clean_text(value: Any) -> str:
    return value.strip() if isinstance(value, str) else ""


def positive_int(value: Any, fallback: int | None = None) -> int | None:
    try:
        parsed = int(value)
    except (TypeError, ValueError):
        return fallback
    return parsed if parsed > 0 else fallback


def clean_isrcs(value: Any) -> tuple[str, ...]:
    if not isinstance(value, list):
        return ()
    result: set[str] = set()
    for item in value:
        normalized = re.sub(r"[-\s]", "", clean_text(item)).upper()
        if ISRC_PATTERN.fullmatch(normalized):
            result.add(normalized)
    return tuple(sorted(result))


@dataclass(frozen=True, slots=True)
class ArtistRow:
    mbid: str
    name: str
    sort_name: str
    artist_type: str
    disambiguation: str


@dataclass(frozen=True, slots=True)
class RecordingRow:
    mbid: str
    title: str
    length_ms: int | None
    artist_credit: str
    artist_mbids: tuple[str, ...]
    isrcs: tuple[str, ...]
    first_release_date: str
    disambiguation: str
    snapshot_id: str


@dataclass(frozen=True, slots=True)
class ReleaseRow:
    mbid: str
    title: str
    release_date: str
    country: str
    status: str
    release_group_mbid: str | None
    artist_credit: str
    artist_mbids: tuple[str, ...]
    snapshot_id: str


@dataclass(frozen=True, slots=True)
class AppearanceRow:
    release_mbid: str
    medium_position: int
    track_position: int
    track_mbid: str | None
    recording_mbid: str
    title: str
    length_ms: int | None
    snapshot_id: str


@dataclass(slots=True)
class Batch:
    last_line_number: int
    pending_lines: int = 0
    artists: dict[str, ArtistRow] = field(default_factory=dict)
    recordings: dict[str, RecordingRow] = field(default_factory=dict)
    releases: dict[str, ReleaseRow] = field(default_factory=dict)
    appearances: dict[tuple[str, int, int], AppearanceRow] = field(default_factory=dict)

    def add_artist(self, row: ArtistRow) -> None:
        self.artists[row.mbid] = row

    def add_recording(self, row: RecordingRow) -> None:
        self.recordings[row.mbid] = row

    def add_release(self, row: ReleaseRow) -> None:
        self.releases[row.mbid] = row

    def add_appearance(self, row: AppearanceRow) -> None:
        self.appearances[(row.release_mbid, row.medium_position, row.track_position)] = row


@dataclass(slots=True)
class ImportStats:
    dump_kind: str
    snapshot_id: str
    lines_processed: int = 0
    artists_written: int = 0
    recordings_written: int = 0
    releases_written: int = 0
    appearances_written: int = 0
    skipped_completed: bool = False
    activated_snapshot: bool = False


class CatalogStore(Protocol):
    def get_checkpoint(self, snapshot_id: str, dump_kind: str) -> tuple[int, bool]:
        ...

    def get_active_snapshot(self) -> str | None:
        ...

    def save_batch(
        self,
        snapshot_id: str,
        dump_kind: str,
        last_line_number: int,
        completed: bool,
        batch: Batch,
    ) -> bool:
        ...


def parse_artist_credit(raw_credit: Any) -> tuple[str, tuple[str, ...], tuple[ArtistRow, ...]]:
    if isinstance(raw_credit, str):
        return clean_text(raw_credit), (), ()
    if not isinstance(raw_credit, list):
        return "", (), ()

    parts: list[str] = []
    artist_ids: list[str] = []
    artists: dict[str, ArtistRow] = {}

    for item in raw_credit:
        if isinstance(item, str):
            parts.append(item)
            continue
        if not isinstance(item, dict):
            continue

        raw_artist = item.get("artist")
        if isinstance(raw_artist, dict):
            artist_mbid = clean_mbid(raw_artist.get("id"))
            artist_name = clean_text(raw_artist.get("name"))
            sort_name = clean_text(raw_artist.get("sort-name")) or artist_name
            if artist_mbid and artist_name:
                artists[artist_mbid] = ArtistRow(
                    mbid=artist_mbid,
                    name=artist_name,
                    sort_name=sort_name,
                    artist_type=clean_text(raw_artist.get("type")),
                    disambiguation=clean_text(raw_artist.get("disambiguation")),
                )
                artist_ids.append(artist_mbid)

        credit_name = clean_text(item.get("name"))
        if not credit_name and isinstance(raw_artist, dict):
            credit_name = clean_text(raw_artist.get("name"))
        parts.append(credit_name)
        parts.append(clean_text(item.get("joinphrase")))

    credit = "".join(parts).strip()
    return credit, tuple(dict.fromkeys(artist_ids)), tuple(artists.values())


def parse_artist_entity(payload: dict[str, Any]) -> ArtistRow | None:
    mbid = clean_mbid(payload.get("id"))
    name = clean_text(payload.get("name"))
    if not mbid or not name:
        return None
    return ArtistRow(
        mbid=mbid,
        name=name,
        sort_name=clean_text(payload.get("sort-name")) or name,
        artist_type=clean_text(payload.get("type")),
        disambiguation=clean_text(payload.get("disambiguation")),
    )


def parse_recording_entity(
    payload: dict[str, Any],
    snapshot_id: str,
    fallback_credit: Any = None,
) -> tuple[RecordingRow | None, tuple[ArtistRow, ...]]:
    mbid = clean_mbid(payload.get("id"))
    title = clean_text(payload.get("title"))
    if not mbid or not title:
        return None, ()

    raw_credit = payload.get("artist-credit") or fallback_credit
    credit, artist_mbids, artists = parse_artist_credit(raw_credit)
    return (
        RecordingRow(
            mbid=mbid,
            title=title,
            length_ms=positive_int(payload.get("length")),
            artist_credit=credit,
            artist_mbids=artist_mbids,
            isrcs=clean_isrcs(payload.get("isrcs")),
            first_release_date=clean_text(payload.get("first-release-date")),
            disambiguation=clean_text(payload.get("disambiguation")),
            snapshot_id=snapshot_id,
        ),
        artists,
    )


def parse_release_entity(
    payload: dict[str, Any],
    snapshot_id: str,
) -> tuple[ReleaseRow | None, tuple[ArtistRow, ...]]:
    mbid = clean_mbid(payload.get("id"))
    title = clean_text(payload.get("title"))
    if not mbid or not title:
        return None, ()

    credit, artist_mbids, artists = parse_artist_credit(payload.get("artist-credit"))
    release_group = payload.get("release-group")
    release_group_mbid = (
        clean_mbid(release_group.get("id"))
        if isinstance(release_group, dict)
        else None
    )
    return (
        ReleaseRow(
            mbid=mbid,
            title=title,
            release_date=clean_text(payload.get("date")),
            country=clean_text(payload.get("country")),
            status=clean_text(payload.get("status")),
            release_group_mbid=release_group_mbid,
            artist_credit=credit,
            artist_mbids=artist_mbids,
            snapshot_id=snapshot_id,
        ),
        artists,
    )


def iter_jsonl_member(
    archive_path: Path,
    entity_name: str,
    skip_until_line: int = 0,
):
    """Stream one JSONL member from a MusicBrainz .tar.xz archive."""
    expected_suffix = f"{ENTITY_MEMBER_PREFIX}{entity_name}"
    found = False

    with archive_path.open("rb") as source:
        with tarfile.open(fileobj=source, mode="r|xz") as archive:
            for member in archive:
                if not member.isfile():
                    continue
                member_name = PurePosixPath(member.name).as_posix()
                if not (
                    member_name == expected_suffix
                    or member_name.endswith(f"/{expected_suffix}")
                ):
                    continue
                if found:
                    raise DumpFormatError(
                        f"{archive_path} contains more than one {expected_suffix} member."
                    )
                found = True
                stream = archive.extractfile(member)
                if stream is None:
                    raise DumpFormatError(
                        f"Unable to read {expected_suffix} from {archive_path}."
                    )
                with stream:
                    for line_number, raw_line in enumerate(stream, start=1):
                        if line_number <= skip_until_line or not raw_line.strip():
                            continue
                        try:
                            payload = json.loads(raw_line)
                        except (json.JSONDecodeError, UnicodeDecodeError) as error:
                            raise DumpFormatError(
                                f"Invalid JSON in {archive_path} at {entity_name} line {line_number}: {error}"
                            ) from error
                        if not isinstance(payload, dict):
                            raise DumpFormatError(
                                f"Expected a JSON object in {archive_path} at line {line_number}."
                            )
                        yield line_number, payload

    if not found:
        raise DumpFormatError(
            f"Archive member {expected_suffix!r} was not found in {archive_path}."
        )


def _flush(
    store: CatalogStore,
    snapshot_id: str,
    dump_kind: str,
    batch: Batch,
    completed: bool,
    stats: ImportStats,
) -> tuple[Batch, bool]:
    active = store.save_batch(
        snapshot_id=snapshot_id,
        dump_kind=dump_kind,
        last_line_number=batch.last_line_number,
        completed=completed,
        batch=batch,
    )
    stats.artists_written += len(batch.artists)
    stats.recordings_written += len(batch.recordings)
    stats.releases_written += len(batch.releases)
    stats.appearances_written += len(batch.appearances)
    return Batch(last_line_number=batch.last_line_number), active


def import_entity_dump(
    store: CatalogStore,
    archive_path: Path,
    entity_name: str,
    snapshot_id: str,
    batch_size: int,
    handler,
) -> ImportStats:
    if batch_size <= 0:
        raise ValueError("batch_size must be greater than zero.")
    if not SNAPSHOT_ID_PATTERN.fullmatch(snapshot_id):
        raise ValueError("snapshot_id must use YYYYMMDD-HHMMSS.")
    if entity_name not in {"artist", "recording", "release"}:
        raise ValueError(f"Unsupported entity dump: {entity_name}")

    last_line, completed = store.get_checkpoint(snapshot_id, entity_name)
    stats = ImportStats(dump_kind=entity_name, snapshot_id=snapshot_id)
    if completed:
        stats.skipped_completed = True
        stats.activated_snapshot = store.get_active_snapshot() == snapshot_id
        return stats

    batch = Batch(last_line_number=last_line)
    snapshot_is_active = False
    for line_number, payload in iter_jsonl_member(
        archive_path,
        entity_name,
        skip_until_line=last_line,
    ):
        batch.last_line_number = line_number
        batch.pending_lines += 1
        stats.lines_processed += 1
        handler(payload, snapshot_id, batch)

        if batch.pending_lines >= batch_size:
            batch, snapshot_is_active = _flush(
                store, snapshot_id, entity_name, batch, False, stats
            )

    batch, snapshot_is_active = _flush(
        store, snapshot_id, entity_name, batch, True, stats
    )
    stats.activated_snapshot = (
        snapshot_is_active or store.get_active_snapshot() == snapshot_id
    )
    return stats


def handle_artist(payload: dict[str, Any], _snapshot_id: str, batch: Batch) -> None:
    row = parse_artist_entity(payload)
    if row:
        batch.add_artist(row)


def handle_recording(payload: dict[str, Any], snapshot_id: str, batch: Batch) -> None:
    row, artists = parse_recording_entity(payload, snapshot_id)
    for artist in artists:
        batch.add_artist(artist)
    if row:
        batch.add_recording(row)


def handle_release(payload: dict[str, Any], snapshot_id: str, batch: Batch) -> None:
    release, release_artists = parse_release_entity(payload, snapshot_id)
    if release is None:
        return

    batch.add_release(release)
    for artist in release_artists:
        batch.add_artist(artist)

    media_items = payload.get("media")
    if not isinstance(media_items, list):
        return

    for media_index, medium in enumerate(media_items, start=1):
        if not isinstance(medium, dict):
            continue
        medium_position = positive_int(medium.get("position"), media_index)
        tracks = medium.get("tracks")
        if not isinstance(tracks, list):
            continue

        for track_index, track in enumerate(tracks, start=1):
            if not isinstance(track, dict):
                continue
            raw_recording = track.get("recording")
            if not isinstance(raw_recording, dict):
                continue

            fallback_credit = (
                track.get("artist-credit")
                or payload.get("artist-credit")
            )
            recording, recording_artists = parse_recording_entity(
                raw_recording,
                snapshot_id,
                fallback_credit=fallback_credit,
            )
            for artist in recording_artists:
                batch.add_artist(artist)
            if recording is None:
                continue

            batch.add_recording(recording)
            batch.add_appearance(
                AppearanceRow(
                    release_mbid=release.mbid,
                    medium_position=medium_position or media_index,
                    track_position=positive_int(
                        track.get("position"),
                        positive_int(track.get("number"), track_index),
                    )
                    or track_index,
                    track_mbid=clean_mbid(track.get("id")),
                    recording_mbid=recording.mbid,
                    title=clean_text(track.get("title")) or recording.title,
                    length_ms=positive_int(track.get("length"))
                    or recording.length_ms,
                    snapshot_id=snapshot_id,
                )
            )


def verify_dump_signature(archive_path: Path, signature_path: Path) -> None:
    """Verify an official MusicBrainz dump signature and its signing key."""
    command = [
        "gpg",
        "--batch",
        "--status-fd=1",
        "--verify",
        str(signature_path),
        str(archive_path),
    ]
    try:
        result = subprocess.run(
            command,
            check=False,
            capture_output=True,
            text=True,
        )
    except FileNotFoundError as error:
        raise RuntimeError(
            "GnuPG is required. Install gpg and import the MusicBrainz dump signing key."
        ) from error

    valid_fingerprints = []
    for line in result.stdout.splitlines():
        parts = line.split()
        if len(parts) >= 3 and parts[0] == "[GNUPG:]" and parts[1] == "VALIDSIG":
            valid_fingerprints.append(parts[2].upper())

    if result.returncode != 0:
        raise RuntimeError(
            f"Signature verification failed for {archive_path}: {result.stderr.strip()}"
        )
    if MUSICBRAINZ_SIGNING_FINGERPRINT not in valid_fingerprints:
        raise RuntimeError(
            f"{archive_path} was not signed by the pinned MusicBrainz dump key "
            f"{MUSICBRAINZ_SIGNING_FINGERPRINT}."
        )


class PostgresCatalogStore:
    """PostgreSQL writer. psycopg is imported only when a real import starts."""

    def __init__(self, connection: Any):
        self.connection = connection

    @classmethod
    def connect(cls, database_url: str) -> "PostgresCatalogStore":
        try:
            import psycopg
        except ImportError as error:
            raise RuntimeError(
                "Install tool/catalog_ingestion/requirements.txt to use PostgreSQL."
            ) from error
        return cls(psycopg.connect(database_url, autocommit=True))

    def ensure_schema(self) -> None:
        schema = Path(__file__).with_name("schema.sql").read_text(
            encoding="utf-8"
        )
        with self.connection.transaction():
            self.connection.execute(schema)

    def get_checkpoint(self, snapshot_id: str, dump_kind: str) -> tuple[int, bool]:
        row = self.connection.execute(
            """
            SELECT last_line_number, completed
            FROM aurel_catalog_import_checkpoints
            WHERE snapshot_id = %s AND dump_kind = %s
            """,
            (snapshot_id, dump_kind),
        ).fetchone()
        if row is None:
            return 0, False
        return int(row[0]), bool(row[1])

    def get_active_snapshot(self) -> str | None:
        row = self.connection.execute(
            """
            SELECT active_snapshot_id
            FROM aurel_mb_catalog_state
            WHERE state_key = 'musicbrainz-core'
            """
        ).fetchone()
        return str(row[0]) if row and row[0] else None

    def save_batch(
        self,
        snapshot_id: str,
        dump_kind: str,
        last_line_number: int,
        completed: bool,
        batch: Batch,
    ) -> bool:
        active = False
        with self.connection.transaction():
            with self.connection.cursor() as cursor:
                cursor.execute(
                    """
                    INSERT INTO aurel_mb_catalog_snapshots (snapshot_id)
                    VALUES (%s)
                    ON CONFLICT (snapshot_id) DO NOTHING
                    """,
                    (snapshot_id,),
                )
                if batch.artists:
                    cursor.executemany(
                        """
                        INSERT INTO aurel_mb_artists
                            (mbid, name, sort_name, artist_type, disambiguation)
                        VALUES (%s, %s, %s, %s, %s)
                        ON CONFLICT (mbid) DO UPDATE SET
                            name = CASE WHEN EXCLUDED.name <> ''
                                THEN EXCLUDED.name ELSE aurel_mb_artists.name END,
                            sort_name = CASE WHEN EXCLUDED.sort_name <> ''
                                THEN EXCLUDED.sort_name ELSE aurel_mb_artists.sort_name END,
                            artist_type = COALESCE(EXCLUDED.artist_type, aurel_mb_artists.artist_type),
                            disambiguation = COALESCE(EXCLUDED.disambiguation, aurel_mb_artists.disambiguation)
                        """,
                        [
                            (
                                row.mbid,
                                row.name,
                                row.sort_name,
                                row.artist_type or None,
                                row.disambiguation or None,
                            )
                            for row in batch.artists.values()
                        ],
                    )
                    cursor.executemany(
                        """
                        INSERT INTO aurel_mb_artist_snapshot_rows
                            (snapshot_id, mbid, name, sort_name, artist_type, disambiguation)
                        VALUES (%s, %s, %s, %s, %s, %s)
                        ON CONFLICT (snapshot_id, mbid) DO UPDATE SET
                            name = EXCLUDED.name,
                            sort_name = EXCLUDED.sort_name,
                            artist_type = EXCLUDED.artist_type,
                            disambiguation = EXCLUDED.disambiguation
                        """,
                        [
                            (snapshot_id, row.mbid, row.name, row.sort_name,
                             row.artist_type or None, row.disambiguation or None)
                            for row in batch.artists.values()
                        ],
                    )

                if batch.recordings:
                    cursor.executemany(
                        """
                        INSERT INTO aurel_mb_recordings
                            (mbid, title, length_ms, artist_credit, artist_mbids,
                             isrcs, first_release_date, disambiguation, source_snapshot)
                        VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)
                        ON CONFLICT (mbid) DO UPDATE SET
                            title = CASE WHEN EXCLUDED.title <> ''
                                THEN EXCLUDED.title ELSE aurel_mb_recordings.title END,
                            length_ms = COALESCE(EXCLUDED.length_ms, aurel_mb_recordings.length_ms),
                            artist_credit = CASE WHEN EXCLUDED.artist_credit <> ''
                                THEN EXCLUDED.artist_credit ELSE aurel_mb_recordings.artist_credit END,
                            artist_mbids = CASE WHEN cardinality(EXCLUDED.artist_mbids) > 0
                                THEN EXCLUDED.artist_mbids ELSE aurel_mb_recordings.artist_mbids END,
                            isrcs = CASE WHEN cardinality(EXCLUDED.isrcs) > 0
                                THEN EXCLUDED.isrcs ELSE aurel_mb_recordings.isrcs END,
                            first_release_date = COALESCE(EXCLUDED.first_release_date, aurel_mb_recordings.first_release_date),
                            disambiguation = COALESCE(EXCLUDED.disambiguation, aurel_mb_recordings.disambiguation),
                            source_snapshot = EXCLUDED.source_snapshot
                        """,
                        [
                            (
                                row.mbid,
                                row.title,
                                row.length_ms,
                                row.artist_credit,
                                list(row.artist_mbids),
                                list(row.isrcs),
                                row.first_release_date or None,
                                row.disambiguation or None,
                                row.snapshot_id,
                            )
                            for row in batch.recordings.values()
                        ],
                    )
                    cursor.executemany(
                        """
                        INSERT INTO aurel_mb_recording_snapshot_rows
                            (snapshot_id, mbid, title, length_ms, artist_credit,
                             artist_mbids, isrcs, first_release_date, disambiguation,
                             source_license)
                        VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s, 'CC0-1.0')
                        ON CONFLICT (snapshot_id, mbid) DO UPDATE SET
                            title = EXCLUDED.title,
                            length_ms = EXCLUDED.length_ms,
                            artist_credit = EXCLUDED.artist_credit,
                            artist_mbids = EXCLUDED.artist_mbids,
                            isrcs = EXCLUDED.isrcs,
                            first_release_date = EXCLUDED.first_release_date,
                            disambiguation = EXCLUDED.disambiguation
                        """,
                        [
                            (snapshot_id, row.mbid, row.title, row.length_ms,
                             row.artist_credit, list(row.artist_mbids),
                             list(row.isrcs), row.first_release_date or None,
                             row.disambiguation or None)
                            for row in batch.recordings.values()
                        ],
                    )

                if batch.releases:
                    cursor.executemany(
                        """
                        INSERT INTO aurel_mb_releases
                            (mbid, title, release_date, country, status,
                             release_group_mbid, artist_credit, artist_mbids, source_snapshot)
                        VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)
                        ON CONFLICT (mbid) DO UPDATE SET
                            title = CASE WHEN EXCLUDED.title <> ''
                                THEN EXCLUDED.title ELSE aurel_mb_releases.title END,
                            release_date = COALESCE(EXCLUDED.release_date, aurel_mb_releases.release_date),
                            country = COALESCE(EXCLUDED.country, aurel_mb_releases.country),
                            status = COALESCE(EXCLUDED.status, aurel_mb_releases.status),
                            release_group_mbid = COALESCE(EXCLUDED.release_group_mbid, aurel_mb_releases.release_group_mbid),
                            artist_credit = CASE WHEN EXCLUDED.artist_credit <> ''
                                THEN EXCLUDED.artist_credit ELSE aurel_mb_releases.artist_credit END,
                            artist_mbids = CASE WHEN cardinality(EXCLUDED.artist_mbids) > 0
                                THEN EXCLUDED.artist_mbids ELSE aurel_mb_releases.artist_mbids END,
                            source_snapshot = EXCLUDED.source_snapshot
                        """,
                        [
                            (
                                row.mbid,
                                row.title,
                                row.release_date or None,
                                row.country or None,
                                row.status or None,
                                row.release_group_mbid,
                                row.artist_credit,
                                list(row.artist_mbids),
                                row.snapshot_id,
                            )
                            for row in batch.releases.values()
                        ],
                    )
                    cursor.executemany(
                        """
                        INSERT INTO aurel_mb_release_snapshot_rows
                            (snapshot_id, mbid, title, release_date, country, status,
                             release_group_mbid, artist_credit, artist_mbids)
                        VALUES (%s, %s, %s, %s, %s, %s, %s, %s, %s)
                        ON CONFLICT (snapshot_id, mbid) DO UPDATE SET
                            title = EXCLUDED.title,
                            release_date = EXCLUDED.release_date,
                            country = EXCLUDED.country,
                            status = EXCLUDED.status,
                            release_group_mbid = EXCLUDED.release_group_mbid,
                            artist_credit = EXCLUDED.artist_credit,
                            artist_mbids = EXCLUDED.artist_mbids
                        """,
                        [
                            (snapshot_id, row.mbid, row.title,
                             row.release_date or None, row.country or None,
                             row.status or None, row.release_group_mbid,
                             row.artist_credit, list(row.artist_mbids))
                            for row in batch.releases.values()
                        ],
                    )

                if batch.appearances:
                    cursor.executemany(
                        """
                        INSERT INTO aurel_mb_release_track_appearances
                            (release_mbid, medium_position, track_position, track_mbid,
                             recording_mbid, title, length_ms, source_snapshot)
                        VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
                        ON CONFLICT (release_mbid, medium_position, track_position)
                        DO UPDATE SET
                            track_mbid = EXCLUDED.track_mbid,
                            recording_mbid = EXCLUDED.recording_mbid,
                            title = EXCLUDED.title,
                            length_ms = COALESCE(EXCLUDED.length_ms,
                                aurel_mb_release_track_appearances.length_ms),
                            source_snapshot = EXCLUDED.source_snapshot
                        """,
                        [
                            (
                                row.release_mbid,
                                row.medium_position,
                                row.track_position,
                                row.track_mbid,
                                row.recording_mbid,
                                row.title,
                                row.length_ms,
                                row.snapshot_id,
                            )
                            for row in batch.appearances.values()
                        ],
                    )
                    cursor.executemany(
                        """
                        INSERT INTO aurel_mb_appearance_snapshot_rows
                            (snapshot_id, release_mbid, medium_position, track_position,
                             track_mbid, recording_mbid, title, length_ms)
                        VALUES (%s, %s, %s, %s, %s, %s, %s, %s)
                        ON CONFLICT
                            (snapshot_id, release_mbid, medium_position, track_position)
                        DO UPDATE SET
                            track_mbid = EXCLUDED.track_mbid,
                            recording_mbid = EXCLUDED.recording_mbid,
                            title = EXCLUDED.title,
                            length_ms = EXCLUDED.length_ms
                        """,
                        [
                            (snapshot_id, row.release_mbid, row.medium_position,
                             row.track_position, row.track_mbid, row.recording_mbid,
                             row.title, row.length_ms)
                            for row in batch.appearances.values()
                        ],
                    )

                cursor.execute(
                    """
                    INSERT INTO aurel_catalog_import_checkpoints
                        (snapshot_id, dump_kind, last_line_number, completed, updated_at)
                    VALUES (%s, %s, %s, %s, now())
                    ON CONFLICT (snapshot_id, dump_kind) DO UPDATE SET
                        last_line_number = EXCLUDED.last_line_number,
                        completed = EXCLUDED.completed,
                        updated_at = now()
                    """,
                    (snapshot_id, dump_kind, last_line_number, completed),
                )

                if completed:
                    count = cursor.execute(
                        """
                        SELECT COUNT(*)
                        FROM aurel_catalog_import_checkpoints
                        WHERE snapshot_id = %s
                          AND dump_kind IN ('artist', 'recording', 'release')
                          AND completed
                        """,
                        (snapshot_id,),
                    ).fetchone()[0]
                    if count == 3:
                        cursor.execute(
                            """
                            INSERT INTO aurel_mb_catalog_state
                                (state_key, active_snapshot_id, updated_at)
                            VALUES ('musicbrainz-core', %s, now())
                            ON CONFLICT (state_key) DO UPDATE SET
                                active_snapshot_id = EXCLUDED.active_snapshot_id,
                                updated_at = now()
                            WHERE EXCLUDED.active_snapshot_id >
                                  aurel_mb_catalog_state.active_snapshot_id
                            RETURNING active_snapshot_id
                            """,
                            (snapshot_id,),
                        )
                        changed = cursor.fetchone()
                        if changed is not None:
                            active = True
                        else:
                            cursor.execute(
                                """
                                SELECT active_snapshot_id
                                FROM aurel_mb_catalog_state
                                WHERE state_key = 'musicbrainz-core'
                                """
                            )
                            current = cursor.fetchone()
                            active = bool(current and str(current[0]) == snapshot_id)
                        cursor.execute(
                            """
                            UPDATE aurel_mb_catalog_snapshots
                            SET activated_at = COALESCE(activated_at, now())
                            WHERE snapshot_id = %s
                            """,
                            (snapshot_id,),
                        )

        return active

    def close(self) -> None:
        self.connection.close()


def verify_all_signatures(arguments: argparse.Namespace) -> None:
    for dump_path, signature_path in (
        (arguments.artist_dump, arguments.artist_signature),
        (arguments.recording_dump, arguments.recording_signature),
        (arguments.release_dump, arguments.release_signature),
    ):
        verify_dump_signature(dump_path, signature_path)


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Stream signed MusicBrainz CC0 JSONL dumps into AUREL's PostgreSQL metadata index."
    )
    parser.add_argument("--snapshot-id", required=True)
    parser.add_argument("--artist-dump", type=Path, required=True)
    parser.add_argument("--artist-signature", type=Path, required=True)
    parser.add_argument("--recording-dump", type=Path, required=True)
    parser.add_argument("--recording-signature", type=Path, required=True)
    parser.add_argument("--release-dump", type=Path, required=True)
    parser.add_argument("--release-signature", type=Path, required=True)
    parser.add_argument("--batch-size", type=int, default=1000)
    arguments = parser.parse_args()

    if not SNAPSHOT_ID_PATTERN.fullmatch(arguments.snapshot_id):
        parser.error("--snapshot-id must use YYYYMMDD-HHMMSS.")

    database_url = os.environ.get("AUREL_CATALOG_DATABASE_URL", "").strip()
    if not database_url:
        parser.error("Set AUREL_CATALOG_DATABASE_URL to a PostgreSQL connection URL.")

    for path in (
        arguments.artist_dump,
        arguments.artist_signature,
        arguments.recording_dump,
        arguments.recording_signature,
        arguments.release_dump,
        arguments.release_signature,
    ):
        if not path.is_file():
            parser.error(f"Required dump or signature file does not exist: {path}")

    verify_all_signatures(arguments)
    store = PostgresCatalogStore.connect(database_url)
    try:
        store.ensure_schema()
        stats = [
            import_entity_dump(
                store,
                arguments.artist_dump,
                "artist",
                arguments.snapshot_id,
                arguments.batch_size,
                handle_artist,
            ),
            import_entity_dump(
                store,
                arguments.recording_dump,
                "recording",
                arguments.snapshot_id,
                arguments.batch_size,
                handle_recording,
            ),
            import_entity_dump(
                store,
                arguments.release_dump,
                "release",
                arguments.snapshot_id,
                arguments.batch_size,
                handle_release,
            ),
        ]
        refreshed_views: list[str] = []
        if store.get_active_snapshot() == arguments.snapshot_id:
            from tool.catalog_ingestion.refresh_popularity_rankings import (
                refresh_popularity_views,
            )

            refreshed_views = refresh_popularity_views(store.connection)
        print(
            json.dumps(
                {
                    "imports": [asdict(item) for item in stats],
                    "ranked_popularity_views_refreshed": refreshed_views,
                },
                ensure_ascii=False,
                indent=2,
            )
        )
    finally:
        store.close()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())


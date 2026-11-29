CREATE TABLE IF NOT EXISTS aurel_mb_artists (
    mbid TEXT PRIMARY KEY,
    name TEXT NOT NULL,
    sort_name TEXT NOT NULL,
    artist_type TEXT,
    disambiguation TEXT
);

CREATE TABLE IF NOT EXISTS aurel_mb_recordings (
    mbid TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    length_ms BIGINT,
    artist_credit TEXT NOT NULL DEFAULT '',
    artist_mbids TEXT[] NOT NULL DEFAULT '{}',
    isrcs TEXT[] NOT NULL DEFAULT '{}',
    first_release_date TEXT,
    disambiguation TEXT,
    source_snapshot TEXT NOT NULL,
    source_license TEXT NOT NULL DEFAULT 'CC0-1.0'
);

CREATE TABLE IF NOT EXISTS aurel_mb_releases (
    mbid TEXT PRIMARY KEY,
    title TEXT NOT NULL,
    release_date TEXT,
    country TEXT,
    status TEXT,
    release_group_mbid TEXT,
    artist_credit TEXT NOT NULL DEFAULT '',
    artist_mbids TEXT[] NOT NULL DEFAULT '{}',
    source_snapshot TEXT NOT NULL
);

CREATE TABLE IF NOT EXISTS aurel_mb_release_track_appearances (
    release_mbid TEXT NOT NULL REFERENCES aurel_mb_releases(mbid),
    medium_position INTEGER NOT NULL,
    track_position INTEGER NOT NULL,
    track_mbid TEXT,
    recording_mbid TEXT NOT NULL REFERENCES aurel_mb_recordings(mbid),
    title TEXT NOT NULL,
    length_ms BIGINT,
    source_snapshot TEXT NOT NULL,
    PRIMARY KEY (release_mbid, medium_position, track_position)
);

CREATE TABLE IF NOT EXISTS aurel_catalog_import_checkpoints (
    snapshot_id TEXT NOT NULL,
    dump_kind TEXT NOT NULL,
    last_line_number BIGINT NOT NULL DEFAULT 0,
    completed BOOLEAN NOT NULL DEFAULT FALSE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (snapshot_id, dump_kind)
);

CREATE INDEX IF NOT EXISTS aurel_mb_recordings_title_idx
    ON aurel_mb_recordings (lower(title));
CREATE INDEX IF NOT EXISTS aurel_mb_recordings_artist_mbids_gin_idx
    ON aurel_mb_recordings USING GIN (artist_mbids);
CREATE INDEX IF NOT EXISTS aurel_mb_recordings_isrcs_gin_idx
    ON aurel_mb_recordings USING GIN (isrcs);
CREATE INDEX IF NOT EXISTS aurel_mb_appearances_recording_idx
    ON aurel_mb_release_track_appearances (recording_mbid);
CREATE INDEX IF NOT EXISTS aurel_mb_releases_title_idx
    ON aurel_mb_releases (lower(title));


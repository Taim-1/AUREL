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



-- ListenBrainz public-listen popularity is stored only as aggregate counts.
-- No usernames, user IDs, timestamps or raw listen payloads are persisted.
CREATE TABLE IF NOT EXISTS aurel_listenbrainz_full_popularity (
    snapshot_id TEXT NOT NULL,
    recording_mbid TEXT NOT NULL,
    listen_count BIGINT NOT NULL CHECK (listen_count >= 0),
    PRIMARY KEY (snapshot_id, recording_mbid)
);

CREATE TABLE IF NOT EXISTS aurel_listenbrainz_incremental_popularity (
    incremental_snapshot_id TEXT NOT NULL,
    base_snapshot_id TEXT NOT NULL,
    recording_mbid TEXT NOT NULL,
    listen_count BIGINT NOT NULL CHECK (listen_count >= 0),
    PRIMARY KEY (incremental_snapshot_id, recording_mbid)
);

CREATE TABLE IF NOT EXISTS aurel_listenbrainz_import_checkpoints (
    snapshot_id TEXT NOT NULL,
    dump_kind TEXT NOT NULL CHECK (dump_kind IN ('full', 'incremental')),
    base_snapshot_id TEXT,
    last_line_number BIGINT NOT NULL DEFAULT 0,
    completed BOOLEAN NOT NULL DEFAULT FALSE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (snapshot_id, dump_kind)
);

CREATE TABLE IF NOT EXISTS aurel_listenbrainz_catalog_state (
    state_key TEXT PRIMARY KEY,
    active_full_snapshot_id TEXT NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS aurel_listenbrainz_full_recording_idx
    ON aurel_listenbrainz_full_popularity (recording_mbid);
CREATE INDEX IF NOT EXISTS aurel_listenbrainz_incremental_recording_idx
    ON aurel_listenbrainz_incremental_popularity (recording_mbid);

CREATE OR REPLACE VIEW aurel_listenbrainz_current_recording_popularity AS
SELECT combined.recording_mbid, SUM(combined.listen_count)::BIGINT AS listen_count
FROM (
    SELECT base_counts.recording_mbid, base_counts.listen_count
    FROM aurel_listenbrainz_full_popularity AS base_counts
    JOIN aurel_listenbrainz_catalog_state AS state
      ON state.state_key = 'public-listens'
     AND state.active_full_snapshot_id = base_counts.snapshot_id
    UNION ALL
    SELECT delta_counts.recording_mbid, delta_counts.listen_count
    FROM aurel_listenbrainz_incremental_popularity AS delta_counts
    JOIN aurel_listenbrainz_catalog_state AS state
      ON state.state_key = 'public-listens'
     AND state.active_full_snapshot_id = delta_counts.base_snapshot_id
) AS combined
GROUP BY combined.recording_mbid;



-- Canonical recording redirects are a CC0 representative-version mapping.
-- They are used for popularity roll-up only: source MBIDs remain untouched.
CREATE TABLE IF NOT EXISTS aurel_mb_canonical_recording_redirects (
    snapshot_id TEXT NOT NULL,
    recording_mbid TEXT NOT NULL,
    canonical_recording_mbid TEXT NOT NULL,
    canonical_release_mbid TEXT,
    PRIMARY KEY (snapshot_id, recording_mbid)
);

CREATE TABLE IF NOT EXISTS aurel_mb_canonical_import_checkpoints (
    snapshot_id TEXT PRIMARY KEY,
    last_line_number BIGINT NOT NULL DEFAULT 0,
    completed BOOLEAN NOT NULL DEFAULT FALSE,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE TABLE IF NOT EXISTS aurel_mb_canonical_catalog_state (
    state_key TEXT PRIMARY KEY,
    active_snapshot_id TEXT NOT NULL,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS aurel_mb_canonical_recordings_canonical_idx
    ON aurel_mb_canonical_recording_redirects
       (snapshot_id, canonical_recording_mbid);

CREATE OR REPLACE VIEW aurel_listenbrainz_canonical_recording_popularity AS
SELECT
    COALESCE(redirect.canonical_recording_mbid, raw.recording_mbid)
        AS canonical_recording_mbid,
    SUM(raw.listen_count)::BIGINT AS community_listen_events,
    COUNT(DISTINCT raw.recording_mbid)::BIGINT AS source_recording_variants
FROM aurel_listenbrainz_current_recording_popularity AS raw
LEFT JOIN aurel_mb_canonical_catalog_state AS state
  ON state.state_key = 'recording-canonical'
LEFT JOIN aurel_mb_canonical_recording_redirects AS redirect
  ON redirect.snapshot_id = state.active_snapshot_id
 AND redirect.recording_mbid = raw.recording_mbid
GROUP BY COALESCE(redirect.canonical_recording_mbid, raw.recording_mbid);

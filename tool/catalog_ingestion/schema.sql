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


-- Versioned MusicBrainz rows stay isolated until a complete three-file snapshot
-- has loaded. Existing MBID tables remain identity registries for FKs.
CREATE TABLE IF NOT EXISTS aurel_mb_catalog_snapshots (
    snapshot_id TEXT PRIMARY KEY,
    created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    activated_at TIMESTAMPTZ
);
CREATE TABLE IF NOT EXISTS aurel_mb_catalog_state (
    state_key TEXT PRIMARY KEY,
    active_snapshot_id TEXT NOT NULL REFERENCES aurel_mb_catalog_snapshots(snapshot_id),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE IF NOT EXISTS aurel_mb_artist_snapshot_rows (
    snapshot_id TEXT NOT NULL REFERENCES aurel_mb_catalog_snapshots(snapshot_id),
    mbid TEXT NOT NULL REFERENCES aurel_mb_artists(mbid),
    name TEXT NOT NULL,
    sort_name TEXT NOT NULL,
    artist_type TEXT,
    disambiguation TEXT,
    PRIMARY KEY (snapshot_id, mbid)
);
CREATE TABLE IF NOT EXISTS aurel_mb_recording_snapshot_rows (
    snapshot_id TEXT NOT NULL REFERENCES aurel_mb_catalog_snapshots(snapshot_id),
    mbid TEXT NOT NULL REFERENCES aurel_mb_recordings(mbid),
    title TEXT NOT NULL,
    length_ms BIGINT,
    artist_credit TEXT NOT NULL DEFAULT '',
    artist_mbids TEXT[] NOT NULL DEFAULT '{}',
    isrcs TEXT[] NOT NULL DEFAULT '{}',
    first_release_date TEXT,
    disambiguation TEXT,
    source_license TEXT NOT NULL DEFAULT 'CC0-1.0',
    PRIMARY KEY (snapshot_id, mbid)
);
CREATE TABLE IF NOT EXISTS aurel_mb_release_snapshot_rows (
    snapshot_id TEXT NOT NULL REFERENCES aurel_mb_catalog_snapshots(snapshot_id),
    mbid TEXT NOT NULL REFERENCES aurel_mb_releases(mbid),
    title TEXT NOT NULL,
    release_date TEXT,
    country TEXT,
    status TEXT,
    release_group_mbid TEXT,
    artist_credit TEXT NOT NULL DEFAULT '',
    artist_mbids TEXT[] NOT NULL DEFAULT '{}',
    PRIMARY KEY (snapshot_id, mbid)
);
CREATE TABLE IF NOT EXISTS aurel_mb_appearance_snapshot_rows (
    snapshot_id TEXT NOT NULL REFERENCES aurel_mb_catalog_snapshots(snapshot_id),
    release_mbid TEXT NOT NULL,
    medium_position INTEGER NOT NULL,
    track_position INTEGER NOT NULL,
    track_mbid TEXT,
    recording_mbid TEXT NOT NULL,
    title TEXT NOT NULL,
    length_ms BIGINT,
    PRIMARY KEY (snapshot_id, release_mbid, medium_position, track_position),
    FOREIGN KEY (snapshot_id, release_mbid)
        REFERENCES aurel_mb_release_snapshot_rows(snapshot_id, mbid),
    FOREIGN KEY (snapshot_id, recording_mbid)
        REFERENCES aurel_mb_recording_snapshot_rows(snapshot_id, mbid)
);
-- Preserve existing MusicBrainz rows as a one-time legacy baseline.
-- A newly created database with empty identity tables remains without an active
-- snapshot until its first complete Artist/Recording/Release import.
INSERT INTO aurel_mb_catalog_snapshots (snapshot_id)
VALUES ('00000000-000000')
ON CONFLICT (snapshot_id) DO NOTHING;

INSERT INTO aurel_mb_artist_snapshot_rows
    (snapshot_id, mbid, name, sort_name, artist_type, disambiguation)
SELECT '00000000-000000', mbid, name, sort_name, artist_type, disambiguation
FROM aurel_mb_artists
ON CONFLICT (snapshot_id, mbid) DO NOTHING;

INSERT INTO aurel_mb_recording_snapshot_rows
    (snapshot_id, mbid, title, length_ms, artist_credit, artist_mbids,
     isrcs, first_release_date, disambiguation, source_license)
SELECT '00000000-000000', mbid, title, length_ms, artist_credit, artist_mbids,
       isrcs, first_release_date, disambiguation, 'CC0-1.0'
FROM aurel_mb_recordings
ON CONFLICT (snapshot_id, mbid) DO NOTHING;

INSERT INTO aurel_mb_release_snapshot_rows
    (snapshot_id, mbid, title, release_date, country, status,
     release_group_mbid, artist_credit, artist_mbids)
SELECT '00000000-000000', mbid, title, release_date, country, status,
       release_group_mbid, artist_credit, artist_mbids
FROM aurel_mb_releases
ON CONFLICT (snapshot_id, mbid) DO NOTHING;

INSERT INTO aurel_mb_appearance_snapshot_rows
    (snapshot_id, release_mbid, medium_position, track_position,
     track_mbid, recording_mbid, title, length_ms)
SELECT '00000000-000000', release_mbid, medium_position, track_position,
       track_mbid, recording_mbid, title, length_ms
FROM aurel_mb_release_track_appearances
ON CONFLICT
    (snapshot_id, release_mbid, medium_position, track_position) DO NOTHING;

INSERT INTO aurel_mb_catalog_state (state_key, active_snapshot_id)
SELECT 'musicbrainz-core', '00000000-000000'
WHERE
    EXISTS (SELECT 1 FROM aurel_mb_artist_snapshot_rows WHERE snapshot_id = '00000000-000000')
 OR EXISTS (SELECT 1 FROM aurel_mb_recording_snapshot_rows WHERE snapshot_id = '00000000-000000')
 OR EXISTS (SELECT 1 FROM aurel_mb_release_snapshot_rows WHERE snapshot_id = '00000000-000000')
ON CONFLICT (state_key) DO NOTHING;

CREATE OR REPLACE VIEW aurel_mb_artists_current AS
SELECT rows.* FROM aurel_mb_artist_snapshot_rows AS rows
JOIN aurel_mb_catalog_state AS state
  ON state.state_key = 'musicbrainz-core'
 AND state.active_snapshot_id = rows.snapshot_id;
CREATE OR REPLACE VIEW aurel_mb_recordings_current AS
SELECT rows.* FROM aurel_mb_recording_snapshot_rows AS rows
JOIN aurel_mb_catalog_state AS state
  ON state.state_key = 'musicbrainz-core'
 AND state.active_snapshot_id = rows.snapshot_id;
CREATE OR REPLACE VIEW aurel_mb_releases_current AS
SELECT rows.* FROM aurel_mb_release_snapshot_rows AS rows
JOIN aurel_mb_catalog_state AS state
  ON state.state_key = 'musicbrainz-core'
 AND state.active_snapshot_id = rows.snapshot_id;
CREATE OR REPLACE VIEW aurel_mb_release_track_appearances_current AS
SELECT rows.* FROM aurel_mb_appearance_snapshot_rows AS rows
JOIN aurel_mb_catalog_state AS state
  ON state.state_key = 'musicbrainz-core'
 AND state.active_snapshot_id = rows.snapshot_id;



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


-- Playback permission is tracked separately from metadata and popularity.
-- Do not persist a provider's expiring stream URL or an authorization token:
-- store the stable provider track ID and request a fresh URL at playback time.
CREATE TABLE IF NOT EXISTS aurel_catalog_provider_policies (
    provider_id TEXT PRIMARY KEY,
    policy_url TEXT NOT NULL CHECK (policy_url LIKE 'https://%'),
    policy_revision TEXT NOT NULL,
    review_status TEXT NOT NULL DEFAULT 'unreviewed'
        CHECK (review_status IN ('unreviewed', 'approved', 'rejected')),
    public_app_playback_allowed BOOLEAN NOT NULL DEFAULT FALSE,
    public_app_download_allowed BOOLEAN NOT NULL DEFAULT FALSE,
    commercial_use_allowed BOOLEAN NOT NULL DEFAULT FALSE,
    reviewed_at TIMESTAMPTZ,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    CHECK (review_status <> 'approved' OR reviewed_at IS NOT NULL)
);

CREATE TABLE IF NOT EXISTS aurel_catalog_playback_candidates (
    provider_id TEXT NOT NULL
        REFERENCES aurel_catalog_provider_policies(provider_id),
    provider_track_id TEXT NOT NULL,
    recording_mbid TEXT NOT NULL
        REFERENCES aurel_mb_recordings(mbid),
    source_page_url TEXT NOT NULL CHECK (source_page_url LIKE 'https://%'),
    rights_evidence_url TEXT NOT NULL CHECK (rights_evidence_url LIKE 'https://%'),
    license_name TEXT NOT NULL DEFAULT '',
    license_url TEXT
        CHECK (license_url IS NULL OR license_url LIKE 'https://%'),
    attribution_text TEXT NOT NULL DEFAULT '',
    external_isrc TEXT NOT NULL DEFAULT '',
    match_method TEXT NOT NULL
        CHECK (match_method IN (
            'recording_mbid',
            'isrc',
            'exact_title_artist_duration',
            'manual_review'
        )),
    match_confidence NUMERIC(4,3) NOT NULL
        CHECK (match_confidence >= 0 AND match_confidence <= 1),
    media_kind TEXT NOT NULL
        CHECK (media_kind IN ('full_recording', 'preview', 'sample', 'none')),
    playback_rights TEXT NOT NULL DEFAULT 'unknown'
        CHECK (playback_rights IN ('allowed', 'denied', 'unknown', 'review_required')),
    download_rights TEXT NOT NULL DEFAULT 'unknown'
        CHECK (download_rights IN ('allowed', 'denied', 'unknown', 'review_required')),
    availability_status TEXT NOT NULL DEFAULT 'unknown'
        CHECK (availability_status IN ('available', 'unavailable', 'unknown')),
    provider_terms_revision TEXT NOT NULL,
    rights_checked_at TIMESTAMPTZ,
    availability_checked_at TIMESTAMPTZ,
    availability_expires_at TIMESTAMPTZ,
    last_http_status SMALLINT
        CHECK (last_http_status IS NULL OR last_http_status BETWEEN 100 AND 599),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
    PRIMARY KEY (provider_id, provider_track_id),
    CHECK (
        playback_rights <> 'allowed'
        OR (rights_checked_at IS NOT NULL AND rights_evidence_url <> '')
    ),
    CHECK (
        download_rights <> 'allowed'
        OR (rights_checked_at IS NOT NULL AND rights_evidence_url <> '')
    )
);

CREATE INDEX IF NOT EXISTS aurel_catalog_playback_recording_idx
    ON aurel_catalog_playback_candidates (recording_mbid);
CREATE INDEX IF NOT EXISTS aurel_catalog_playback_provider_rights_idx
    ON aurel_catalog_playback_candidates
       (provider_id, playback_rights, availability_status, media_kind);

-- Count a recording as playable only when the provider is approved for the
-- public app, this exact candidate has full-recording rights, and availability
-- has been checked recently. A preview or stale URL is never enough.
CREATE OR REPLACE VIEW aurel_catalog_playable_recordings AS
SELECT DISTINCT candidate.recording_mbid
FROM aurel_catalog_playback_candidates AS candidate
JOIN aurel_catalog_provider_policies AS policy
  ON policy.provider_id = candidate.provider_id
JOIN aurel_mb_recordings_current AS recording
  ON recording.mbid = candidate.recording_mbid
WHERE policy.review_status = 'approved'
  AND policy.reviewed_at >= now() - INTERVAL '90 days'
  AND policy.public_app_playback_allowed
  AND candidate.provider_terms_revision = policy.policy_revision
  AND candidate.playback_rights = 'allowed'
  AND candidate.media_kind = 'full_recording'
  AND candidate.availability_status = 'available'
  AND candidate.rights_checked_at >= now() - INTERVAL '90 days'
  AND candidate.availability_checked_at >= now() - INTERVAL '24 hours'
  AND (
      candidate.availability_expires_at IS NULL
      OR candidate.availability_expires_at > now()
  );

CREATE OR REPLACE VIEW aurel_catalog_downloadable_recordings AS
SELECT DISTINCT candidate.recording_mbid
FROM aurel_catalog_playback_candidates AS candidate
JOIN aurel_catalog_provider_policies AS policy
  ON policy.provider_id = candidate.provider_id
JOIN aurel_mb_recordings_current AS recording
  ON recording.mbid = candidate.recording_mbid
WHERE policy.review_status = 'approved'
  AND policy.reviewed_at >= now() - INTERVAL '90 days'
  AND policy.public_app_playback_allowed
  AND policy.public_app_download_allowed
  AND candidate.provider_terms_revision = policy.policy_revision
  AND candidate.playback_rights = 'allowed'
  AND candidate.download_rights = 'allowed'
  AND candidate.media_kind = 'full_recording'
  AND candidate.availability_status = 'available'
  AND candidate.rights_checked_at >= now() - INTERVAL '90 days'
  AND candidate.availability_checked_at >= now() - INTERVAL '24 hours'
  AND (
      candidate.availability_expires_at IS NULL
      OR candidate.availability_expires_at > now()
  );

-- Rolling ListenBrainz community-popularity windows. These tables contain
-- only daily per-recording aggregates, never user or raw listen payloads.
CREATE TABLE IF NOT EXISTS aurel_listenbrainz_full_daily_popularity (
    snapshot_id TEXT NOT NULL,
    recording_mbid TEXT NOT NULL,
    listen_date DATE NOT NULL,
    listen_count BIGINT NOT NULL CHECK (listen_count >= 0),
    PRIMARY KEY (snapshot_id, recording_mbid, listen_date)
);

CREATE TABLE IF NOT EXISTS aurel_listenbrainz_incremental_daily_popularity (
    incremental_snapshot_id TEXT NOT NULL,
    base_snapshot_id TEXT NOT NULL,
    recording_mbid TEXT NOT NULL,
    listen_date DATE NOT NULL,
    listen_count BIGINT NOT NULL CHECK (listen_count >= 0),
    PRIMARY KEY (incremental_snapshot_id, recording_mbid, listen_date)
);

-- Existing databases created by earlier importer revisions need these
-- additional checkpoint/window columns. Old checkpoints have a NULL anchor
-- and must be re-imported with an explicit window_end_date before incrementals.
ALTER TABLE aurel_listenbrainz_import_checkpoints
    ADD COLUMN IF NOT EXISTS window_end_date DATE;

ALTER TABLE aurel_listenbrainz_catalog_state
    ADD COLUMN IF NOT EXISTS active_full_window_end_date DATE;

ALTER TABLE aurel_listenbrainz_catalog_state
    ADD COLUMN IF NOT EXISTS latest_incremental_window_end_date DATE;

CREATE INDEX IF NOT EXISTS aurel_listenbrainz_full_daily_window_idx
    ON aurel_listenbrainz_full_daily_popularity (snapshot_id, listen_date);
CREATE INDEX IF NOT EXISTS aurel_listenbrainz_incremental_daily_window_idx
    ON aurel_listenbrainz_incremental_daily_popularity
       (base_snapshot_id, listen_date);

CREATE OR REPLACE VIEW aurel_listenbrainz_current_daily_recording_popularity AS
SELECT
    combined.recording_mbid,
    combined.listen_date,
    SUM(combined.listen_count)::BIGINT AS listen_count
FROM (
    SELECT base_counts.recording_mbid, base_counts.listen_date, base_counts.listen_count
    FROM aurel_listenbrainz_full_daily_popularity AS base_counts
    JOIN aurel_listenbrainz_catalog_state AS state
      ON state.state_key = 'public-listens'
     AND state.active_full_snapshot_id = base_counts.snapshot_id
    UNION ALL
    SELECT delta_counts.recording_mbid, delta_counts.listen_date, delta_counts.listen_count
    FROM aurel_listenbrainz_incremental_daily_popularity AS delta_counts
    JOIN aurel_listenbrainz_catalog_state AS state
      ON state.state_key = 'public-listens'
     AND state.active_full_snapshot_id = delta_counts.base_snapshot_id
) AS combined
GROUP BY combined.recording_mbid, combined.listen_date;

CREATE OR REPLACE VIEW aurel_listenbrainz_current_recording_popularity_30d AS
SELECT
    recording_mbid,
    SUM(listen_count)::BIGINT AS listen_events_30d
FROM aurel_listenbrainz_current_daily_recording_popularity
WHERE listen_date >= ((now() AT TIME ZONE 'UTC')::date - 29)
  AND listen_date <= (now() AT TIME ZONE 'UTC')::date
GROUP BY recording_mbid;

CREATE OR REPLACE VIEW aurel_listenbrainz_current_recording_popularity_90d AS
SELECT
    recording_mbid,
    SUM(listen_count)::BIGINT AS listen_events_90d
FROM aurel_listenbrainz_current_daily_recording_popularity
WHERE listen_date >= ((now() AT TIME ZONE 'UTC')::date - 89)
  AND listen_date <= (now() AT TIME ZONE 'UTC')::date
GROUP BY recording_mbid;

-- Roll up rolling ListenBrainz windows to the same canonical representative
-- used for all-time popularity. Source MBIDs and recording identities remain
-- unchanged; only the popularity evidence is combined.
CREATE OR REPLACE VIEW aurel_listenbrainz_canonical_recording_popularity_30d AS
SELECT
    COALESCE(redirect.canonical_recording_mbid, raw.recording_mbid)
        AS canonical_recording_mbid,
    SUM(raw.listen_events_30d)::BIGINT AS community_listen_events_30d,
    COUNT(DISTINCT raw.recording_mbid)::BIGINT AS source_recording_variants
FROM aurel_listenbrainz_current_recording_popularity_30d AS raw
LEFT JOIN aurel_mb_canonical_catalog_state AS state
  ON state.state_key = 'recording-canonical'
LEFT JOIN aurel_mb_canonical_recording_redirects AS redirect
  ON redirect.snapshot_id = state.active_snapshot_id
 AND redirect.recording_mbid = raw.recording_mbid
GROUP BY COALESCE(redirect.canonical_recording_mbid, raw.recording_mbid);

CREATE OR REPLACE VIEW aurel_listenbrainz_canonical_recording_popularity_90d AS
SELECT
    COALESCE(redirect.canonical_recording_mbid, raw.recording_mbid)
        AS canonical_recording_mbid,
    SUM(raw.listen_events_90d)::BIGINT AS community_listen_events_90d,
    COUNT(DISTINCT raw.recording_mbid)::BIGINT AS source_recording_variants
FROM aurel_listenbrainz_current_recording_popularity_90d AS raw
LEFT JOIN aurel_mb_canonical_catalog_state AS state
  ON state.state_key = 'recording-canonical'
LEFT JOIN aurel_mb_canonical_recording_redirects AS redirect
  ON redirect.snapshot_id = state.active_snapshot_id
 AND redirect.recording_mbid = raw.recording_mbid
GROUP BY COALESCE(redirect.canonical_recording_mbid, raw.recording_mbid);




-- Rebuild the three ranked cache views so they always reflect the active
-- canonical redirect snapshot. These are derived caches; their source rows
-- remain provider-record MBIDs and are not rewritten by canonical roll-up.
DROP MATERIALIZED VIEW IF EXISTS aurel_listenbrainz_ranked_recording_popularity_90d;
DROP MATERIALIZED VIEW IF EXISTS aurel_listenbrainz_ranked_recording_popularity_30d;
DROP MATERIALIZED VIEW IF EXISTS aurel_listenbrainz_ranked_recording_popularity;

CREATE MATERIALIZED VIEW aurel_listenbrainz_ranked_recording_popularity AS
SELECT
    canonical_recording_mbid AS recording_mbid,
    community_listen_events AS listen_count,
    source_recording_variants
FROM aurel_listenbrainz_canonical_recording_popularity
ORDER BY listen_count DESC, recording_mbid ASC;

CREATE UNIQUE INDEX IF NOT EXISTS
    aurel_listenbrainz_ranked_recording_popularity_uidx
    ON aurel_listenbrainz_ranked_recording_popularity (recording_mbid);
CREATE INDEX IF NOT EXISTS
    aurel_listenbrainz_ranked_recording_popularity_order_idx
    ON aurel_listenbrainz_ranked_recording_popularity
       (listen_count DESC, recording_mbid ASC);

CREATE MATERIALIZED VIEW aurel_listenbrainz_ranked_recording_popularity_30d AS
SELECT
    canonical_recording_mbid AS recording_mbid,
    community_listen_events_30d AS listen_events_30d,
    source_recording_variants
FROM aurel_listenbrainz_canonical_recording_popularity_30d
ORDER BY listen_events_30d DESC, recording_mbid ASC;

CREATE UNIQUE INDEX IF NOT EXISTS
    aurel_listenbrainz_ranked_recording_popularity_30d_uidx
    ON aurel_listenbrainz_ranked_recording_popularity_30d (recording_mbid);
CREATE INDEX IF NOT EXISTS
    aurel_listenbrainz_ranked_recording_popularity_30d_order_idx
    ON aurel_listenbrainz_ranked_recording_popularity_30d
       (listen_events_30d DESC, recording_mbid ASC);

CREATE MATERIALIZED VIEW aurel_listenbrainz_ranked_recording_popularity_90d AS
SELECT
    canonical_recording_mbid AS recording_mbid,
    community_listen_events_90d AS listen_events_90d,
    source_recording_variants
FROM aurel_listenbrainz_canonical_recording_popularity_90d
ORDER BY listen_events_90d DESC, recording_mbid ASC;

CREATE UNIQUE INDEX IF NOT EXISTS
    aurel_listenbrainz_ranked_recording_popularity_90d_uidx
    ON aurel_listenbrainz_ranked_recording_popularity_90d (recording_mbid);
CREATE INDEX IF NOT EXISTS
    aurel_listenbrainz_ranked_recording_popularity_90d_order_idx
    ON aurel_listenbrainz_ranked_recording_popularity_90d
       (listen_events_90d DESC, recording_mbid ASC);


-- Re-create the progress view only after the 30-day and 90-day views exist.
CREATE OR REPLACE VIEW aurel_catalog_target_progress AS
SELECT
    (SELECT COUNT(*) FROM aurel_mb_recordings_current)::BIGINT
        AS unique_metadata_recordings,
    (SELECT COUNT(*) FROM aurel_mb_release_track_appearances_current)::BIGINT
        AS release_track_appearances,
    (SELECT COUNT(*) FROM aurel_mb_artists_current)::BIGINT
        AS indexed_artists,
    (SELECT COUNT(*) FROM aurel_listenbrainz_canonical_recording_popularity)::BIGINT
        AS listenbrainz_popularity_backed_recordings,
    (SELECT COUNT(DISTINCT canonical_recording_mbid)
       FROM aurel_mb_canonical_recording_redirects AS redirect
       JOIN aurel_mb_canonical_catalog_state AS state
         ON state.state_key = 'recording-canonical'
        AND state.active_snapshot_id = redirect.snapshot_id)::BIGINT
        AS canonical_popularity_groups,
    (SELECT COUNT(*) FROM aurel_catalog_playback_candidates)::BIGINT
        AS provider_track_copies,
    (SELECT COUNT(*) FROM aurel_catalog_playable_recordings)::BIGINT
        AS unique_currently_playable_recordings,
    (SELECT COUNT(*) FROM aurel_catalog_downloadable_recordings)::BIGINT
        AS unique_currently_downloadable_recordings,
    (SELECT COUNT(*) FROM aurel_listenbrainz_canonical_recording_popularity_30d)::BIGINT
        AS listenbrainz_recent_30d_recordings,
    (SELECT COUNT(*) FROM aurel_listenbrainz_canonical_recording_popularity_90d)::BIGINT
        AS listenbrainz_recent_90d_recordings;


-- The mobile app searches the active remote snapshot page by page. Keep the
-- full-text expression identical to the API query so PostgreSQL can use GIN.
CREATE INDEX IF NOT EXISTS aurel_mb_recording_snapshot_search_gin_idx
    ON aurel_mb_recording_snapshot_rows
    USING GIN (
      to_tsvector(
        'simple',
        coalesce(title, '') || ' ' || coalesce(artist_credit, '')
      )
    );
CREATE INDEX IF NOT EXISTS aurel_mb_recording_snapshot_isrcs_gin_idx
    ON aurel_mb_recording_snapshot_rows USING GIN (isrcs);

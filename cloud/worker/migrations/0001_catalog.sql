-- AUREL bounded metadata index.
-- Only CC0 MusicBrainz core recording metadata belongs in this optional D1
-- database. It is not sized or intended for a complete 100-million index.

PRAGMA foreign_keys = ON;

CREATE TABLE IF NOT EXISTS recordings (
    mbid TEXT PRIMARY KEY NOT NULL CHECK (length(mbid) = 36),
    title TEXT NOT NULL CHECK (length(trim(title)) > 0),
    title_key TEXT NOT NULL CHECK (length(title_key) <= 512),
    artist_credit TEXT NOT NULL DEFAULT '',
    length_ms INTEGER CHECK (length_ms IS NULL OR length_ms >= 0),
    isrcs_json TEXT NOT NULL DEFAULT '[]' CHECK (json_valid(isrcs_json)),
    first_release_date TEXT NOT NULL DEFAULT '',
    source_snapshot TEXT NOT NULL,
    source_license TEXT NOT NULL DEFAULT 'CC0-1.0'
        CHECK (source_license = 'CC0-1.0')
);

CREATE INDEX IF NOT EXISTS recordings_title_key_mbid_idx
    ON recordings(title_key, mbid);

CREATE VIRTUAL TABLE IF NOT EXISTS recording_fts USING fts5(
    mbid UNINDEXED, title, artist_credit,
    tokenize = 'unicode61 remove_diacritics 2'
);

CREATE TRIGGER IF NOT EXISTS recordings_fts_insert
AFTER INSERT ON recordings BEGIN
    INSERT INTO recording_fts(mbid, title, artist_credit)
    VALUES (new.mbid, new.title, new.artist_credit);
END;

CREATE TRIGGER IF NOT EXISTS recordings_fts_delete
AFTER DELETE ON recordings BEGIN
    DELETE FROM recording_fts WHERE mbid = old.mbid;
END;

CREATE TRIGGER IF NOT EXISTS recordings_fts_update
AFTER UPDATE ON recordings BEGIN
    DELETE FROM recording_fts WHERE mbid = old.mbid;
    INSERT INTO recording_fts(mbid, title, artist_credit)
    VALUES (new.mbid, new.title, new.artist_credit);
END;

CREATE TABLE IF NOT EXISTS recording_popularity (
    recording_mbid TEXT PRIMARY KEY NOT NULL
        REFERENCES recordings(mbid) ON DELETE CASCADE,
    all_time_count INTEGER NOT NULL DEFAULT 0 CHECK (all_time_count >= 0),
    days_30_count INTEGER NOT NULL DEFAULT 0 CHECK (days_30_count >= 0),
    days_90_count INTEGER NOT NULL DEFAULT 0 CHECK (days_90_count >= 0),
    source_variant_count INTEGER NOT NULL DEFAULT 1
        CHECK (source_variant_count >= 1),
    updated_at TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS recording_popularity_all_time_idx
    ON recording_popularity(all_time_count DESC, recording_mbid);
CREATE INDEX IF NOT EXISTS recording_popularity_30d_idx
    ON recording_popularity(days_30_count DESC, recording_mbid);
CREATE INDEX IF NOT EXISTS recording_popularity_90d_idx
    ON recording_popularity(days_90_count DESC, recording_mbid);

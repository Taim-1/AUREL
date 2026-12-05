package com.aurel.aurel.data;

import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteOpenHelper;
import android.database.sqlite.SQLiteConstraintException;

import java.util.ArrayList;
import java.util.List;

/** Durable local playlists and the active playback queue. Audio files stay in place. */
public final class PlaylistStore extends SQLiteOpenHelper {
    private static final String DB_NAME = "aurel_library.db";
    private static final int DB_VERSION = 2;

    public PlaylistStore(Context context) {
        super(context.getApplicationContext(), DB_NAME, null, DB_VERSION);
    }

    @Override public void onCreate(SQLiteDatabase db) {
        db.execSQL("CREATE TABLE playlists (_id INTEGER PRIMARY KEY AUTOINCREMENT, "
                + "name TEXT NOT NULL COLLATE NOCASE UNIQUE, created_at INTEGER NOT NULL)");
        db.execSQL("CREATE TABLE playlist_tracks (playlist_id INTEGER NOT NULL, "
                + "media_uri TEXT NOT NULL, position INTEGER NOT NULL, added_at INTEGER NOT NULL, "
                + "PRIMARY KEY (playlist_id, media_uri), "
                + "FOREIGN KEY (playlist_id) REFERENCES playlists(_id) ON DELETE CASCADE)");
        db.execSQL("CREATE INDEX idx_playlist_tracks_order "
                + "ON playlist_tracks(playlist_id, position)");
        createQueueTable(db);
    }

    @Override public void onUpgrade(SQLiteDatabase db, int oldVersion, int newVersion) {
        if (oldVersion < 2) createQueueTable(db);
    }

    private void createQueueTable(SQLiteDatabase db) {
        db.execSQL("CREATE TABLE IF NOT EXISTS playback_queue ("
                + "position INTEGER PRIMARY KEY, media_uri TEXT NOT NULL UNIQUE, "
                + "title TEXT NOT NULL, artist TEXT NOT NULL, album TEXT NOT NULL, artwork_uri TEXT)");
    }

    @Override public void onConfigure(SQLiteDatabase db) {
        super.onConfigure(db);
        db.setForeignKeyConstraintsEnabled(true);
    }

    public long create(String rawName) {
        String name = rawName == null ? "" : rawName.trim();
        if (name.isEmpty()) throw new IllegalArgumentException("Playlist name cannot be empty");
        ContentValues values = new ContentValues();
        values.put("name", name);
        values.put("created_at", System.currentTimeMillis());
        return getWritableDatabase().insertOrThrow("playlists", null, values);
    }

    public boolean rename(long playlistId, String rawName) {
        String name = rawName == null ? "" : rawName.trim();
        if (playlistId <= 0L || name.isEmpty()) return false;
        ContentValues values = new ContentValues();
        values.put("name", name);
        try {
            return getWritableDatabase().update("playlists", values, "_id=?",
                    new String[]{Long.toString(playlistId)}) > 0;
        } catch (SQLiteConstraintException ignored) {
            return false;
        }
    }

    public boolean addTrack(long playlistId, String mediaUri) {
        if (mediaUri == null || mediaUri.trim().isEmpty()) return false;
        SQLiteDatabase db = getWritableDatabase();
        db.beginTransaction();
        try {
            int next = 0;
            try (Cursor cursor = db.rawQuery(
                    "SELECT COALESCE(MAX(position), -1) + 1 FROM playlist_tracks WHERE playlist_id=?",
                    new String[]{Long.toString(playlistId)})) {
                if (cursor.moveToFirst()) next = cursor.getInt(0);
            }
            ContentValues values = new ContentValues();
            values.put("playlist_id", playlistId);
            values.put("media_uri", mediaUri);
            values.put("position", next);
            values.put("added_at", System.currentTimeMillis());
            long result = db.insertWithOnConflict("playlist_tracks", null, values,
                    SQLiteDatabase.CONFLICT_IGNORE);
            db.setTransactionSuccessful();
            return result != -1L;
        } finally {
            db.endTransaction();
        }
    }

    public boolean containsTrack(long playlistId, String mediaUri) {
        if (playlistId <= 0L || mediaUri == null || mediaUri.trim().isEmpty()) return false;
        try (Cursor cursor = getReadableDatabase().rawQuery(
                "SELECT 1 FROM playlist_tracks WHERE playlist_id=? AND media_uri=? LIMIT 1",
                new String[]{Long.toString(playlistId), mediaUri})) {
            return cursor.moveToFirst();
        }
    }

    public void removeTrack(long playlistId, String mediaUri) {
        getWritableDatabase().delete("playlist_tracks", "playlist_id=? AND media_uri=?",
                new String[]{Long.toString(playlistId), mediaUri});
    }

    public void delete(long playlistId) {
        SQLiteDatabase db = getWritableDatabase();
        db.beginTransaction();
        try {
            db.delete("playlist_tracks", "playlist_id=?",
                    new String[]{Long.toString(playlistId)});
            db.delete("playlists", "_id=?", new String[]{Long.toString(playlistId)});
            db.setTransactionSuccessful();
        } finally {
            db.endTransaction();
        }
    }

    public List<Playlist> getAll() {
        List<Playlist> result = new ArrayList<>();
        try (Cursor cursor = getReadableDatabase().query("playlists",
                new String[]{"_id", "name", "created_at"},
                null, null, null, null, "name COLLATE NOCASE ASC")) {
            while (cursor.moveToNext()) {
                result.add(new Playlist(cursor.getLong(0), cursor.getString(1),
                        cursor.getLong(2)));
            }
        }
        return result;
    }

    public List<String> getTrackUris(long playlistId) {
        List<String> result = new ArrayList<>();
        try (Cursor cursor = getReadableDatabase().query("playlist_tracks",
                new String[]{"media_uri"}, "playlist_id=?",
                new String[]{Long.toString(playlistId)}, null, null, "position ASC")) {
            while (cursor.moveToNext()) result.add(cursor.getString(0));
        }
        return result;
    }

    /** Replaces the persisted playback queue atomically. Call off the main thread. */
    public void replacePlaybackQueue(List<QueueItem> items) {
        SQLiteDatabase db = getWritableDatabase();
        db.beginTransaction();
        try {
            db.delete("playback_queue", null, null);
            if (items != null) {
                int position = 0;
                for (QueueItem item : items) {
                    if (item == null || item.uri == null || item.uri.trim().isEmpty()) continue;
                    ContentValues values = new ContentValues();
                    values.put("position", position++);
                    values.put("media_uri", item.uri);
                    values.put("title", safe(item.title, "Unknown track"));
                    values.put("artist", safe(item.artist, "Unknown artist"));
                    values.put("album", safe(item.album, "Unknown album"));
                    if (item.artworkUri != null && !item.artworkUri.isEmpty()) {
                        values.put("artwork_uri", item.artworkUri);
                    }
                    db.insertWithOnConflict("playback_queue", null, values,
                            SQLiteDatabase.CONFLICT_REPLACE);
                }
            }
            db.setTransactionSuccessful();
        } finally {
            db.endTransaction();
        }
    }

    public List<QueueItem> getPlaybackQueue() {
        List<QueueItem> result = new ArrayList<>();
        try (Cursor cursor = getReadableDatabase().query("playback_queue",
                new String[]{"media_uri", "title", "artist", "album", "artwork_uri"},
                null, null, null, null, "position ASC")) {
            while (cursor.moveToNext()) {
                result.add(new QueueItem(cursor.getString(0), cursor.getString(1),
                        cursor.getString(2), cursor.getString(3), cursor.getString(4)));
            }
        }
        return result;
    }

    private static String safe(String value, String fallback) {
        return value == null || value.trim().isEmpty() ? fallback : value.trim();
    }

    public static final class Playlist {
        public final long id;
        public final String name;
        public final long createdAt;

        Playlist(long id, String name, long createdAt) {
            this.id = id;
            this.name = name;
            this.createdAt = createdAt;
        }
    }

    public static final class QueueItem {
        public final String uri;
        public final String title;
        public final String artist;
        public final String album;
        public final String artworkUri;

        public QueueItem(String uri, String title, String artist,
                         String album, String artworkUri) {
            this.uri = uri;
            this.title = title;
            this.artist = artist;
            this.album = album;
            this.artworkUri = artworkUri;
        }
    }
}

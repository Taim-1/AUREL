package com.aurel.aurel.data;

import android.content.ContentValues;
import android.content.Context;
import android.database.Cursor;
import android.database.sqlite.SQLiteDatabase;
import android.database.sqlite.SQLiteOpenHelper;
import java.util.ArrayList;
import java.util.List;

/** Durable, offline playlist storage. Track URIs are stored as strings, never copied media files. */
public final class PlaylistStore extends SQLiteOpenHelper {
    private static final String DB_NAME = "aurel_library.db";
    private static final int DB_VERSION = 1;
    public PlaylistStore(Context context) { super(context, DB_NAME, null, DB_VERSION); }

    @Override public void onCreate(SQLiteDatabase db) {
        db.execSQL("CREATE TABLE playlists (_id INTEGER PRIMARY KEY AUTOINCREMENT, name TEXT NOT NULL COLLATE NOCASE UNIQUE, created_at INTEGER NOT NULL)");
        db.execSQL("CREATE TABLE playlist_tracks (playlist_id INTEGER NOT NULL, media_uri TEXT NOT NULL, position INTEGER NOT NULL, added_at INTEGER NOT NULL, PRIMARY KEY (playlist_id, media_uri), FOREIGN KEY (playlist_id) REFERENCES playlists(_id) ON DELETE CASCADE)");
        db.execSQL("CREATE INDEX idx_playlist_tracks_order ON playlist_tracks(playlist_id, position)");
    }

    @Override public void onUpgrade(SQLiteDatabase db, int oldVersion, int newVersion) {
        // Use explicit, versioned migrations here before shipping schema changes.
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

    public boolean addTrack(long playlistId, String mediaUri) {
        if (mediaUri == null || mediaUri.trim().isEmpty()) return false;
        SQLiteDatabase db = getWritableDatabase();
        db.beginTransaction();
        try {
            Cursor c = db.rawQuery("SELECT COALESCE(MAX(position), -1) + 1 FROM playlist_tracks WHERE playlist_id=?",
                    new String[]{Long.toString(playlistId)});
            int next = 0;
            try { if (c.moveToFirst()) next = c.getInt(0); } finally { c.close(); }
            ContentValues values = new ContentValues();
            values.put("playlist_id", playlistId);
            values.put("media_uri", mediaUri);
            values.put("position", next);
            values.put("added_at", System.currentTimeMillis());
            long result = db.insertWithOnConflict("playlist_tracks", null, values, SQLiteDatabase.CONFLICT_IGNORE);
            db.setTransactionSuccessful();
            return result != -1;
        } finally { db.endTransaction(); }
    }

    public void removeTrack(long playlistId, String mediaUri) {
        getWritableDatabase().delete("playlist_tracks", "playlist_id=? AND media_uri=?",
                new String[]{Long.toString(playlistId), mediaUri});
    }

    public void delete(long playlistId) {
        SQLiteDatabase db = getWritableDatabase();
        db.beginTransaction();
        try {
            db.delete("playlist_tracks", "playlist_id=?", new String[]{Long.toString(playlistId)});
            db.delete("playlists", "_id=?", new String[]{Long.toString(playlistId)});
            db.setTransactionSuccessful();
        } finally { db.endTransaction(); }
    }

    public boolean rename(long playlistId, String rawName) {
        String name = rawName == null ? "" : rawName.trim();
        if (playlistId <= 0L || name.isEmpty()) return false;
        ContentValues values = new ContentValues();
        values.put("name", name);
        try {
            return getWritableDatabase().update("playlists", values, "_id=?",
                    new String[]{Long.toString(playlistId)}) > 0;
        } catch (android.database.sqlite.SQLiteConstraintException ignored) {
            return false;
        }
    }

    public List<Playlist> getAll() {
        List<Playlist> result = new ArrayList<>();
        try (Cursor c = getReadableDatabase().query("playlists",
                new String[]{"_id", "name", "created_at"}, null, null, null, null, "name COLLATE NOCASE ASC")) {
            while (c.moveToNext()) result.add(new Playlist(c.getLong(0), c.getString(1), c.getLong(2)));
        }
        return result;
    }

    public List<String> getTrackUris(long playlistId) {
        List<String> result = new ArrayList<>();
        try (Cursor c = getReadableDatabase().query("playlist_tracks", new String[]{"media_uri"},
                "playlist_id=?", new String[]{Long.toString(playlistId)}, null, null, "position ASC")) {
            while (c.moveToNext()) result.add(c.getString(0));
        }
        return result;
    }

    public static final class Playlist {
        public final long id;
        public final String name;
        public final long createdAt;
        Playlist(long id, String name, long createdAt) {
            this.id = id; this.name = name; this.createdAt = createdAt;
        }
    }
}
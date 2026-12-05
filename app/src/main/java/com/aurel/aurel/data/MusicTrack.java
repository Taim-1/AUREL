package com.aurel.aurel.data;

import android.net.Uri;

/** Immutable description of one indexed audio item on the device. */
public final class MusicTrack {
    public final long id;
    public final long albumId;
    public final Uri uri;
    public final String title;
    public final String artist;
    public final String album;
    public final long durationMs;

    public MusicTrack(long id, long albumId, Uri uri, String title,
                      String artist, String album, long durationMs) {
        this.id = id;
        this.albumId = albumId;
        this.uri = uri;
        this.title = clean(title, "Unknown track");
        this.artist = clean(artist, "Unknown artist");
        this.album = clean(album, "Unknown album");
        this.durationMs = Math.max(0L, durationMs);
    }

    /** Compatibility constructor for items without album metadata. */
    public MusicTrack(long id, Uri uri, String title, String artist,
                      String album, long durationMs) {
        this(id, -1L, uri, title, artist, album, durationMs);
    }

    public Uri getArtworkUri() {
        if (albumId <= 0L) return null;
        return Uri.parse("content://media/external/audio/albumart/" + albumId);
    }

    private static String clean(String value, String fallback) {
        if (value == null || value.trim().isEmpty()
                || "<unknown>".equalsIgnoreCase(value.trim())) {
            return fallback;
        }
        return value.trim();
    }
}

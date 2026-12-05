package com.aurel.aurel.data;

import android.content.Context;
import android.content.SharedPreferences;
import android.net.Uri;

import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;

/** Remembers a user-selected local LRC document for each device media item. */
public final class LyricsStore {
    private static final String PREFS = "aurel_lyrics_v1";
    private final SharedPreferences preferences;

    public LyricsStore(Context context) {
        preferences = context.getApplicationContext()
                .getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    public void remember(String mediaUri, Uri lyricsUri) {
        if (mediaUri == null || mediaUri.isEmpty() || lyricsUri == null) return;
        preferences.edit().putString(key(mediaUri), lyricsUri.toString()).apply();
    }

    public Uri find(String mediaUri) {
        if (mediaUri == null || mediaUri.isEmpty()) return null;
        String raw = preferences.getString(key(mediaUri), null);
        if (raw == null || raw.trim().isEmpty()) return null;
        try {
            return Uri.parse(raw);
        } catch (RuntimeException ignored) {
            return null;
        }
    }

    private String key(String mediaUri) {
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256")
                    .digest(mediaUri.getBytes(StandardCharsets.UTF_8));
            StringBuilder result = new StringBuilder("track_");
            for (byte value : digest) {
                result.append(String.format(java.util.Locale.ROOT, "%02x", value & 0xff));
            }
            return result.toString();
        } catch (NoSuchAlgorithmException impossible) {
            return "track_" + Integer.toHexString(mediaUri.hashCode());
        }
    }
}

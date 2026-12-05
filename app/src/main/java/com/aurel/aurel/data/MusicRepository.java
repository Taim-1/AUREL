package com.aurel.aurel.data;

import android.content.ContentResolver;
import android.content.Context;
import android.database.Cursor;
import android.net.Uri;
import android.provider.MediaStore;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;

/** Reads the device's indexed music library without copying or modifying media files. */
public final class MusicRepository {
    private final ContentResolver resolver;

    public MusicRepository(Context context) {
        resolver = context.getApplicationContext().getContentResolver();
    }

    public List<MusicTrack> loadMusic() {
        List<MusicTrack> tracks = new ArrayList<>();
        Set<Long> seenIds = new HashSet<>();
        Uri collection = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI;

        String[] columns = {
                MediaStore.Audio.Media._ID,
                MediaStore.Audio.Media.TITLE,
                MediaStore.Audio.Media.ARTIST,
                MediaStore.Audio.Media.ALBUM,
                MediaStore.Audio.Media.DURATION
        };
        String selection = MediaStore.Audio.Media.IS_MUSIC + " != 0 AND "
                + MediaStore.Audio.Media.DURATION + " > 0";
        String order = MediaStore.Audio.Media.TITLE + " COLLATE NOCASE ASC";

        try (Cursor cursor = resolver.query(
                collection, columns, selection, null, order)) {
            if (cursor == null) return tracks;

            int idColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media._ID);
            int titleColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.TITLE);
            int artistColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ARTIST);
            int albumColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.ALBUM);
            int durationColumn = cursor.getColumnIndexOrThrow(MediaStore.Audio.Media.DURATION);

            while (cursor.moveToNext()) {
                long id = cursor.getLong(idColumn);
                if (id <= 0 || !seenIds.add(id)) continue;

                long duration = cursor.getLong(durationColumn);
                if (duration <= 0) continue;

                Uri trackUri = Uri.withAppendedPath(collection, Long.toString(id));
                tracks.add(new MusicTrack(
                        id,
                        trackUri,
                        cursor.getString(titleColumn),
                        cursor.getString(artistColumn),
                        cursor.getString(albumColumn),
                        duration
                ));
            }
        } catch (SecurityException ignored) {
            // Access may be revoked while the library is being scanned.
        } catch (IllegalArgumentException ignored) {
            // Some third-party media providers expose incomplete column sets.
        } catch (RuntimeException ignored) {
            // A faulty provider must not crash the application.
        }

        return tracks;
    }
}

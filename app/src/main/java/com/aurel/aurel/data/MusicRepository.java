package com.aurel.aurel.data;

import android.content.ContentResolver;
import android.content.Context;
import android.database.Cursor;
import android.net.Uri;
import android.os.Build;
import android.provider.MediaStore;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Locale;
import java.util.Set;

/** Reads indexed music. It never imports, moves, or copies files. */
public final class MusicRepository {
    private final ContentResolver resolver;

    public MusicRepository(Context context) {
        resolver = context.getApplicationContext().getContentResolver();
    }

    public List<MusicTrack> loadMusic() {
        List<MusicTrack> tracks = new ArrayList<>();
        Set<Long> seenIds = new HashSet<>();
        Uri collection = MediaStore.Audio.Media.EXTERNAL_CONTENT_URI;

        List<String> projection = new ArrayList<>();
        projection.add(MediaStore.Audio.Media._ID);
        projection.add(MediaStore.Audio.Media.TITLE);
        projection.add(MediaStore.Audio.Media.ARTIST);
        projection.add(MediaStore.Audio.Media.ALBUM);
        projection.add(MediaStore.Audio.Media.ALBUM_ID);
        projection.add(MediaStore.Audio.Media.DURATION);
        projection.add(MediaStore.Audio.Media.DISPLAY_NAME);
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            projection.add(MediaStore.MediaColumns.RELATIVE_PATH);
        } else {
            projection.add(MediaStore.Audio.Media.DATA);
        }

        String selection = MediaStore.Audio.Media.IS_MUSIC + " != 0 AND "
                + MediaStore.Audio.Media.DURATION + " >= 15000";
        String order = MediaStore.Audio.Media.TITLE + " COLLATE NOCASE ASC";

        try (Cursor cursor = resolver.query(
                collection, projection.toArray(new String[0]), selection, null, order)) {
            if (cursor == null) return tracks;

            int idColumn = cursor.getColumnIndex(MediaStore.Audio.Media._ID);
            int titleColumn = cursor.getColumnIndex(MediaStore.Audio.Media.TITLE);
            int artistColumn = cursor.getColumnIndex(MediaStore.Audio.Media.ARTIST);
            int albumColumn = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM);
            int albumIdColumn = cursor.getColumnIndex(MediaStore.Audio.Media.ALBUM_ID);
            int durationColumn = cursor.getColumnIndex(MediaStore.Audio.Media.DURATION);
            int nameColumn = cursor.getColumnIndex(MediaStore.Audio.Media.DISPLAY_NAME);
            String locationColumnName = Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q
                    ? MediaStore.MediaColumns.RELATIVE_PATH : MediaStore.Audio.Media.DATA;
            int pathColumn = cursor.getColumnIndex(locationColumnName);

            if (idColumn < 0 || titleColumn < 0 || durationColumn < 0) return tracks;

            while (cursor.moveToNext()) {
                long id = cursor.getLong(idColumn);
                if (id <= 0L || !seenIds.add(id)) continue;

                long duration = cursor.getLong(durationColumn);
                if (duration < 15000L) continue;

                String title = value(cursor, titleColumn);
                String fileName = value(cursor, nameColumn);
                String path = value(cursor, pathColumn);
                if (isLikelyRecording(title, fileName, path)) continue;

                long albumId = albumIdColumn >= 0 && !cursor.isNull(albumIdColumn)
                        ? cursor.getLong(albumIdColumn) : -1L;
                Uri trackUri = Uri.withAppendedPath(collection, Long.toString(id));
                tracks.add(new MusicTrack(
                        id, albumId, trackUri, title,
                        value(cursor, artistColumn),
                        value(cursor, albumColumn), duration));
            }
        } catch (SecurityException ignored) {
            // Access might be revoked while the device library is being scanned.
        } catch (IllegalArgumentException ignored) {
            // Some OEM media providers do not implement every optional field.
        } catch (RuntimeException ignored) {
            // Media provider faults must never crash the main screen.
        }
        return tracks;
    }

    private static String value(Cursor cursor, int index) {
        return index >= 0 && !cursor.isNull(index) ? cursor.getString(index) : "";
    }

    private static boolean isLikelyRecording(String title, String fileName, String path) {
        String text = (title + " " + fileName + " " + path)
                .toLowerCase(Locale.ROOT)
                .replace('_', ' ')
                .replace('-', ' ');

        String[] blocked = {
                "voice recorder", "voice recording", "voice note", "voice message",
                "audio recording", "call recording", "call recorder", "screen recording",
                "screen recorder", "sound recorder", "recordings/", "/recordings",
                "voice notes", "whatsapp voice", "telegram voice", "alarms/",
                "notifications/", "ringtones/"
        };
        for (String token : blocked) {
            if (text.contains(token)) return true;
        }
        return false;
    }
}

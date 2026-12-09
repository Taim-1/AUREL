package com.aurel.aurel.data;

import java.util.Locale;

/**
 * Conservative filename and folder heuristics for excluding likely spoken
 * recordings from the music library. This never deletes or modifies files.
 */
public final class AudioFileClassifier {
    private static final String[] RECORDING_MARKERS = {
            "voice recorder", "voice recording", "voice note", "voice message",
            "audio recording", "call recording", "call recorder", "screen recording",
            "screen recorder", "sound recorder", "recordings/", "/recordings",
            "voice notes", "whatsapp voice", "telegram voice", "alarms/",
            "notifications/", "ringtones/"
    };

    private AudioFileClassifier() {
        // Utility class.
    }

    public static boolean isLikelyRecording(String title, String fileName, String path) {
        String text = normalize(title) + " " + normalize(fileName) + " " + normalize(path);
        text = text.toLowerCase(Locale.ROOT).replace('_', ' ').replace('-', ' ');

        for (String marker : RECORDING_MARKERS) {
            if (text.contains(marker)) return true;
        }
        return false;
    }

    private static String normalize(String value) {
        return value == null ? "" : value.trim();
    }
}

package com.aurel.aurel.services;

import java.io.UnsupportedEncodingException;
import java.net.URLEncoder;

/**
 * Builds official web entry points for optional streaming-service handoff.
 *
 * AUREL never resolves, downloads, caches, or proxies audio from these services.
 */
public final class StreamingLinks {
    private StreamingLinks() {
        // Utility class.
    }

    public static String spotifySearchUrl(String query) {
        String normalized = normalize(query);
        if (normalized.isEmpty()) {
            return "https://open.spotify.com/";
        }
        return "https://open.spotify.com/search/" + encodePathSegment(normalized);
    }

    public static String trackSearchQuery(String title, String artist) {
        String normalizedTitle = normalize(title);
        String normalizedArtist = normalize(artist);
        if (normalizedTitle.isEmpty()) return normalizedArtist;
        if (normalizedArtist.isEmpty()
                || normalizedArtist.equalsIgnoreCase(normalizedTitle)) {
            return normalizedTitle;
        }
        return normalizedTitle + " " + normalizedArtist;
    }

    public static String soundCloudSearchUrl(String query) {
        String normalized = normalize(query);
        if (normalized.isEmpty()) {
            return "https://soundcloud.com/";
        }
        return "https://soundcloud.com/search?q=" + encodeUtf8(normalized);
    }

    private static String normalize(String query) {
        return query == null ? "" : query.trim();
    }

    private static String encodePathSegment(String value) {
        // URLEncoder is form-oriented; spaces in a URL path are represented as %20.
        return encodeUtf8(value).replace("+", "%20");
    }

    private static String encodeUtf8(String value) {
        try {
            // UTF-8 is guaranteed on Android and on every Java runtime.
            return URLEncoder.encode(value, "UTF-8");
        } catch (UnsupportedEncodingException impossible) {
            throw new AssertionError("UTF-8 is unavailable", impossible);
        }
    }
}

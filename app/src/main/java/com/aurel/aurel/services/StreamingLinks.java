package com.aurel.aurel.services;

import java.net.URLEncoder;
import java.nio.charset.StandardCharsets;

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

    public static String soundCloudSearchUrl(String query) {
        String normalized = normalize(query);
        if (normalized.isEmpty()) {
            return "https://soundcloud.com/";
        }
        return "https://soundcloud.com/search?q=" + URLEncoder.encode(
                normalized, StandardCharsets.UTF_8);
    }

    private static String normalize(String query) {
        return query == null ? "" : query.trim();
    }

    private static String encodePathSegment(String value) {
        // URLEncoder is form-oriented; spaces in a URL path are represented as %20.
        return URLEncoder.encode(value, StandardCharsets.UTF_8).replace("+", "%20");
    }
}

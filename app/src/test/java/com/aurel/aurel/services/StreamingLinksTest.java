package com.aurel.aurel.services;

import org.junit.Test;

import static org.junit.Assert.assertEquals;

public final class StreamingLinksTest {
    @Test
    public void blankQueriesOpenOfficialHomePages() {
        assertEquals("https://open.spotify.com/", StreamingLinks.spotifySearchUrl("  "));
        assertEquals("https://soundcloud.com/", StreamingLinks.soundCloudSearchUrl(null));
    }

    @Test
    public void trackSearchCombinesTitleAndArtistWithoutEmptyParts() {
        assertEquals("Song Artist", StreamingLinks.trackSearchQuery(" Song ", " Artist "));
        assertEquals("Song", StreamingLinks.trackSearchQuery("Song", ""));
        assertEquals("Artist", StreamingLinks.trackSearchQuery("", "Artist"));
        assertEquals("Song", StreamingLinks.trackSearchQuery("Song", "song"));
    }

    @Test
    public void spotifySearchEncodesTheQueryAsOnePathSegment() {
        assertEquals(
                "https://open.spotify.com/search/Lana%20Del%20Rey",
                StreamingLinks.spotifySearchUrl(" Lana Del Rey "));
        assertEquals(
                "https://open.spotify.com/search/A%2FB",
                StreamingLinks.spotifySearchUrl("A/B"));
    }

    @Test
    public void soundCloudSearchEncodesQueryParameters() {
        assertEquals(
                "https://soundcloud.com/search?q=ambient+mix",
                StreamingLinks.soundCloudSearchUrl("ambient mix"));
        assertEquals(
                "https://soundcloud.com/search?q=rock%26roll",
                StreamingLinks.soundCloudSearchUrl("rock&roll"));
    }
}

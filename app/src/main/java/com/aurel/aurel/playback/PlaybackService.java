package com.aurel.aurel.playback;

import android.content.Intent;
import android.net.Uri;

import androidx.annotation.Nullable;
import androidx.media3.common.C;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MediaMetadata;
import androidx.media3.common.Player;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.session.MediaSession;
import androidx.media3.session.MediaSessionService;

import com.aurel.aurel.data.RecentStore;

import java.util.ArrayList;
import java.util.List;

/** Owns the player for background playback and Android media controls. */
public final class PlaybackService extends MediaSessionService {
    public static final String ACTION_PLAY = "com.aurel.aurel.action.PLAY";
    public static final String ACTION_PLAY_QUEUE = "com.aurel.aurel.action.PLAY_QUEUE";
    public static final String EXTRA_TITLE = "com.aurel.aurel.extra.TITLE";
    public static final String EXTRA_ARTIST = "com.aurel.aurel.extra.ARTIST";
    public static final String EXTRA_ALBUM = "com.aurel.aurel.extra.ALBUM";
    public static final String EXTRA_ARTWORK = "com.aurel.aurel.extra.ARTWORK";
    public static final String EXTRA_URIS = "com.aurel.aurel.extra.URIS";
    public static final String EXTRA_TITLES = "com.aurel.aurel.extra.TITLES";
    public static final String EXTRA_ARTISTS = "com.aurel.aurel.extra.ARTISTS";
    public static final String EXTRA_ALBUMS = "com.aurel.aurel.extra.ALBUMS";
    public static final String EXTRA_ARTWORKS = "com.aurel.aurel.extra.ARTWORKS";
    public static final String EXTRA_START_INDEX = "com.aurel.aurel.extra.START_INDEX";

    private ExoPlayer player;
    private MediaSession mediaSession;
    private RecentStore recentStore;

    private final Player.Listener historyListener = new Player.Listener() {
        @Override
        public void onMediaItemTransition(@Nullable MediaItem mediaItem, int reason) {
            if (mediaItem != null && mediaItem.mediaId != null
                    && !mediaItem.mediaId.trim().isEmpty()) {
                recentStore.record(mediaItem.mediaId);
            }
        }
    };

    @Override
    public void onCreate() {
        super.onCreate();
        recentStore = new RecentStore(getApplicationContext());
        player = new ExoPlayer.Builder(getApplicationContext()).build();
        player.addListener(historyListener);
        mediaSession = new MediaSession.Builder(this, player).build();
    }

    @Override
    public int onStartCommand(@Nullable Intent intent, int flags, int startId) {
        if (intent == null || player == null) {
            return super.onStartCommand(intent, flags, startId);
        }

        if (ACTION_PLAY.equals(intent.getAction())) {
            playSingle(intent);
        } else if (ACTION_PLAY_QUEUE.equals(intent.getAction())) {
            playQueue(intent);
        }
        return super.onStartCommand(intent, flags, startId);
    }

    private void playSingle(Intent intent) {
        Uri uri = intent.getData();
        if (uri == null) return;
        MediaMetadata.Builder metadata = new MediaMetadata.Builder()
                .setTitle(intent.getStringExtra(EXTRA_TITLE))
                .setArtist(intent.getStringExtra(EXTRA_ARTIST))
                .setAlbumTitle(intent.getStringExtra(EXTRA_ALBUM));
        String rawArtwork = intent.getStringExtra(EXTRA_ARTWORK);
        if (rawArtwork != null && !rawArtwork.isEmpty()) {
            metadata.setArtworkUri(Uri.parse(rawArtwork));
        }

        MediaItem item = new MediaItem.Builder()
                .setMediaId(uri.toString())
                .setUri(uri)
                .setMediaMetadata(metadata.build())
                .build();
        player.setMediaItem(item);
        player.prepare();
        player.play();
    }

    private void playQueue(Intent intent) {
        ArrayList<String> uris = intent.getStringArrayListExtra(EXTRA_URIS);
        ArrayList<String> titles = intent.getStringArrayListExtra(EXTRA_TITLES);
        ArrayList<String> artists = intent.getStringArrayListExtra(EXTRA_ARTISTS);
        ArrayList<String> albums = intent.getStringArrayListExtra(EXTRA_ALBUMS);
        ArrayList<String> artworks = intent.getStringArrayListExtra(EXTRA_ARTWORKS);
        if (uris == null || uris.isEmpty()) return;

        List<MediaItem> items = new ArrayList<>(uris.size());
        for (int i = 0; i < uris.size(); i++) {
            String rawUri = uris.get(i);
            if (rawUri == null || rawUri.isEmpty()) continue;

            MediaMetadata.Builder metadata = new MediaMetadata.Builder()
                    .setTitle(at(titles, i, "Unknown track"))
                    .setArtist(at(artists, i, "Unknown artist"))
                    .setAlbumTitle(at(albums, i, "Unknown album"));
            String artwork = at(artworks, i, "");
            if (!artwork.isEmpty()) metadata.setArtworkUri(Uri.parse(artwork));

            items.add(new MediaItem.Builder()
                    .setMediaId(rawUri)
                    .setUri(Uri.parse(rawUri))
                    .setMediaMetadata(metadata.build())
                    .build());
        }

        if (items.isEmpty()) return;
        int requestedIndex = intent.getIntExtra(EXTRA_START_INDEX, 0);
        int startIndex = Math.max(0, Math.min(requestedIndex, items.size() - 1));
        player.setMediaItems(items, startIndex, C.TIME_UNSET);
        player.prepare();
        player.play();
    }

    private String at(ArrayList<String> values, int index, String fallback) {
        if (values == null || index < 0 || index >= values.size()) return fallback;
        String value = values.get(index);
        return value == null || value.trim().isEmpty() ? fallback : value;
    }

    @Nullable
    @Override
    public MediaSession onGetSession(MediaSession.ControllerInfo controllerInfo) {
        return mediaSession;
    }

    @Override
    public void onDestroy() {
        if (player != null) player.removeListener(historyListener);
        if (mediaSession != null) {
            mediaSession.release();
            mediaSession = null;
        }
        if (player != null) {
            player.release();
            player = null;
        }
        super.onDestroy();
    }
}

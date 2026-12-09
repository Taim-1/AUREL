package com.aurel.aurel.playback;

import android.content.Intent;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;

import androidx.annotation.Nullable;
import androidx.media3.common.C;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MediaMetadata;
import androidx.media3.common.Player;
import androidx.media3.common.audio.AudioProcessor;
import androidx.media3.common.util.UnstableApi;
import androidx.media3.exoplayer.DefaultRenderersFactory;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.exoplayer.audio.AudioSink;
import androidx.media3.exoplayer.audio.DefaultAudioSink;
import androidx.media3.session.MediaSession;
import androidx.media3.session.MediaSessionService;

import com.aurel.aurel.data.PlaylistStore;
import com.aurel.aurel.data.RecentStore;
import com.aurel.aurel.visualizer.HarmonyAudioProcessor;

import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Owns the player for background playback and Android media controls. */
@UnstableApi
public final class PlaybackService extends MediaSessionService {
    public static final String ACTION_PLAY = "com.aurel.aurel.action.PLAY";
    public static final String ACTION_PLAY_QUEUE = "com.aurel.aurel.action.PLAY_QUEUE";
    public static final String EXTRA_TITLE = "com.aurel.aurel.extra.TITLE";
    public static final String EXTRA_ARTIST = "com.aurel.aurel.extra.ARTIST";
    public static final String EXTRA_ALBUM = "com.aurel.aurel.extra.ALBUM";
    public static final String EXTRA_ARTWORK = "com.aurel.aurel.extra.ARTWORK";
    public static final String EXTRA_START_INDEX = "com.aurel.aurel.extra.START_INDEX";

    private final ExecutorService queueExecutor =
            Executors.newSingleThreadExecutor();
    private final Handler mainHandler = new Handler(Looper.getMainLooper());

    private ExoPlayer player;
    private MediaSession mediaSession;
    private RecentStore recentStore;
    private PlaylistStore playlistStore;
    private int queueGeneration;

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
        playlistStore = new PlaylistStore(getApplicationContext());
        HarmonyAudioProcessor harmonyProcessor = new HarmonyAudioProcessor();
        DefaultRenderersFactory renderersFactory = new DefaultRenderersFactory(this) {
            @Override
            protected AudioSink buildAudioSink(
                    android.content.Context context,
                    boolean enableFloatOutput,
                    boolean enableAudioOutputPlaybackParams) {
                return new DefaultAudioSink.Builder(context)
                        .setAudioProcessors(new AudioProcessor[]{harmonyProcessor})
                        .build();
            }
        };
        player = new ExoPlayer.Builder(getApplicationContext(), renderersFactory).build();
        player.addListener(historyListener);
        mediaSession = new MediaSession.Builder(this, player).build();
    }

    @Override
    public int onStartCommand(@Nullable Intent intent, int flags, int startId) {
        if (intent == null || player == null) {
            return super.onStartCommand(intent, flags, startId);
        }

        if (ACTION_PLAY.equals(intent.getAction())) {
            queueGeneration++;
            playSingle(intent);
        } else if (ACTION_PLAY_QUEUE.equals(intent.getAction())) {
            loadQueueAsync(intent.getIntExtra(EXTRA_START_INDEX, 0));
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

    /** SQLite access and MediaItem creation happen off the service's main thread. */
    private void loadQueueAsync(int requestedIndex) {
        final int generation = ++queueGeneration;
        queueExecutor.execute(() -> {
            List<MediaItem> items = new ArrayList<>();
            try {
                List<PlaylistStore.QueueItem> savedQueue =
                        playlistStore.getPlaybackQueue();
                for (PlaylistStore.QueueItem track : savedQueue) {
                    if (track.uri == null || track.uri.trim().isEmpty()) continue;

                    MediaMetadata.Builder metadata = new MediaMetadata.Builder()
                            .setTitle(track.title)
                            .setArtist(track.artist)
                            .setAlbumTitle(track.album);
                    if (track.artworkUri != null && !track.artworkUri.isEmpty()) {
                        metadata.setArtworkUri(Uri.parse(track.artworkUri));
                    }

                    items.add(new MediaItem.Builder()
                            .setMediaId(track.uri)
                            .setUri(Uri.parse(track.uri))
                            .setMediaMetadata(metadata.build())
                            .build());
                }
            } catch (RuntimeException ignored) {
                // A failed local database read leaves the current player untouched.
            }

            mainHandler.post(() -> {
                if (player == null || generation != queueGeneration || items.isEmpty()) return;
                int startIndex = Math.max(0,
                        Math.min(requestedIndex, items.size() - 1));
                player.setMediaItems(items, startIndex, C.TIME_UNSET);
                player.prepare();
                player.play();
            });
        });
    }

    @Nullable
    @Override
    public MediaSession onGetSession(MediaSession.ControllerInfo controllerInfo) {
        return mediaSession;
    }

    @Override
    public void onDestroy() {
        queueGeneration++;
        mainHandler.removeCallbacksAndMessages(null);
        if (playlistStore != null) {
            // Close SQLite only after any queued queue-read has finished.
            queueExecutor.execute(() -> playlistStore.close());
        }
        queueExecutor.shutdown();
        if (player != null) player.removeListener(historyListener);
        if (mediaSession != null) {
            mediaSession.release();
            mediaSession = null;
        }
        if (player != null) {
            player.release();
            player = null;
        }
        if (playlistStore != null) {
            playlistStore.close();
            playlistStore = null;
        }
        super.onDestroy();
    }
}

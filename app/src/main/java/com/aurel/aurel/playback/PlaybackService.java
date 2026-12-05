package com.aurel.aurel.playback;

import android.content.Intent;
import android.net.Uri;

import androidx.annotation.Nullable;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MediaMetadata;
import androidx.media3.exoplayer.ExoPlayer;
import androidx.media3.session.MediaSession;
import androidx.media3.session.MediaSessionService;

/** Owns the player for background playback and Android media controls. */
public final class PlaybackService extends MediaSessionService {
    public static final String ACTION_PLAY = "com.aurel.aurel.action.PLAY";
    public static final String EXTRA_TITLE = "com.aurel.aurel.extra.TITLE";
    public static final String EXTRA_ARTIST = "com.aurel.aurel.extra.ARTIST";
    public static final String EXTRA_ALBUM = "com.aurel.aurel.extra.ALBUM";

    private ExoPlayer player;
    private MediaSession mediaSession;

    @Override
    public void onCreate() {
        super.onCreate();
        player = new ExoPlayer.Builder(getApplicationContext()).build();
        mediaSession = new MediaSession.Builder(this, player).build();
    }

    @Override
    public int onStartCommand(@Nullable Intent intent, int flags, int startId) {
        if (intent != null && ACTION_PLAY.equals(intent.getAction())) {
            Uri uri = intent.getData();
            if (uri != null && player != null) {
                MediaMetadata metadata = new MediaMetadata.Builder()
                        .setTitle(intent.getStringExtra(EXTRA_TITLE))
                        .setArtist(intent.getStringExtra(EXTRA_ARTIST))
                        .setAlbumTitle(intent.getStringExtra(EXTRA_ALBUM))
                        .build();

                MediaItem item = new MediaItem.Builder()
                        .setUri(uri)
                        .setMediaMetadata(metadata)
                        .build();

                player.setMediaItem(item);
                player.prepare();
                player.play();
            }
        }
        return super.onStartCommand(intent, flags, startId);
    }

    @Nullable
    @Override
    public MediaSession onGetSession(MediaSession.ControllerInfo controllerInfo) {
        return mediaSession;
    }

    @Override
    public void onDestroy() {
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

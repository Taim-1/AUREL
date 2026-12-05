package com.aurel.aurel;

import android.content.ComponentName;
import android.graphics.Typeface;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.SeekBar;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.appcompat.app.AppCompatActivity;
import androidx.core.content.ContextCompat;
import androidx.media3.common.MediaMetadata;
import androidx.media3.common.Player;
import androidx.media3.session.MediaController;
import androidx.media3.session.SessionToken;

import com.aurel.aurel.playback.PlaybackService;
import com.google.common.util.concurrent.ListenableFuture;

import java.util.Locale;
import java.util.concurrent.TimeUnit;

/** Full-screen controller connected to the background MediaSession. */
public final class PlayerActivity extends AppCompatActivity {
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final Runnable progressUpdater = new Runnable() {
        @Override public void run() {
            updateProgress();
            handler.postDelayed(this, 500);
        }
    };

    private MediaController controller;
    private ListenableFuture<MediaController> controllerFuture;
    private TextView title;
    private TextView artist;
    private TextView playPause;
    private TextView elapsed;
    private TextView duration;
    private SeekBar seekBar;
    private boolean userSeeking;
    private boolean destroyed;

    private final Player.Listener playerListener = new Player.Listener() {
        @Override public void onMediaMetadataChanged(@NonNull MediaMetadata metadata) {
            renderMetadata(metadata);
        }
        @Override public void onIsPlayingChanged(boolean isPlaying) {
            if (playPause != null) playPause.setText(isPlaying ? "PAUSE" : "PLAY");
        }
        @Override public void onPlaybackStateChanged(int state) {
            updateProgress();
        }
        @Override public void onRepeatModeChanged(int repeatMode) {
            updateModeLabels();
        }
        @Override public void onShuffleModeEnabledChanged(boolean enabled) {
            updateModeLabels();
        }
    };

    @Override protected void onCreate(@Nullable Bundle state) {
        super.onCreate(state);
        buildUi();
        connect();
    }

    private void buildUi() {
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setGravity(Gravity.CENTER_HORIZONTAL);
        root.setPadding(dp(26), dp(28), dp(26), dp(24));
        root.setBackgroundColor(0xFF090A0C);

        TextView back = label("BACK", 10, 0xFFD9BC82, true);
        back.setGravity(Gravity.START | Gravity.CENTER_VERTICAL);
        back.setOnClickListener(v -> finish());
        root.addView(back, new LinearLayout.LayoutParams(-1, dp(40)));

        TextView brand = label("AUREL", 13, 0xFFD9BC82, true);
        brand.setLetterSpacing(0.24f);
        brand.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams brandParams = new LinearLayout.LayoutParams(-1, dp(34));
        brandParams.topMargin = dp(18);
        root.addView(brand, brandParams);

        TextView artwork = label("A", 112, 0xFFD9BC82, true);
        artwork.setGravity(Gravity.CENTER);
        artwork.setBackgroundColor(0xFF171719);
        LinearLayout.LayoutParams artParams = new LinearLayout.LayoutParams(-1, 0, 1f);
        artParams.topMargin = dp(34);
        artParams.bottomMargin = dp(32);
        root.addView(artwork, artParams);

        title = label("Preparing track…", 21, 0xFFF2EEE7, true);
        title.setGravity(Gravity.CENTER);
        title.setMaxLines(2);
        root.addView(title, new LinearLayout.LayoutParams(-1, -2));

        artist = label("AUREL PLAYER", 13, 0xFF9C968B, false);
        artist.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams artistParams = new LinearLayout.LayoutParams(-1, -2);
        artistParams.topMargin = dp(8);
        root.addView(artist, artistParams);

        seekBar = new SeekBar(this);
        seekBar.setMax(1000);
        seekBar.setProgressTintList(android.content.res.ColorStateList.valueOf(0xFFD9BC82));
        seekBar.setThumbTintList(android.content.res.ColorStateList.valueOf(0xFFF0D7A5));
        seekBar.setProgressBackgroundTintList(
                android.content.res.ColorStateList.valueOf(0xFF39352E));
        LinearLayout.LayoutParams seekParams = new LinearLayout.LayoutParams(-1, dp(38));
        seekParams.topMargin = dp(26);
        root.addView(seekBar, seekParams);

        LinearLayout times = new LinearLayout(this);
        times.setGravity(Gravity.CENTER_VERTICAL);
        elapsed = label("0:00", 11, 0xFF969188, false);
        duration = label("0:00", 11, 0xFF969188, false);
        times.addView(elapsed, new LinearLayout.LayoutParams(0, -2, 1));
        duration.setGravity(Gravity.END);
        times.addView(duration, new LinearLayout.LayoutParams(0, -2, 1));
        root.addView(times);

        LinearLayout controls = new LinearLayout(this);
        controls.setGravity(Gravity.CENTER);
        TextView previous = control("PREV");
        previous.setOnClickListener(v -> {
            if (controller != null) controller.seekToPreviousMediaItem();
        });
        controls.addView(previous, new LinearLayout.LayoutParams(0, dp(54), 1));

        playPause = control("PLAY");
        playPause.setTextColor(0xFFD9BC82);
        playPause.setTextSize(15);
        playPause.setOnClickListener(v -> togglePlayback());
        controls.addView(playPause, new LinearLayout.LayoutParams(0, dp(54), 1.4f));

        TextView next = control("NEXT");
        next.setOnClickListener(v -> {
            if (controller != null) controller.seekToNextMediaItem();
        });
        controls.addView(next, new LinearLayout.LayoutParams(0, dp(54), 1));
        LinearLayout.LayoutParams controlsParams = new LinearLayout.LayoutParams(-1, dp(64));
        controlsParams.topMargin = dp(16);
        root.addView(controls, controlsParams);

        LinearLayout extraControls = new LinearLayout(this);
        extraControls.setGravity(Gravity.CENTER);
        TextView back10 = control("−10 SEC");
        back10.setOnClickListener(v -> seekBy(-10_000));
        extraControls.addView(back10, new LinearLayout.LayoutParams(0, dp(42), 1));

        TextView shuffle = control("SHUFFLE OFF");
        shuffle.setOnClickListener(v -> {
            if (controller != null) {
                controller.setShuffleModeEnabled(!controller.getShuffleModeEnabled());
                updateModeLabels();
            }
        });
        extraControls.addView(shuffle, new LinearLayout.LayoutParams(0, dp(42), 1.2f));

        TextView repeat = control("REPEAT OFF");
        repeat.setOnClickListener(v -> {
            if (controller != null) {
                int mode = controller.getRepeatMode();
                int nextMode = mode == Player.REPEAT_MODE_OFF
                        ? Player.REPEAT_MODE_ALL
                        : mode == Player.REPEAT_MODE_ALL
                        ? Player.REPEAT_MODE_ONE : Player.REPEAT_MODE_OFF;
                controller.setRepeatMode(nextMode);
                updateModeLabels();
            }
        });
        extraControls.addView(repeat, new LinearLayout.LayoutParams(0, dp(42), 1.2f));

        TextView forward10 = control("+10 SEC");
        forward10.setOnClickListener(v -> seekBy(10_000));
        extraControls.addView(forward10, new LinearLayout.LayoutParams(0, dp(42), 1));
        LinearLayout.LayoutParams extraParams = new LinearLayout.LayoutParams(-1, dp(48));
        extraParams.topMargin = dp(4);
        root.addView(extraControls, extraParams);
        shuffle.setTag("shuffle");
        repeat.setTag("repeat");

        TextView footer = label("FEEL THE MUSIC", 9, 0xFF716D65, false);
        footer.setLetterSpacing(0.2f);
        footer.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams footerParams = new LinearLayout.LayoutParams(-1, dp(36));
        footerParams.topMargin = dp(18);
        root.addView(footer, footerParams);

        seekBar.setOnSeekBarChangeListener(new SeekBar.OnSeekBarChangeListener() {
            @Override public void onProgressChanged(SeekBar bar, int value, boolean fromUser) {
                if (fromUser && controller != null && controller.getDuration() > 0) {
                    elapsed.setText(formatTime(controller.getDuration() * value / 1000L));
                }
            }
            @Override public void onStartTrackingTouch(SeekBar bar) {
                userSeeking = true;
            }
            @Override public void onStopTrackingTouch(SeekBar bar) {
                if (controller != null && controller.getDuration() > 0) {
                    controller.seekTo(controller.getDuration() * bar.getProgress() / 1000L);
                }
                userSeeking = false;
                updateProgress();
            }
        });
        setContentView(root);
    }

    private void connect() {
        SessionToken token = new SessionToken(this,
                new ComponentName(this, PlaybackService.class));
        controllerFuture = new MediaController.Builder(this, token).buildAsync();
        controllerFuture.addListener(() -> {
            if (destroyed) return;
            try {
                controller = controllerFuture.get();
                controller.addListener(playerListener);
                renderMetadata(controller.getMediaMetadata());
                updateProgress();
                updateModeLabels();
            } catch (Exception error) {
                title.setText("Player unavailable");
                artist.setText("Return to your library and try again.");
            }
        }, ContextCompat.getMainExecutor(this));
    }

    private void renderMetadata(MediaMetadata metadata) {
        if (metadata == null) return;
        if (metadata.title != null) title.setText(metadata.title);
        if (metadata.artist != null) artist.setText(metadata.artist);
    }

    private void togglePlayback() {
        if (controller == null) return;
        if (controller.isPlaying()) controller.pause();
        else controller.play();
    }

    private void seekBy(long delta) {
        if (controller == null || controller.getDuration() <= 0) return;
        long target = Math.max(0L, Math.min(controller.getDuration(),
                controller.getCurrentPosition() + delta));
        controller.seekTo(target);
        updateProgress();
    }

    private void updateModeLabels() {
        if (controller == null) return;
        View shuffle = findControl("shuffle");
        View repeat = findControl("repeat");
        if (shuffle instanceof TextView) {
            ((TextView) shuffle).setText(controller.getShuffleModeEnabled()
                    ? "SHUFFLE ON" : "SHUFFLE OFF");
        }
        if (repeat instanceof TextView) {
            int mode = controller.getRepeatMode();
            ((TextView) repeat).setText(mode == Player.REPEAT_MODE_ONE
                    ? "REPEAT ONE" : mode == Player.REPEAT_MODE_ALL
                    ? "REPEAT ALL" : "REPEAT OFF");
        }
    }

    private View findControl(String tag) {
        if (getWindow() == null || getWindow().getDecorView() == null) return null;
        return getWindow().getDecorView().findViewWithTag(tag);
    }

    private void updateProgress() {
        if (controller == null || userSeeking) return;
        long total = Math.max(0L, controller.getDuration());
        long current = Math.max(0L, controller.getCurrentPosition());
        seekBar.setProgress(total > 0
                ? (int) Math.min(1000L, current * 1000L / total) : 0);
        elapsed.setText(formatTime(current));
        duration.setText(formatTime(total));
        playPause.setText(controller.isPlaying() ? "PAUSE" : "PLAY");
    }

    private String formatTime(long millis) {
        long seconds = TimeUnit.MILLISECONDS.toSeconds(Math.max(0L, millis));
        return String.format(Locale.ROOT, "%d:%02d", seconds / 60, seconds % 60);
    }

    private TextView label(String value, float size, int color, boolean bold) {
        TextView view = new TextView(this);
        view.setText(value);
        view.setTextSize(size);
        view.setTextColor(color);
        if (bold) view.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
        return view;
    }

    private TextView control(String value) {
        TextView view = label(value, 12, 0xFFECE7DE, true);
        view.setGravity(Gravity.CENTER);
        return view;
    }

    private int dp(float value) {
        return (int) (value * getResources().getDisplayMetrics().density + 0.5f);
    }

    @Override protected void onStart() {
        super.onStart();
        handler.post(progressUpdater);
    }

    @Override protected void onStop() {
        handler.removeCallbacks(progressUpdater);
        super.onStop();
    }

    @Override protected void onDestroy() {
        destroyed = true;
        handler.removeCallbacksAndMessages(null);
        if (controller != null) controller.removeListener(playerListener);
        if (controllerFuture != null) MediaController.releaseFuture(controllerFuture);
        super.onDestroy();
    }
}

package com.aurel.aurel;

import android.content.ActivityNotFoundException;
import android.content.ComponentName;
import android.content.Intent;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Typeface;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.view.View;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;

import androidx.annotation.NonNull;
import androidx.annotation.Nullable;
import androidx.appcompat.app.AlertDialog;
import androidx.appcompat.app.AppCompatActivity;
import androidx.core.content.ContextCompat;
import androidx.media3.common.C;
import androidx.media3.common.MediaItem;
import androidx.media3.common.MediaMetadata;
import androidx.media3.common.Player;
import androidx.media3.session.MediaController;
import androidx.media3.session.SessionToken;

import com.aurel.aurel.data.LyricsStore;
import com.aurel.aurel.data.PlaylistStore;
import com.aurel.aurel.data.AppearanceStore;
import com.aurel.aurel.lyrics.LrcParser;
import com.aurel.aurel.playback.PlaybackService;
import com.aurel.aurel.visualizer.AudioVisualizerState;
import com.aurel.aurel.visualizer.HarmonyProgressView;
import com.google.common.util.concurrent.ListenableFuture;

import java.io.BufferedReader;
import java.io.InputStream;
import java.io.InputStreamReader;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

/** Full-screen controller connected to the background MediaSession. */
public final class PlayerActivity extends AppCompatActivity {
    private static final int REQUEST_LRC_FILE = 820;
    private final Handler handler = new Handler(Looper.getMainLooper());
    private final ExecutorService artworkExecutor = Executors.newSingleThreadExecutor();
    private final ExecutorService lyricsExecutor = Executors.newSingleThreadExecutor();
    private final ExecutorService databaseExecutor = Executors.newSingleThreadExecutor();
    private final Runnable progressUpdater = new Runnable() {
        @Override public void run() {
            updateProgress();
            handler.postDelayed(this, 50);
        }
    };

    private MediaController controller;
    private ListenableFuture<MediaController> controllerFuture;
    private TextView title;
    private TextView artist;
    private TextView playPause;
    private TextView elapsed;
    private TextView duration;
    private TextView favoriteButton;
    private TextView artworkFallback;
    private ImageView artworkImage;
    private HarmonyProgressView harmonyProgress;
    private final float[] waveformSamples = new float[64];
    private Uri requestedArtwork;
    private LyricsStore lyricsStore;
    private AppearanceStore appearanceStore;
    private PlaylistStore playlistStore;
    private View rootView;
    private String currentTrackUri;
    private List<LrcParser.Line> lyricLines = Collections.emptyList();
    private final List<TextView> lyricRows = new ArrayList<>();
    private AlertDialog lyricsDialog;
    private ScrollView lyricsScroll;
    private int activeLyricIndex = -2;
    private int favoriteRequestId;
    private boolean userSeeking;
    private boolean destroyed;

    private final Player.Listener playerListener = new Player.Listener() {
        @Override public void onMediaMetadataChanged(@NonNull MediaMetadata metadata) {
            renderMetadata(metadata);
        }
        @Override public void onIsPlayingChanged(boolean isPlaying) {
            if (playPause != null) playPause.setText(isPlaying ? "PAUSE" : "PLAY");
            if (!isPlaying) AudioVisualizerState.reset();
            updateProgress();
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
        @Override public void onMediaItemTransition(@Nullable androidx.media3.common.MediaItem item,
                                                    int reason) {
            currentTrackUri = item == null ? null : item.mediaId;
            dismissLyrics();
            refreshFavoriteState();
        }
    };

    @Override protected void onCreate(@Nullable Bundle state) {
        super.onCreate(state);
        lyricsStore = new LyricsStore(this);
        appearanceStore = new AppearanceStore(this);
        playlistStore = new PlaylistStore(this);
        buildUi();
        connect();
    }

    private void buildUi() {
        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setGravity(Gravity.CENTER_HORIZONTAL);
        root.setPadding(dp(24), dp(24), dp(24), dp(20));
        root.setBackgroundColor(0xFF090A0C);

        TextView back = label("BACK", 10, appearanceStore.getAccentColor(), true);
        back.setGravity(Gravity.START | Gravity.CENTER_VERTICAL);
        back.setOnClickListener(v -> finish());
        root.addView(back, new LinearLayout.LayoutParams(-1, dp(36)));

        TextView brand = label("AUREL", 13, appearanceStore.getAccentColor(), true);
        brand.setLetterSpacing(0.24f);
        brand.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams brandParams = new LinearLayout.LayoutParams(-1, dp(32));
        brandParams.topMargin = dp(12);
        root.addView(brand, brandParams);

        FrameLayout artworkFrame = new FrameLayout(this);
        artworkFrame.setBackgroundColor(0xFF171719);
        artworkFallback = label("A", 112, appearanceStore.getAccentColor(), true);
        artworkFallback.setGravity(Gravity.CENTER);
        artworkFrame.addView(artworkFallback, new FrameLayout.LayoutParams(-1, -1));

        artworkImage = new ImageView(this);
        artworkImage.setScaleType(ImageView.ScaleType.CENTER_CROP);
        artworkImage.setVisibility(View.GONE);
        artworkFrame.addView(artworkImage, new FrameLayout.LayoutParams(-1, -1));

        LinearLayout.LayoutParams artParams =
                new LinearLayout.LayoutParams(-1, 0, 1f);
        artParams.topMargin = dp(22);
        artParams.bottomMargin = dp(22);
        root.addView(artworkFrame, artParams);

        title = label("Preparing track…", 21, 0xFFF2EEE7, true);
        title.setGravity(Gravity.CENTER);
        title.setMaxLines(2);
        root.addView(title, new LinearLayout.LayoutParams(-1, -2));

        artist = label("AUREL PLAYER", 13, 0xFF9C968B, false);
        artist.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams artistParams = new LinearLayout.LayoutParams(-1, -2);
        artistParams.topMargin = dp(7);
        root.addView(artist, artistParams);

        harmonyProgress = new HarmonyProgressView(this);
        harmonyProgress.setAccentColor(appearanceStore.getAccentColor());
        LinearLayout.LayoutParams seekParams = new LinearLayout.LayoutParams(-1, dp(38));
        seekParams.topMargin = dp(18);
        root.addView(harmonyProgress, seekParams);

        harmonyProgress.setSeekListener(new HarmonyProgressView.SeekListener() {
            @Override public void onStart() {
                userSeeking = true;
            }
            @Override public void onPreview(float value) {
                if (controller != null && controller.getDuration() > 0) {
                    elapsed.setText(formatTime((long) (controller.getDuration() * value)));
                }
            }
            @Override public void onCommit(float value) {
                if (controller != null && controller.getDuration() > 0) {
                    controller.seekTo((long) (controller.getDuration() * value));
                }
                userSeeking = false;
                updateProgress();
            }
        });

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
        playPause.setTextColor(appearanceStore.getAccentColor());
        playPause.setTextSize(15);
        playPause.setOnClickListener(v -> togglePlayback());
        controls.addView(playPause, new LinearLayout.LayoutParams(0, dp(54), 1.4f));

        TextView next = control("NEXT");
        next.setOnClickListener(v -> {
            if (controller != null) controller.seekToNextMediaItem();
        });
        controls.addView(next, new LinearLayout.LayoutParams(0, dp(54), 1));

        LinearLayout.LayoutParams controlsParams = new LinearLayout.LayoutParams(-1, dp(60));
        controlsParams.topMargin = dp(12);
        root.addView(controls, controlsParams);

        LinearLayout extraControls = new LinearLayout(this);
        extraControls.setGravity(Gravity.CENTER);

        TextView back10 = control("−10 SEC");
        back10.setOnClickListener(v -> seekBy(-10_000));
        extraControls.addView(back10, new LinearLayout.LayoutParams(0, dp(42), 1));

        TextView shuffle = control("SHUFFLE OFF");
        shuffle.setTag("shuffle");
        shuffle.setOnClickListener(v -> {
            if (controller != null) {
                controller.setShuffleModeEnabled(!controller.getShuffleModeEnabled());
                updateModeLabels();
            }
        });
        extraControls.addView(shuffle, new LinearLayout.LayoutParams(0, dp(42), 1.2f));

        TextView repeat = control("REPEAT OFF");
        repeat.setTag("repeat");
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

        LinearLayout.LayoutParams extraParams = new LinearLayout.LayoutParams(-1, dp(46));
        extraParams.topMargin = dp(2);
        root.addView(extraControls, extraParams);

        TextView footer = label("FEEL THE MUSIC", 9, 0xFF716D65, false);
        footer.setLetterSpacing(0.2f);
        footer.setGravity(Gravity.CENTER);
        LinearLayout.LayoutParams footerParams = new LinearLayout.LayoutParams(-1, dp(30));
        footerParams.topMargin = dp(12);

        LinearLayout actionRow = new LinearLayout(this);
        actionRow.setGravity(Gravity.CENTER);

        favoriteButton = control("ADD TO FAVORITES");
        favoriteButton.setTextColor(appearanceStore.getAccentColor());
        favoriteButton.setTextSize(10);
        favoriteButton.setOnClickListener(v -> toggleFavorite());
        actionRow.addView(favoriteButton, new LinearLayout.LayoutParams(0, dp(40), 1.2f));

        TextView queueButton = control("PLAY QUEUE");
        queueButton.setTextSize(10);
        queueButton.setOnClickListener(v -> showQueue());
        actionRow.addView(queueButton, new LinearLayout.LayoutParams(0, dp(40), 1));

        root.addView(actionRow, new LinearLayout.LayoutParams(-1, dp(42)));

        TextView sourcesButton = control("FIND THIS TRACK ONLINE");
        sourcesButton.setTextColor(appearanceStore.getAccentColor());
        sourcesButton.setTextSize(10);
        sourcesButton.setOnClickListener(v -> openStreamingSources());
        LinearLayout.LayoutParams sourcesParams =
                new LinearLayout.LayoutParams(-1, dp(34));
        sourcesParams.topMargin = dp(4);
        root.addView(sourcesButton, sourcesParams);

        TextView lyricsButton = control("OPEN LYRICS");
        lyricsButton.setTextColor(appearanceStore.getAccentColor());
        lyricsButton.setTextSize(10);
        lyricsButton.setOnClickListener(v -> openLyrics());
        root.addView(lyricsButton, new LinearLayout.LayoutParams(-1, dp(34)));
        root.addView(footer, footerParams);

        rootView = root;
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
                androidx.media3.common.MediaItem current = controller.getCurrentMediaItem();
                currentTrackUri = current == null ? null : current.mediaId;
                renderMetadata(controller.getMediaMetadata());
                refreshFavoriteState();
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
        if (artworkFallback != null) artworkFallback.setTextColor(appearanceStore.getAccentColor());
        showArtwork(metadata.artworkUri);
    }

    private void showArtwork(@Nullable Uri uri) {
        if (uri == null) {
            requestedArtwork = null;
            artworkImage.setImageDrawable(null);
            artworkImage.setVisibility(View.GONE);
            artworkFallback.setVisibility(View.VISIBLE);
            return;
        }

        requestedArtwork = uri;
        artworkImage.setVisibility(View.GONE);
        artworkFallback.setVisibility(View.VISIBLE);

        artworkExecutor.execute(() -> {
            Bitmap bitmap = decodeArtwork(uri);
            handler.post(() -> {
                if (destroyed || !uri.equals(requestedArtwork)) {
                    if (bitmap != null) bitmap.recycle();
                    return;
                }
                if (bitmap == null) {
                    artworkImage.setImageDrawable(null);
                    artworkImage.setVisibility(View.GONE);
                    artworkFallback.setVisibility(View.VISIBLE);
                } else {
                    artworkImage.setImageBitmap(bitmap);
                    artworkImage.setVisibility(View.VISIBLE);
                    artworkFallback.setVisibility(View.GONE);
                }
            });
        });
    }

    private Bitmap decodeArtwork(Uri uri) {
        try {
            BitmapFactory.Options bounds = new BitmapFactory.Options();
            bounds.inJustDecodeBounds = true;
            try (InputStream stream = getContentResolver().openInputStream(uri)) {
                if (stream == null) return null;
                BitmapFactory.decodeStream(stream, null, bounds);
            }
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null;

            int sample = 1;
            while (bounds.outWidth / sample > 900 || bounds.outHeight / sample > 900) {
                sample *= 2;
            }
            BitmapFactory.Options options = new BitmapFactory.Options();
            options.inSampleSize = sample;
            options.inPreferredConfig = Bitmap.Config.RGB_565;

            try (InputStream stream = getContentResolver().openInputStream(uri)) {
                return stream == null ? null : BitmapFactory.decodeStream(stream, null, options);
            }
        } catch (Exception ignored) {
            return null;
        }
    }

    private void showQueue() {
        if (controller == null || controller.getMediaItemCount() == 0) {
            android.widget.Toast.makeText(this, "The playback queue is empty.",
                    android.widget.Toast.LENGTH_SHORT).show();
            return;
        }

        int count = controller.getMediaItemCount();
        int currentIndex = controller.getCurrentMediaItemIndex();
        String[] rows = new String[count];
        for (int i = 0; i < count; i++) {
            MediaItem item = controller.getMediaItemAt(i);
            MediaMetadata metadata = item.mediaMetadata;
            String songTitle = metadata.title == null ? "Unknown track"
                    : metadata.title.toString();
            String songArtist = metadata.artist == null ? "Unknown artist"
                    : metadata.artist.toString();
            rows[i] = (i == currentIndex ? "NOW PLAYING  ·  " : "")
                    + songTitle + "  —  " + songArtist;
        }

        new AlertDialog.Builder(this)
                .setTitle("PLAYBACK QUEUE  ·  " + count)
                .setItems(rows, (dialog, selected) -> {
                    if (controller != null && selected < controller.getMediaItemCount()) {
                        controller.seekTo(selected, C.TIME_UNSET);
                        controller.play();
                    }
                })
                .setNegativeButton("CLOSE", null)
                .show();
    }

    private long ensureFavoritesPlaylist() {
        for (PlaylistStore.Playlist playlist : playlistStore.getAll()) {
            if ("Favorites".equalsIgnoreCase(playlist.name)) return playlist.id;
        }
        try {
            return playlistStore.create("Favorites");
        } catch (RuntimeException possibleDuplicate) {
            for (PlaylistStore.Playlist playlist : playlistStore.getAll()) {
                if ("Favorites".equalsIgnoreCase(playlist.name)) return playlist.id;
            }
            return -1L;
        }
    }

    private void refreshFavoriteState() {
        final String uri = currentTrackUri;
        final int requestId = ++favoriteRequestId;
        if (uri == null || uri.isEmpty()) {
            favoriteButton.setText("ADD TO FAVORITES");
            favoriteButton.setEnabled(false);
            return;
        }
        favoriteButton.setEnabled(true);
        databaseExecutor.execute(() -> {
            boolean saved = false;
            try {
                long id = ensureFavoritesPlaylist();
                saved = id > 0L && playlistStore.containsTrack(id, uri);
            } catch (RuntimeException ignored) {
                // A temporary database error leaves the action available for retry.
            }
            final boolean isSaved = saved;
            handler.post(() -> {
                if (destroyed || requestId != favoriteRequestId
                        || !uri.equals(currentTrackUri)) return;
                favoriteButton.setText(isSaved ? "SAVED TO FAVORITES" : "ADD TO FAVORITES");
            });
        });
    }

    private void toggleFavorite() {
        final String uri = currentTrackUri;
        if (uri == null || uri.isEmpty() || destroyed) return;
        final int requestId = ++favoriteRequestId;
        favoriteButton.setEnabled(false);
        favoriteButton.setText("SAVING…");

        databaseExecutor.execute(() -> {
            boolean saved = false;
            boolean success = false;
            try {
                long id = ensureFavoritesPlaylist();
                if (id > 0L) {
                    if (playlistStore.containsTrack(id, uri)) {
                        playlistStore.removeTrack(id, uri);
                        saved = false;
                    } else {
                        playlistStore.addTrack(id, uri);
                        saved = playlistStore.containsTrack(id, uri);
                    }
                    success = true;
                }
            } catch (RuntimeException ignored) {
                // Surface failure without changing the saved state label.
            }
            final boolean isSaved = saved;
            final boolean completed = success;
            handler.post(() -> {
                if (destroyed || requestId != favoriteRequestId
                        || !uri.equals(currentTrackUri)) return;
                favoriteButton.setEnabled(true);
                if (completed) {
                    favoriteButton.setText(isSaved ? "SAVED TO FAVORITES" : "ADD TO FAVORITES");
                    android.widget.Toast.makeText(this,
                            isSaved ? "Added to Favorites." : "Removed from Favorites.",
                            android.widget.Toast.LENGTH_SHORT).show();
                } else {
                    favoriteButton.setText("TRY AGAIN");
                }
            });
        });
    }

    private void openStreamingSources() {
        if (controller == null || controller.getCurrentMediaItem() == null) {
            android.widget.Toast.makeText(this, "Play a song first.",
                    android.widget.Toast.LENGTH_SHORT).show();
            return;
        }

        MediaMetadata metadata = controller.getCurrentMediaItem().mediaMetadata;
        String query = com.aurel.aurel.services.StreamingLinks.trackSearchQuery(
                metadata.title == null ? "" : metadata.title.toString(),
                metadata.artist == null ? "" : metadata.artist.toString());

        Intent request = new Intent(this, StreamingServicesActivity.class);
        request.putExtra(StreamingServicesActivity.EXTRA_INITIAL_QUERY, query);
        startActivity(request);
    }

    private void openLyrics() {
        if (controller == null || controller.getCurrentMediaItem() == null) {
            android.widget.Toast.makeText(this, "Play a song first.",
                    android.widget.Toast.LENGTH_SHORT).show();
            return;
        }
        androidx.media3.common.MediaItem current = controller.getCurrentMediaItem();
        currentTrackUri = current == null ? null : current.mediaId;
        if (currentTrackUri == null || currentTrackUri.isEmpty()) {
            selectLyricsFile();
            return;
        }

        Uri saved = lyricsStore.find(currentTrackUri);
        if (saved != null) {
            loadLyrics(saved, currentTrackUri);
        } else {
            selectLyricsFile();
        }
    }

    private void selectLyricsFile() {
        Intent request = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        request.addCategory(Intent.CATEGORY_OPENABLE);
        request.setType("*/*");
        request.putExtra(Intent.EXTRA_TITLE, "Choose an LRC lyrics file");
        try {
            startActivityForResult(request, REQUEST_LRC_FILE);
        } catch (ActivityNotFoundException error) {
            android.widget.Toast.makeText(this, "No document picker is available.",
                    android.widget.Toast.LENGTH_LONG).show();
        }
    }

    @Override
    protected void onActivityResult(int requestCode, int resultCode, @Nullable Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode != REQUEST_LRC_FILE || resultCode != RESULT_OK
                || data == null || data.getData() == null) return;

        Uri selected = data.getData();
        try {
            int flags = data.getFlags()
                    & (Intent.FLAG_GRANT_READ_URI_PERMISSION
                    | Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION);
            getContentResolver().takePersistableUriPermission(
                    selected, flags & Intent.FLAG_GRANT_READ_URI_PERMISSION);
        } catch (SecurityException ignored) {
            // Some document providers grant only temporary read access.
        }

        if (currentTrackUri != null) lyricsStore.remember(currentTrackUri, selected);
        loadLyrics(selected, currentTrackUri);
    }

    private void loadLyrics(Uri source, String mediaUri) {
        lyricsExecutor.execute(() -> {
            List<LrcParser.Line> parsed = Collections.emptyList();
            try (InputStream stream = getContentResolver().openInputStream(source);
                 BufferedReader reader = stream == null ? null
                         : new BufferedReader(new InputStreamReader(stream, StandardCharsets.UTF_8))) {
                if (reader != null) {
                    StringBuilder content = new StringBuilder();
                    char[] buffer = new char[4096];
                    int count;
                    while ((count = reader.read(buffer)) != -1) content.append(buffer, 0, count);
                    parsed = LrcParser.parse(content.toString());
                }
            } catch (Exception ignored) {
                // Missing permission or unavailable document: let the user choose another file.
            }

            List<LrcParser.Line> result = parsed;
            handler.post(() -> {
                if (destroyed || (mediaUri != null && !mediaUri.equals(currentTrackUri))) return;
                if (result.isEmpty()) {
                    android.widget.Toast.makeText(this,
                            "No valid timestamped lyrics were found in that file.",
                            android.widget.Toast.LENGTH_LONG).show();
                    return;
                }
                showLyrics(result);
            });
        });
    }

    private void showLyrics(List<LrcParser.Line> lines) {
        dismissLyrics();
        lyricLines = lines;
        lyricRows.clear();
        activeLyricIndex = -2;

        LinearLayout content = new LinearLayout(this);
        content.setOrientation(LinearLayout.VERTICAL);
        content.setPadding(dp(18), dp(12), dp(18), dp(18));

        for (LrcParser.Line line : lines) {
            TextView row = label(line.text.isEmpty() ? "♪" : line.text,
                    14, 0xFFA8A196, false);
            row.setPadding(0, dp(12), 0, dp(12));
            row.setGravity(Gravity.CENTER);
            row.setLineSpacing(dp(3), 1.0f);
            content.addView(row, new LinearLayout.LayoutParams(-1, -2));
            lyricRows.add(row);
        }

        lyricsScroll = new ScrollView(this);
        lyricsScroll.setFillViewport(true);
        lyricsScroll.addView(content);
        lyricsDialog = new AlertDialog.Builder(this)
                .setTitle("LYRICS")
                .setView(lyricsScroll)
                .setPositiveButton("CLOSE", null)
                .create();
        lyricsDialog.setOnDismissListener(dialog -> {
            lyricsDialog = null;
            lyricsScroll = null;
            lyricRows.clear();
            lyricLines = Collections.emptyList();
            activeLyricIndex = -2;
        });
        lyricsDialog.show();
        updateActiveLyrics();
    }

    private void updateActiveLyrics() {
        if (lyricsDialog == null || !lyricsDialog.isShowing()
                || controller == null || lyricLines.isEmpty()) return;

        int active = LrcParser.activeLine(lyricLines, controller.getCurrentPosition());
        if (active == activeLyricIndex) return;

        if (activeLyricIndex >= 0 && activeLyricIndex < lyricRows.size()) {
            TextView previous = lyricRows.get(activeLyricIndex);
            previous.setTextColor(0xFFA8A196);
            previous.setTypeface(Typeface.DEFAULT, Typeface.NORMAL);
        }
        activeLyricIndex = active;
        if (active >= 0 && active < lyricRows.size()) {
            TextView current = lyricRows.get(active);
            current.setTextColor(appearanceStore.getAccentColor());
            current.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
            if (lyricsScroll != null) {
                lyricsScroll.post(() -> lyricsScroll.smoothScrollTo(0,
                        Math.max(0, current.getTop() - lyricsScroll.getHeight() / 2)));
            }
        }
    }

    private void dismissLyrics() {
        if (lyricsDialog != null && lyricsDialog.isShowing()) {
            lyricsDialog.dismiss();
        }
        lyricsDialog = null;
        lyricsScroll = null;
        lyricRows.clear();
        lyricLines = Collections.emptyList();
        activeLyricIndex = -2;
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
        View shuffle = getWindow().getDecorView().findViewWithTag("shuffle");
        View repeat = getWindow().getDecorView().findViewWithTag("repeat");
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

    private void updateProgress() {
        if (controller == null || userSeeking) return;
        long total = Math.max(0L, controller.getDuration());
        long current = Math.max(0L, controller.getCurrentPosition());
        harmonyProgress.setProgress(total > 0 ? current / (float) total : 0f);
        AudioVisualizerState.copyTo(waveformSamples);
        harmonyProgress.setWaveform(waveformSamples);
        elapsed.setText(formatTime(current));
        duration.setText(formatTime(total));
        playPause.setText(controller.isPlaying() ? "PAUSE" : "PLAY");
        updateActiveLyrics();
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
        if (appearanceStore != null && color == appearanceStore.getAccentColor()) {
            view.setTag("aurel-accent");
        }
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

    @Override protected void onResume() {
        super.onResume();
        if (appearanceStore != null && rootView != null) {
            appearanceStore.applyAccent(rootView);
            appearanceStore.applyWallpaper(rootView, artworkExecutor, handler);
            if (harmonyProgress != null) {
                harmonyProgress.setAccentColor(appearanceStore.getAccentColor());
            }
        }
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
        artworkExecutor.shutdownNow();
        lyricsExecutor.shutdownNow();
        favoriteRequestId++;
        databaseExecutor.execute(() -> playlistStore.close());
        databaseExecutor.shutdown();
        dismissLyrics();
        if (controller != null) controller.removeListener(playerListener);
        if (controllerFuture != null) MediaController.releaseFuture(controllerFuture);
        super.onDestroy();
    }
}

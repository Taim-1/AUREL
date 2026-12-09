package com.aurel.aurel;

import android.Manifest;
import android.content.Intent;
import android.database.ContentObserver;
import android.net.Uri;
import android.provider.MediaStore;
import android.text.InputType;
import android.content.pm.PackageManager;
import android.os.Build;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.graphics.drawable.GradientDrawable;
import android.text.Editable;
import android.text.TextWatcher;
import android.view.Gravity;
import android.view.View;
import android.widget.LinearLayout;
import android.widget.EditText;
import android.widget.ImageView;

import androidx.appcompat.app.AlertDialog;
import android.widget.ListView;
import android.widget.HorizontalScrollView;
import android.widget.ProgressBar;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.NonNull;
import androidx.appcompat.app.AppCompatActivity;
import androidx.core.app.ActivityCompat;
import androidx.core.content.ContextCompat;

import com.aurel.aurel.data.AppearanceStore;
import com.aurel.aurel.data.MusicRepository;
import com.aurel.aurel.data.MusicTrack;
import com.aurel.aurel.data.PlaylistStore;
import com.aurel.aurel.data.RecentStore;
import com.aurel.aurel.playback.PlaybackService;
import com.aurel.aurel.ui.TrackAdapter;

import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.TreeMap;
import java.util.TreeSet;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Main library screen. MediaStore work is kept off the UI thread. */
public final class MainActivity extends AppCompatActivity {
    private static final int REQUEST_AUDIO = 410;
    private static final int REQUEST_NOTIFICATIONS = 411;

    private final List<MusicTrack> tracks = new ArrayList<>();
    private final List<MusicTrack> visibleTracks = new ArrayList<>();
    private final Handler mainHandler = new Handler(Looper.getMainLooper());
    private final ExecutorService libraryExecutor = Executors.newSingleThreadExecutor();
    private boolean destroyed;
    private ContentObserver mediaObserver;
    private final Runnable delayedMediaRefresh = () -> {
        if (!destroyed && hasPermission()) loadLibrary();
    };

    private TrackAdapter adapter;
    private PlaylistStore playlistStore;
    private AppearanceStore appearanceStore;
    private RecentStore recentStore;
    private ProgressBar progress;
    private TextView status;
    private EditText searchInput;
    private int scanGeneration;
    private int playbackRequestId;
    private View rootView;
    private String artistFilter;
    private String albumFilter;
    private String albumArtistFilter;
    private boolean favoritesOnly;
    private final Set<String> favoriteUris = new HashSet<>();
    private int favoritesGeneration;

    @Override
    protected void onCreate(Bundle state) {
        super.onCreate(state);
        playlistStore = new PlaylistStore(this);
        appearanceStore = new AppearanceStore(this);
        recentStore = new RecentStore(this);

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(22), dp(28), dp(22), dp(10));
        root.setBackgroundColor(0xFF090A0C);

        LinearLayout brandRow = new LinearLayout(this);
        brandRow.setOrientation(LinearLayout.HORIZONTAL);
        brandRow.setGravity(Gravity.CENTER_VERTICAL);

        ImageView brandMark = new ImageView(this);
        brandMark.setImageResource(R.drawable.aurel_mark);
        brandRow.addView(brandMark, new LinearLayout.LayoutParams(dp(54), dp(54)));

        LinearLayout brandText = new LinearLayout(this);
        brandText.setOrientation(LinearLayout.VERTICAL);
        LinearLayout.LayoutParams brandTextParams =
                new LinearLayout.LayoutParams(-1, -2);
        brandTextParams.leftMargin = dp(10);
        brandRow.addView(brandText, brandTextParams);

        TextView brand = label("AUREL", 27, appearanceStore.getAccentColor(), true);
        brand.setLetterSpacing(0.20f);
        brandText.addView(brand);

        TextView tagline = label("FEEL THE MUSIC", 9, 0xFF8F8A80, false);
        tagline.setLetterSpacing(0.22f);
        LinearLayout.LayoutParams taglineParams =
                new LinearLayout.LayoutParams(-1, -2);
        taglineParams.topMargin = dp(2);
        brandText.addView(tagline, taglineParams);
        root.addView(brandRow);

        LinearLayout section = new LinearLayout(this);
        section.setGravity(Gravity.CENTER_VERTICAL);
        section.setOrientation(LinearLayout.HORIZONTAL);
        LinearLayout.LayoutParams sectionParams =
                new LinearLayout.LayoutParams(-1, -2);
        sectionParams.topMargin = dp(28);
        sectionParams.bottomMargin = dp(10);

        TextView heading = label("YOUR LIBRARY", 12, appearanceStore.getAccentColor(), true);
        section.addView(heading, new LinearLayout.LayoutParams(0, -2, 1));

        TextView refresh = label("REFRESH", 10, appearanceStore.getAccentColor(), true);
        refresh.setPadding(dp(12), dp(9), dp(4), dp(9));
        refresh.setOnClickListener(v -> loadLibrary());
        section.addView(refresh);

        TextView recent = label("RECENT", 10, appearanceStore.getAccentColor(), true);
        recent.setPadding(dp(12), dp(9), 0, dp(9));
        recent.setOnClickListener(v -> showRecent());
        section.addView(recent);

        TextView playlists = label("PLAYLISTS", 10, appearanceStore.getAccentColor(), true);
        playlists.setPadding(dp(14), dp(9), 0, dp(9));
        playlists.setOnClickListener(v -> showPlaylists());
        section.addView(playlists);
        root.addView(section, sectionParams);

        progress = new ProgressBar(this);
        progress.setIndeterminate(true);
        progress.setVisibility(View.GONE);
        root.addView(progress, new LinearLayout.LayoutParams(-1, dp(2)));

        status = label("Your music, ready when you are.", 12, 0xFF969188, false);
        LinearLayout.LayoutParams statusParams =
                new LinearLayout.LayoutParams(-1, -2);
        statusParams.topMargin = dp(8);
        statusParams.bottomMargin = dp(6);
        root.addView(status, statusParams);

        searchInput = new EditText(this);
        searchInput.setSingleLine(true);
        searchInput.setTextColor(0xFFF0EDE7);
        searchInput.setHintTextColor(0xFF777168);
        searchInput.setHint("Search songs, artists, albums");
        searchInput.setTextSize(13);
        searchInput.setPadding(dp(14), dp(10), dp(14), dp(10));
        searchInput.setBackgroundColor(0xFF171719);
        LinearLayout.LayoutParams searchParams =
                new LinearLayout.LayoutParams(-1, dp(46));
        searchParams.topMargin = dp(12);
        root.addView(searchInput, searchParams);

        HorizontalScrollView browseScroll = new HorizontalScrollView(this);
        browseScroll.setHorizontalScrollBarEnabled(false);
        LinearLayout browseRow = new LinearLayout(this);
        browseRow.setOrientation(LinearLayout.HORIZONTAL);
        browseRow.setPadding(0, dp(10), 0, dp(8));
        browseRow.addView(filterChip("ALL SONGS", this::showAllSongs));
        browseRow.addView(filterChip("ARTISTS", this::showArtists));
        browseRow.addView(filterChip("ALBUMS", this::showAlbums));
        browseRow.addView(filterChip("FAVORITES", this::showFavorites));
        browseScroll.addView(browseRow);
        root.addView(browseScroll, new LinearLayout.LayoutParams(-1, dp(54)));

        ListView list = new ListView(this);
        list.setDivider(null);
        list.setBackgroundColor(0xFF090A0C);
        list.setCacheColorHint(0xFF090A0C);
        adapter = new TrackAdapter(this, visibleTracks);
        list.setAdapter(adapter);
        searchInput.addTextChangedListener(new TextWatcher() {
            @Override public void beforeTextChanged(CharSequence s, int start, int count, int after) { }
            @Override public void onTextChanged(CharSequence s, int start, int before, int count) {
                filterTracks(s == null ? "" : s.toString());
            }
            @Override public void afterTextChanged(Editable s) { }
        });
        list.setOnItemClickListener((parent, view, position, id) -> {
            if (position >= 0 && position < visibleTracks.size()) play(visibleTracks.get(position));
        });
        list.setOnItemLongClickListener((parent, view, position, id) -> {
            if (position >= 0 && position < visibleTracks.size()) {
                showAddToPlaylist(visibleTracks.get(position));
                return true;
            }
            return false;
        });
        root.addView(list, new LinearLayout.LayoutParams(-1, 0, 1));

        LinearLayout footerRow = new LinearLayout(this);
        footerRow.setGravity(Gravity.CENTER_VERTICAL);
        TextView foot = label("OFFLINE MUSIC  •  CHAMPAGNE EDITION",
                9, 0xFF716D65, false);
        foot.setGravity(Gravity.CENTER_VERTICAL);
        footerRow.addView(foot, new LinearLayout.LayoutParams(0, dp(36), 1));
        TextView sources = label("SOURCES", 9, appearanceStore.getAccentColor(), true);
        sources.setPadding(dp(12), 0, 0, 0);
        sources.setOnClickListener(v -> startActivity(
                new Intent(this, StreamingServicesActivity.class)));
        footerRow.addView(sources);

        TextView settings = label("SETTINGS", 9, appearanceStore.getAccentColor(), true);
        settings.setPadding(dp(12), 0, 0, 0);
        settings.setOnClickListener(v -> startActivity(
                new Intent(this, SettingsActivity.class)));
        footerRow.addView(settings);
        root.addView(footerRow, new LinearLayout.LayoutParams(-1, dp(36)));

        rootView = root;
        setContentView(root);

        if (hasPermission()) {
            registerMediaObserver();
            requestNotificationPermission();
            loadLibrary();
        } else requestPermission();
    }

    private void loadLibrary() {
        if (destroyed) return;
        if (!hasPermission()) {
            requestPermission();
            return;
        }

        final int generation = ++scanGeneration;
        progress.setVisibility(View.VISIBLE);
        status.setText("Scanning your music…");

        libraryExecutor.execute(() -> {
            List<MusicTrack> result = new MusicRepository(this).loadMusic();
            mainHandler.post(() -> {
                if (destroyed || generation != scanGeneration) return;
                tracks.clear();
                tracks.addAll(result);
                filterTracks(searchInput == null ? "" : searchInput.getText().toString());
                progress.setVisibility(View.GONE);
                status.setText(result.isEmpty()
                        ? "No music found. Add audio files and refresh."
                        : result.size() + (result.size() == 1
                        ? " track in your library" : " tracks in your library"));
            });
        });
    }

    private void registerMediaObserver() {
        if (mediaObserver != null || destroyed || !hasPermission()) return;

        mediaObserver = new ContentObserver(mainHandler) {
            @Override
            public void onChange(boolean selfChange) {
                super.onChange(selfChange);
                mainHandler.removeCallbacks(delayedMediaRefresh);
                // MediaStore can emit several notifications for one file operation.
                mainHandler.postDelayed(delayedMediaRefresh, 1200L);
            }
        };

        try {
            getContentResolver().registerContentObserver(
                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI,
                    true,
                    mediaObserver);
        } catch (SecurityException error) {
            mediaObserver = null;
        }
    }

    private void unregisterMediaObserver() {
        if (mediaObserver == null) return;
        try {
            getContentResolver().unregisterContentObserver(mediaObserver);
        } catch (RuntimeException ignored) {
            // The provider may already have released the observer.
        }
        mediaObserver = null;
        mainHandler.removeCallbacks(delayedMediaRefresh);
    }

    private TextView filterChip(String text, Runnable action) {
        TextView chip = label(text, 10, 0xFFE0C58A, true);
        chip.setPadding(dp(14), dp(10), dp(14), dp(10));
        GradientDrawable background = new GradientDrawable();
        background.setColor(0xFF171719);
        background.setCornerRadius(dp(18));
        chip.setBackground(background);
        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(-2, dp(38));
        params.rightMargin = dp(8);
        chip.setLayoutParams(params);
        chip.setGravity(Gravity.CENTER);
        chip.setOnClickListener(v -> action.run());
        return chip;
    }

    private void showAllSongs() {
        artistFilter = null;
        albumFilter = null;
        albumArtistFilter = null;
        favoritesOnly = false;
        filterTracks(searchInput == null ? "" : searchInput.getText().toString());
        status.setText("ALL SONGS");
    }

    private void showArtists() {
        TreeSet<String> artists = new TreeSet<>(String.CASE_INSENSITIVE_ORDER);
        for (MusicTrack track : tracks) {
            if (!track.artist.isEmpty() && !"Unknown artist".equals(track.artist)) artists.add(track.artist);
        }
        if (artists.isEmpty()) {
            Toast.makeText(this, "No artist information found.", Toast.LENGTH_SHORT).show();
            return;
        }
        String[] names = artists.toArray(new String[0]);
        new AlertDialog.Builder(this)
                .setTitle("BROWSE ARTISTS")
                .setItems(names, (dialog, which) -> {
                    artistFilter = names[which];
                    albumFilter = null;
                    albumArtistFilter = null;
                    favoritesOnly = false;
                    filterTracks(searchInput.getText().toString());
                    status.setText("ARTIST  ·  " + artistFilter);
                })
                .setNegativeButton("CLOSE", null)
                .show();
    }

    private void showAlbums() {
        TreeMap<String, MusicTrack> albums = new TreeMap<>(String.CASE_INSENSITIVE_ORDER);
        for (MusicTrack track : tracks) {
            if (track.album.isEmpty() || "Unknown album".equals(track.album)) continue;
            String key = track.album + "  —  " + track.artist;
            if (!albums.containsKey(key)) albums.put(key, track);
        }
        if (albums.isEmpty()) {
            Toast.makeText(this, "No album information found.", Toast.LENGTH_SHORT).show();
            return;
        }
        String[] names = albums.keySet().toArray(new String[0]);
        List<MusicTrack> choices = new ArrayList<>(albums.values());
        new AlertDialog.Builder(this)
                .setTitle("BROWSE ALBUMS")
                .setItems(names, (dialog, which) -> {
                    MusicTrack selected = choices.get(which);
                    artistFilter = null;
                    albumFilter = selected.album;
                    albumArtistFilter = selected.artist;
                    favoritesOnly = false;
                    filterTracks(searchInput.getText().toString());
                    status.setText("ALBUM  ·  " + selected.album);
                })
                .setNegativeButton("CLOSE", null)
                .show();
    }

    private void showFavorites() {
        artistFilter = null;
        albumFilter = null;
        albumArtistFilter = null;
        favoritesOnly = true;
        loadFavorites();
    }

    /**
     * Favorite URIs are read away from the UI thread. The in-memory snapshot
     * keeps live search responsive while the Favorites view is open.
     */
    private void loadFavorites() {
        final int generation = ++favoritesGeneration;
        status.setText("Loading favorites…");

        libraryExecutor.execute(() -> {
            Set<String> loadedUris = new HashSet<>();
            boolean succeeded = true;
            try {
                // Preserve the default Favorites list without blocking the UI thread.
                ensureFavoritesPlaylist();
                for (PlaylistStore.Playlist playlist : playlistStore.getAll()) {
                    if ("Favorites".equalsIgnoreCase(playlist.name)) {
                        loadedUris.addAll(playlistStore.getTrackUris(playlist.id));
                        break;
                    }
                }
            } catch (RuntimeException error) {
                succeeded = false;
            }

            final boolean loaded = succeeded;
            mainHandler.post(() -> {
                if (destroyed || !favoritesOnly || generation != favoritesGeneration) return;
                favoriteUris.clear();
                favoriteUris.addAll(loadedUris);
                filterTracks(searchInput == null ? "" : searchInput.getText().toString());

                if (!loaded) {
                    status.setText("Could not load favorites.");
                    Toast.makeText(this, "Favorites could not be loaded. Try again.",
                            Toast.LENGTH_LONG).show();
                } else {
                    status.setText(visibleTracks.size() + " favorite tracks");
                    if (visibleTracks.isEmpty()) {
                        Toast.makeText(this,
                                "Favorites is empty. Add songs from the player or playlist menu.",
                                Toast.LENGTH_LONG).show();
                    }
                }
            });
        });
    }

    private void filterTracks(String query) {
        String needle = query == null ? "" : query.trim().toLowerCase(java.util.Locale.ROOT);

        visibleTracks.clear();
        for (MusicTrack track : tracks) {
            if (artistFilter != null && !artistFilter.equalsIgnoreCase(track.artist)) continue;
            if (albumFilter != null && (!albumFilter.equalsIgnoreCase(track.album)
                    || (albumArtistFilter != null
                    && !albumArtistFilter.equalsIgnoreCase(track.artist)))) continue;
            if (favoritesOnly && !favoriteUris.contains(track.uri.toString())) continue;

            if (needle.isEmpty() || track.title.toLowerCase(java.util.Locale.ROOT).contains(needle)
                    || track.artist.toLowerCase(java.util.Locale.ROOT).contains(needle)
                    || track.album.toLowerCase(java.util.Locale.ROOT).contains(needle)) {
                visibleTracks.add(track);
            }
        }
        if (adapter != null) adapter.notifyDataSetChanged();
    }

    private void showRecent() {
        List<MusicTrack> recentTracks = new ArrayList<>();
        for (String uri : recentStore.getRecentUris()) {
            MusicTrack track = findTrack(uri);
            if (track != null) recentTracks.add(track);
        }
        if (recentTracks.isEmpty()) {
            Toast.makeText(this, "Your listening history is empty.", Toast.LENGTH_SHORT).show();
            return;
        }
        String[] labels = new String[recentTracks.size()];
        for (int i = 0; i < recentTracks.size(); i++) {
            MusicTrack track = recentTracks.get(i);
            labels[i] = track.title + "  ·  " + track.artist;
        }
        new AlertDialog.Builder(this)
                .setTitle("RECENTLY PLAYED")
                .setItems(labels, (dialog, which) -> play(recentTracks.get(which)))
                .setNegativeButton("CLOSE", null)
                .show();
    }

    private MusicTrack findTrack(String uri) {
        for (MusicTrack track : tracks) {
            if (track.uri.toString().equals(uri)) return track;
        }
        return null;
    }

    private void showPlaylists() {
        ensureFavoritesPlaylist();
        List<PlaylistStore.Playlist> playlists = playlistStore.getAll();
        if (playlists.isEmpty()) {
            showCreatePlaylist();
            return;
        }

        String[] names = new String[playlists.size()];
        for (int i = 0; i < playlists.size(); i++) {
            PlaylistStore.Playlist playlist = playlists.get(i);
            int count = playlistStore.getTrackUris(playlist.id).size();
            names[i] = playlist.name + "  ·  " + count;
        }

        new AlertDialog.Builder(this)
                .setTitle("YOUR PLAYLISTS")
                .setItems(names, (dialog, which) -> {
                    PlaylistStore.Playlist selected = playlists.get(which);
                    new AlertDialog.Builder(this)
                            .setTitle(selected.name)
                            .setMessage(playlistStore.getTrackUris(selected.id).size()
                                    + " tracks saved on this device.")
                            .setItems(new String[]{"PLAY", "RENAME", "DELETE"}, (d, action) -> {
                                if (action == 0) {
                                    playPlaylist(selected);
                                } else if (action == 1) {
                                    renamePlaylist(selected);
                                } else {
                                    new AlertDialog.Builder(this)
                                            .setTitle("DELETE PLAYLIST")
                                            .setMessage("Delete " + selected.name
                                                    + "? Audio files on your device stay untouched.")
                                            .setPositiveButton("DELETE", (confirm, whichAction) -> {
                                                playlistStore.delete(selected.id);
                                                Toast.makeText(this, "Playlist deleted.",
                                                        Toast.LENGTH_SHORT).show();
                                            })
                                            .setNegativeButton("CANCEL", null)
                                            .show();
                                }
                            })
                            .setNegativeButton("CLOSE", null)
                            .show();
                })
                .setNeutralButton("NEW PLAYLIST", (dialog, which) -> showCreatePlaylist())
                .setNegativeButton("CLOSE", null)
                .show();
    }

    private void renamePlaylist(PlaylistStore.Playlist playlist) {
        EditText input = new EditText(this);
        input.setSingleLine(true);
        input.setText(playlist.name);
        input.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
        new AlertDialog.Builder(this)
                .setTitle("RENAME PLAYLIST")
                .setView(input)
                .setPositiveButton("SAVE", (dialog, which) -> {
                    String name = input.getText() == null ? "" : input.getText().toString();
                    boolean renamed = playlistStore.rename(playlist.id, name);
                    Toast.makeText(this, renamed ? "Playlist renamed."
                            : "That name is unavailable.", Toast.LENGTH_SHORT).show();
                })
                .setNegativeButton("CANCEL", null)
                .show();
    }

    private void showCreatePlaylist() {
        EditText input = new EditText(this);
        input.setSingleLine(true);
        input.setHint("Playlist name");
        input.setInputType(InputType.TYPE_CLASS_TEXT | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);

        new AlertDialog.Builder(this)
                .setTitle("CREATE PLAYLIST")
                .setView(input)
                .setPositiveButton("CREATE", (dialog, which) -> {
                    String name = input.getText() == null ? "" : input.getText().toString();
                    try {
                        playlistStore.create(name);
                        Toast.makeText(this, "Playlist created.", Toast.LENGTH_SHORT).show();
                    } catch (RuntimeException error) {
                        Toast.makeText(this, "That playlist name is unavailable.",
                                Toast.LENGTH_SHORT).show();
                    }
                })
                .setNegativeButton("CANCEL", null)
                .show();
    }

    private void showAddToPlaylist(MusicTrack track) {
        ensureFavoritesPlaylist();
        List<PlaylistStore.Playlist> playlists = playlistStore.getAll();
        String[] names = new String[playlists.size()];
        for (int i = 0; i < playlists.size(); i++) names[i] = playlists.get(i).name;

        new AlertDialog.Builder(this)
                .setTitle("ADD TO PLAYLIST")
                .setItems(names, (dialog, which) -> {
                    PlaylistStore.Playlist playlist = playlists.get(which);
                    boolean added = playlistStore.addTrack(playlist.id, track.uri.toString());
                    Toast.makeText(this, added ? "Added to " + playlist.name
                            : "Track is already in this playlist.", Toast.LENGTH_SHORT).show();
                })
                .setNeutralButton("NEW PLAYLIST", (dialog, which) -> showCreatePlaylist())
                .setNegativeButton("CANCEL", null)
                .show();
    }

    private void ensureFavoritesPlaylist() {
        for (PlaylistStore.Playlist playlist : playlistStore.getAll()) {
            if ("Favorites".equalsIgnoreCase(playlist.name)) return;
        }
        try {
            playlistStore.create("Favorites");
        } catch (RuntimeException ignored) {
            // Another UI action may have created it at the same time.
        }
    }

    private void play(MusicTrack track) {
        if (tracks.isEmpty()) return;
        int startIndex = tracks.indexOf(track);
        prepareAndPlayQueue(new ArrayList<>(tracks), Math.max(0, startIndex));
    }

    private void playPlaylist(PlaylistStore.Playlist playlist) {
        List<String> savedUris = playlistStore.getTrackUris(playlist.id);
        List<MusicTrack> queue = new ArrayList<>();

        for (String savedUri : savedUris) {
            MusicTrack track = findTrack(savedUri);
            if (track != null) queue.add(track);
        }

        if (queue.isEmpty()) {
            Toast.makeText(this, "No available tracks in this playlist. Refresh your library.",
                    Toast.LENGTH_LONG).show();
            return;
        }
        prepareAndPlayQueue(queue, 0);
    }

    private void prepareAndPlayQueue(List<MusicTrack> tracksToPlay, int requestedIndex) {
        if (tracksToPlay == null || tracksToPlay.isEmpty()) return;

        ArrayList<MusicTrack> snapshot = new ArrayList<>(tracksToPlay);
        int startIndex = Math.max(0, Math.min(requestedIndex, snapshot.size() - 1));
        MusicTrack first = snapshot.get(startIndex);
        recentStore.record(first.uri.toString());

        ArrayList<PlaylistStore.QueueItem> queueItems = new ArrayList<>(snapshot.size());
        for (MusicTrack track : snapshot) {
            Uri artworkUri = track.getArtworkUri();
            queueItems.add(new PlaylistStore.QueueItem(
                    track.uri.toString(), track.title, track.artist, track.album,
                    artworkUri == null ? "" : artworkUri.toString()));
        }

        final int requestId = ++playbackRequestId;
        libraryExecutor.execute(() -> {
            boolean saved = true;
            try {
                playlistStore.replacePlaybackQueue(queueItems);
            } catch (RuntimeException error) {
                saved = false;
            }
            final boolean queueSaved = saved;
            mainHandler.post(() -> {
                if (destroyed || requestId != playbackRequestId) return;
                if (!queueSaved) {
                    Toast.makeText(this, "Could not prepare the playback queue.",
                            Toast.LENGTH_SHORT).show();
                    return;
                }
                Intent service = new Intent(this, PlaybackService.class);
                service.setAction(PlaybackService.ACTION_PLAY_QUEUE);
                service.putExtra(PlaybackService.EXTRA_START_INDEX, startIndex);
                launchPlayer(service);
            });
        });
    }

    private void launchPlayer(Intent service) {
        try {
            ContextCompat.startForegroundService(this, service);
            startActivity(new Intent(this, PlayerActivity.class));
        } catch (RuntimeException error) {
            Toast.makeText(this, "Unable to start playback.", Toast.LENGTH_SHORT).show();
        }
    }

    private String audioPermission() {
        return Build.VERSION.SDK_INT >= 33
                ? Manifest.permission.READ_MEDIA_AUDIO
                : Manifest.permission.READ_EXTERNAL_STORAGE;
    }

    private boolean hasPermission() {
        return ContextCompat.checkSelfPermission(this, audioPermission())
                == PackageManager.PERMISSION_GRANTED;
    }

    private void requestNotificationPermission() {
        if (Build.VERSION.SDK_INT >= 33
                && ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                != PackageManager.PERMISSION_GRANTED) {
            ActivityCompat.requestPermissions(this,
                    new String[]{Manifest.permission.POST_NOTIFICATIONS}, REQUEST_NOTIFICATIONS);
        }
    }

    private void requestPermission() {
        ActivityCompat.requestPermissions(this,
                new String[]{audioPermission()}, REQUEST_AUDIO);
    }

    @Override
    public void onRequestPermissionsResult(int requestCode,
            @NonNull String[] permissions, @NonNull int[] grantResults) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults);
        if (requestCode == REQUEST_NOTIFICATIONS) return;
        if (requestCode != REQUEST_AUDIO) return;

        if (grantResults.length > 0
                && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
            registerMediaObserver();
            requestNotificationPermission();
            loadLibrary();
        } else {
            status.setText("Allow music access to scan your local library.");
            Toast.makeText(this, "Music access was not granted.",
                    Toast.LENGTH_LONG).show();
        }
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (hasPermission()) registerMediaObserver();
        if (appearanceStore != null && rootView != null) {
            appearanceStore.applyAccent(rootView);
            appearanceStore.applyWallpaper(rootView, libraryExecutor, mainHandler);
        }
        // Refresh when returning from the player after a Favorites change.
        if (favoritesOnly && !destroyed) loadFavorites();
    }

    @Override
    protected void onDestroy() {
        destroyed = true;
        scanGeneration++;
        playbackRequestId++;
        unregisterMediaObserver();
        if (adapter != null) adapter.close();
        // Serialize database closure after any queued local-library work.
        if (playlistStore != null) {
            libraryExecutor.execute(() -> playlistStore.close());
        }
        libraryExecutor.shutdown();
        mainHandler.removeCallbacksAndMessages(null);
        super.onDestroy();
    }

    private TextView label(String value, float size, int color, boolean bold) {
        TextView view = new TextView(this);
        view.setText(value);
        view.setTextSize(size);
        view.setTextColor(color);
        if (bold) view.setTypeface(android.graphics.Typeface.DEFAULT,
                android.graphics.Typeface.BOLD);
        if (appearanceStore != null && color == appearanceStore.getAccentColor()) {
            view.setTag("aurel-accent");
        }
        return view;
    }

    private int dp(float value) {
        return (int) (value * getResources().getDisplayMetrics().density + 0.5f);
    }
}

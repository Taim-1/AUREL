package com.aurel.aurel;

import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.text.InputFilter;
import android.text.InputType;
import android.view.Gravity;
import android.view.inputmethod.EditorInfo;
import android.widget.EditText;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.Nullable;
import androidx.appcompat.app.AlertDialog;
import androidx.appcompat.app.AppCompatActivity;

import com.aurel.aurel.data.AppearanceStore;
import com.aurel.aurel.services.StreamingLinks;

import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/**
 * Optional handoff to official streaming-service apps and websites.
 * Provider playback remains outside AUREL and is never mixed into local playback.
 */
public final class StreamingServicesActivity extends AppCompatActivity {
    public static final String EXTRA_INITIAL_QUERY =
            "com.aurel.aurel.extra.INITIAL_QUERY";

    private EditText searchInput;
    private int accentColor;
    private AppearanceStore appearance;
    private final Handler mainHandler = new Handler(Looper.getMainLooper());
    private final ExecutorService wallpaperExecutor = Executors.newSingleThreadExecutor();
    private LinearLayout rootView;
    private boolean destroyed;

    @Override
    protected void onCreate(@Nullable Bundle state) {
        super.onCreate(state);

        appearance = new AppearanceStore(this);
        accentColor = appearance.getAccentColor();

        ScrollView scroll = new ScrollView(this);
        scroll.setFillViewport(true);
        scroll.setBackgroundColor(0xFF090A0C);

        LinearLayout root = new LinearLayout(this);
        rootView = root;
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(24), dp(24), dp(24), dp(28));

        TextView back = label("BACK", 10, accentColor, true);
        back.setGravity(Gravity.CENTER_VERTICAL);
        back.setOnClickListener(v -> finish());
        root.addView(back, new LinearLayout.LayoutParams(-1, dp(36)));

        LinearLayout brandRow = new LinearLayout(this);
        brandRow.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout.LayoutParams brandParams =
                new LinearLayout.LayoutParams(-1, -2);
        brandParams.topMargin = dp(18);

        ImageView mark = new ImageView(this);
        mark.setImageResource(R.drawable.aurel_mark);
        mark.setContentDescription("AUREL");
        brandRow.addView(mark, new LinearLayout.LayoutParams(dp(42), dp(42)));

        TextView brand = label("AUREL", 16, accentColor, true);
        brand.setLetterSpacing(0.20f);
        LinearLayout.LayoutParams brandTextParams =
                new LinearLayout.LayoutParams(-2, -2);
        brandTextParams.leftMargin = dp(10);
        brandRow.addView(brand, brandTextParams);
        root.addView(brandRow, brandParams);

        TextView heading = label("MUSIC SOURCES", 22, 0xFFF1EEE8, true);
        LinearLayout.LayoutParams headingParams =
                new LinearLayout.LayoutParams(-1, -2);
        headingParams.topMargin = dp(24);
        root.addView(heading, headingParams);

        TextView intro = label(
                "Search music on the services you already use. Leave the field empty to open a service home page.",
                12, 0xFF969188, false);
        intro.setLineSpacing(dp(3), 1.0f);
        LinearLayout.LayoutParams introParams =
                new LinearLayout.LayoutParams(-1, -2);
        introParams.topMargin = dp(8);
        root.addView(intro, introParams);

        searchInput = new EditText(this);
        searchInput.setSingleLine(true);
        searchInput.setTextSize(14);
        searchInput.setTextColor(0xFFF0EDE7);
        searchInput.setHintTextColor(0xFF777168);
        searchInput.setHint("Search a song, artist, mix or playlist");
        searchInput.setInputType(InputType.TYPE_CLASS_TEXT
                | InputType.TYPE_TEXT_FLAG_CAP_SENTENCES);
        searchInput.setImeOptions(EditorInfo.IME_ACTION_SEARCH);
        searchInput.setFilters(new InputFilter[] { new InputFilter.LengthFilter(120) });
        String initialQuery = getIntent().getStringExtra(EXTRA_INITIAL_QUERY);
        if (initialQuery != null && !initialQuery.trim().isEmpty()) {
            searchInput.setText(initialQuery);
            searchInput.setSelection(searchInput.length());
        }
        searchInput.setPadding(dp(14), dp(10), dp(14), dp(10));
        searchInput.setBackground(background(0xFF171719, 0xFF302B24));
        LinearLayout.LayoutParams inputParams =
                new LinearLayout.LayoutParams(-1, dp(50));
        inputParams.topMargin = dp(18);
        inputParams.bottomMargin = dp(18);
        root.addView(searchInput, inputParams);

        root.addView(serviceCard(
                "SPOTIFY",
                "Find tracks, albums, artists and playlists. Playback opens in Spotify or its official website.",
                "SEARCH SPOTIFY",
                this::openSpotify));

        root.addView(serviceCard(
                "SOUNDCLOUD",
                "Explore music, mixes and independent artists. Playback opens in SoundCloud or its official website.",
                "SEARCH SOUNDCLOUD",
                this::openSoundCloud));

        TextView privacyNote = label(
                "AUREL stays a local-first player. These links hand you to the official service; AUREL does not download, store, proxy or combine their audio with your phone library. Your local playlists and offline playback remain separate. No AUREL account is needed.",
                11, 0xFF8A857C, false);
        privacyNote.setLineSpacing(dp(3), 1.0f);
        LinearLayout.LayoutParams noteParams =
                new LinearLayout.LayoutParams(-1, -2);
        noteParams.topMargin = dp(18);
        root.addView(privacyNote, noteParams);

        TextView accountNote = label(
                "Any service sign-in or permission request is handled by that service, not stored by AUREL.",
                10, 0xFF716D65, false);
        accountNote.setLineSpacing(dp(2), 1.0f);
        LinearLayout.LayoutParams accountParams =
                new LinearLayout.LayoutParams(-1, -2);
        accountParams.topMargin = dp(10);
        root.addView(accountNote, accountParams);

        scroll.addView(root);
        setContentView(scroll);
        appearance.applyAccent(root);
        appearance.applyWallpaper(root, wallpaperExecutor, mainHandler);

        searchInput.setOnEditorActionListener((view, actionId, event) -> {
            if (actionId == EditorInfo.IME_ACTION_SEARCH) {
                new AlertDialog.Builder(this)
                        .setTitle("SEARCH MUSIC ON")
                        .setItems(new String[] { "SPOTIFY", "SOUNDCLOUD" },
                                (dialog, selected) -> {
                                    if (selected == 0) openSpotify();
                                    else if (selected == 1) openSoundCloud();
                                })
                        .setNegativeButton("CANCEL", null)
                        .show();
                return true;
            }
            return false;
        });
    }

    @Override
    protected void onResume() {
        super.onResume();
        if (!destroyed && appearance != null && rootView != null) {
            appearance.applyAccent(rootView);
            appearance.applyWallpaper(rootView, wallpaperExecutor, mainHandler);
        }
    }

    @Override
    protected void onDestroy() {
        destroyed = true;
        wallpaperExecutor.shutdownNow();
        mainHandler.removeCallbacksAndMessages(null);
        super.onDestroy();
    }

    private LinearLayout serviceCard(String name, String description,
                                     String actionLabel, Runnable action) {
        LinearLayout card = new LinearLayout(this);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setPadding(dp(16), dp(15), dp(16), dp(15));
        card.setBackground(background(0xFF171719, 0xFF252321));

        TextView title = label(name, 13, accentColor, true);
        title.setLetterSpacing(0.13f);
        card.addView(title);

        TextView detail = label(description, 11, 0xFFAAA49A, false);
        detail.setLineSpacing(dp(2), 1.0f);
        LinearLayout.LayoutParams detailParams =
                new LinearLayout.LayoutParams(-1, -2);
        detailParams.topMargin = dp(7);
        card.addView(detail, detailParams);

        TextView actionView = label(actionLabel, 10, accentColor, true);
        actionView.setGravity(Gravity.CENTER);
        actionView.setPadding(dp(14), dp(11), dp(14), dp(11));
        actionView.setBackground(background(0xFF202022, accentColor));
        actionView.setFocusable(true);
        actionView.setClickable(true);
        actionView.setOnClickListener(v -> action.run());
        LinearLayout.LayoutParams actionParams =
                new LinearLayout.LayoutParams(-1, dp(42));
        actionParams.topMargin = dp(14);
        card.addView(actionView, actionParams);

        LinearLayout.LayoutParams cardParams =
                new LinearLayout.LayoutParams(-1, -2);
        cardParams.bottomMargin = dp(12);
        card.setLayoutParams(cardParams);
        return card;
    }

    private void openSpotify() {
        openExternal(StreamingLinks.spotifySearchUrl(currentQuery()));
    }

    private void openSoundCloud() {
        openExternal(StreamingLinks.soundCloudSearchUrl(currentQuery()));
    }

    private String currentQuery() {
        return searchInput == null || searchInput.getText() == null
                ? "" : searchInput.getText().toString();
    }

    private void openExternal(String url) {
        Intent request = new Intent(Intent.ACTION_VIEW, Uri.parse(url));
        try {
            startActivity(request);
        } catch (ActivityNotFoundException error) {
            Toast.makeText(this, "No app or browser can open this service.",
                    Toast.LENGTH_LONG).show();
        }
    }

    private GradientDrawable background(int fill, int stroke) {
        GradientDrawable shape = new GradientDrawable();
        shape.setColor(fill);
        shape.setCornerRadius(dp(14));
        shape.setStroke(dp(1), stroke);
        return shape;
    }

    private TextView label(String value, float size, int color, boolean bold) {
        TextView view = new TextView(this);
        view.setText(value);
        view.setTextSize(size);
        view.setTextColor(color);
        if (bold) {
            view.setTypeface(android.graphics.Typeface.DEFAULT,
                    android.graphics.Typeface.BOLD);
        }
        return view;
    }

    private int dp(float value) {
        return (int) (value * getResources().getDisplayMetrics().density + 0.5f);
    }
}

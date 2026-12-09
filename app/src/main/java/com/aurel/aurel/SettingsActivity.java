package com.aurel.aurel;

import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import android.os.Handler;
import android.os.Looper;
import android.view.Gravity;
import android.widget.LinearLayout;
import android.widget.ScrollView;
import android.widget.TextView;
import android.widget.Toast;

import androidx.annotation.Nullable;
import androidx.appcompat.app.AppCompatActivity;

import com.aurel.aurel.data.AppearanceStore;

import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;

/** Local-only appearance preferences. */
public final class SettingsActivity extends AppCompatActivity {
    private static final int REQUEST_WALLPAPER = 830;

    private final ExecutorService io = Executors.newSingleThreadExecutor();
    private final Handler main = new Handler(Looper.getMainLooper());
    private AppearanceStore appearance;
    private boolean destroyed;

    @Override protected void onCreate(@Nullable Bundle state) {
        super.onCreate(state);
        appearance = new AppearanceStore(this);

        LinearLayout root = new LinearLayout(this);
        root.setOrientation(LinearLayout.VERTICAL);
        root.setPadding(dp(24), dp(28), dp(24), dp(24));
        root.setBackgroundColor(0xFF090A0C);

        TextView back = label("BACK", 10, appearance.getAccentColor(), true);
        back.setOnClickListener(v -> finish());
        root.addView(back, new LinearLayout.LayoutParams(-1, dp(36)));

        TextView heading = label("APPEARANCE", 22, 0xFFF1EEE8, true);
        heading.setGravity(Gravity.CENTER_VERTICAL);
        LinearLayout.LayoutParams titleParams = new LinearLayout.LayoutParams(-1, dp(54));
        titleParams.topMargin = dp(18);
        root.addView(heading, titleParams);

        TextView subheading = label("Keep the AUREL identity. Adjust the accent or choose a personal background.",
                12, 0xFF969188, false);
        root.addView(subheading);

        TextView paletteTitle = label("ACCENT FINISH", 10,
                appearance.getAccentColor(), true);
        LinearLayout.LayoutParams sectionParams = new LinearLayout.LayoutParams(-1, dp(42));
        sectionParams.topMargin = dp(24);
        root.addView(paletteTitle, sectionParams);

        root.addView(option("CHAMPAGNE GOLD", "Original AUREL finish",
                AppearanceStore.CHAMPAGNE, () -> chooseAccent(AppearanceStore.CHAMPAGNE)));
        root.addView(option("SOFT SILVER", "Cool metallic highlight",
                AppearanceStore.SILVER, () -> chooseAccent(AppearanceStore.SILVER)));
        root.addView(option("WARM BRONZE", "Muted copper-gold highlight",
                AppearanceStore.BRONZE, () -> chooseAccent(AppearanceStore.BRONZE)));

        TextView backgroundTitle = label("BACKGROUND", 10,
                appearance.getAccentColor(), true);
        LinearLayout.LayoutParams bgParams = new LinearLayout.LayoutParams(-1, dp(42));
        bgParams.topMargin = dp(26);
        root.addView(backgroundTitle, bgParams);
        root.addView(option("CHOOSE PHOTO", "Use a picture stored on this device",
                appearance.getAccentColor(), this::chooseWallpaper));
        root.addView(option("RESET BACKGROUND", "Return to the original charcoal surface",
                0xFF969188, this::resetWallpaper));

        TextView servicesTitle = label("MUSIC SERVICES", 10,
                appearance.getAccentColor(), true);
        LinearLayout.LayoutParams servicesParams =
                new LinearLayout.LayoutParams(-1, dp(42));
        servicesParams.topMargin = dp(26);
        root.addView(servicesTitle, servicesParams);
        root.addView(option("EXPLORE SPOTIFY & SOUNDCLOUD",
                "Search music in the official service apps or websites.",
                appearance.getAccentColor(), () -> startActivity(
                        new Intent(this, StreamingServicesActivity.class))));

        TextView note = label("Your image and appearance settings stay on this device.",
                11, 0xFF777168, false);
        LinearLayout.LayoutParams noteParams = new LinearLayout.LayoutParams(-1, -2);
        noteParams.topMargin = dp(20);
        root.addView(note, noteParams);

        ScrollView scroll = new ScrollView(this);
        scroll.addView(root);
        setContentView(scroll);
        appearance.applyAccent(root);
        appearance.applyWallpaper(root, io, main);
    }

    private LinearLayout option(String title, String subtitle, int color, Runnable action) {
        LinearLayout card = new LinearLayout(this);
        card.setOrientation(LinearLayout.VERTICAL);
        card.setPadding(dp(16), dp(12), dp(16), dp(12));
        card.setBackgroundColor(0xFF171719);

        TextView primary = label(title, 12, color, true);
        card.addView(primary);
        TextView secondary = label(subtitle, 10, 0xFF969188, false);
        LinearLayout.LayoutParams secondaryParams =
                new LinearLayout.LayoutParams(-1, -2);
        secondaryParams.topMargin = dp(4);
        card.addView(secondary, secondaryParams);

        LinearLayout.LayoutParams params = new LinearLayout.LayoutParams(-1, -2);
        params.bottomMargin = dp(8);
        card.setLayoutParams(params);
        card.setOnClickListener(v -> action.run());
        return card;
    }

    private void chooseAccent(int color) {
        appearance.setAccentColor(color);
        Toast.makeText(this, "Accent updated.", Toast.LENGTH_SHORT).show();
        finish();
    }

    private void chooseWallpaper() {
        Intent request = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        request.addCategory(Intent.CATEGORY_OPENABLE);
        request.setType("image/*");
        request.putExtra(Intent.EXTRA_TITLE, "Choose an AUREL background");
        try {
            startActivityForResult(request, REQUEST_WALLPAPER);
        } catch (android.content.ActivityNotFoundException error) {
            Toast.makeText(this, "No image picker is available.", Toast.LENGTH_LONG).show();
        }
    }

    private void resetWallpaper() {
        appearance.clearWallpaper();
        Toast.makeText(this, "Original AUREL background restored.", Toast.LENGTH_SHORT).show();
        finish();
    }

    @Override protected void onActivityResult(int requestCode, int resultCode,
                                               @Nullable Intent data) {
        super.onActivityResult(requestCode, resultCode, data);
        if (requestCode != REQUEST_WALLPAPER || resultCode != RESULT_OK
                || data == null || data.getData() == null) return;

        Uri uri = data.getData();
        try {
            int readFlag = data.getFlags() & Intent.FLAG_GRANT_READ_URI_PERMISSION;
            getContentResolver().takePersistableUriPermission(uri, readFlag);
        } catch (SecurityException ignored) {
            // Some document providers grant only temporary access.
        }

        io.execute(() -> {
            boolean saved = appearance.setWallpaper(uri);
            main.post(() -> {
                if (destroyed) return;
                Toast.makeText(this, saved ? "Background saved on this device."
                        : "Could not read that image.", Toast.LENGTH_LONG).show();
                if (saved) finish();
            });
        });
    }

    private TextView label(String value, float size, int color, boolean bold) {
        TextView view = new TextView(this);
        view.setText(value);
        view.setTextSize(size);
        view.setTextColor(color);
        if (bold) view.setTypeface(android.graphics.Typeface.DEFAULT,
                android.graphics.Typeface.BOLD);
        return view;
    }

    private int dp(float value) {
        return (int) (value * getResources().getDisplayMetrics().density + 0.5f);
    }

    @Override protected void onDestroy() {
        destroyed = true;
        io.shutdownNow();
        main.removeCallbacksAndMessages(null);
        super.onDestroy();
    }
}

package com.aurel.aurel.data;

import android.content.Context;
import android.content.SharedPreferences;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Canvas;
import android.graphics.Color;
import android.graphics.Paint;
import android.graphics.PixelFormat;
import android.graphics.Rect;
import android.graphics.RectF;
import android.graphics.drawable.ColorDrawable;
import android.graphics.drawable.Drawable;
import android.graphics.drawable.LayerDrawable;
import android.net.Uri;
import android.os.Handler;
import android.view.View;
import android.view.ViewGroup;
import android.widget.TextView;

import java.io.InputStream;
import java.util.concurrent.Executor;

/** Persists local accent and wallpaper preferences without using a network service. */
public final class AppearanceStore {
    public static final int CHAMPAGNE = 0xFFD9BC82;
    public static final int SILVER = 0xFFD1D7E0;
    public static final int BRONZE = 0xFFC99B72;

    private static final String PREFS = "aurel_appearance_v1";
    private static final String KEY_ACCENT = "accent";
    private static final String KEY_WALLPAPER = "wallpaper_uri";

    private final Context context;
    private final SharedPreferences preferences;

    public AppearanceStore(Context context) {
        this.context = context.getApplicationContext();
        preferences = this.context.getSharedPreferences(PREFS, Context.MODE_PRIVATE);
    }

    public int getAccentColor() {
        return preferences.getInt(KEY_ACCENT, CHAMPAGNE);
    }

    public void setAccentColor(int color) {
        preferences.edit().putInt(KEY_ACCENT, color).apply();
    }

    public Uri getWallpaperUri() {
        String raw = preferences.getString(KEY_WALLPAPER, null);
        if (raw == null || raw.trim().isEmpty()) return null;
        try {
            return Uri.parse(raw);
        } catch (RuntimeException ignored) {
            return null;
        }
    }

    /** Decodes a small sample, stores the document URI and derives a readable accent. */
    public boolean setWallpaper(Uri uri) {
        if (uri == null) return false;
        Bitmap sample = decode(uri, 256);
        if (sample == null) return false;
        int accent = deriveAccent(sample);
        sample.recycle();
        preferences.edit()
                .putString(KEY_WALLPAPER, uri.toString())
                .putInt(KEY_ACCENT, accent)
                .apply();
        return true;
    }

    public void clearWallpaper() {
        preferences.edit()
                .remove(KEY_WALLPAPER)
                .putInt(KEY_ACCENT, CHAMPAGNE)
                .apply();
    }

    public void applyWallpaper(View target, Executor executor, Handler handler) {
        if (target == null) return;
        Uri uri = getWallpaperUri();
        if (uri == null) {
            releaseWallpaper(target.getBackground());
            target.setBackgroundColor(0xFF090A0C);
            return;
        }
        if (executor == null || handler == null) return;

        executor.execute(() -> {
            Bitmap bitmap = decode(uri, 1440);
            if (bitmap == null) return;
            handler.post(() -> {
                if (target.getWindowToken() == null) {
                    bitmap.recycle();
                    return;
                }
                Drawable image = new CoverDrawable(bitmap, 88);
                Drawable shade = new ColorDrawable(0xB8090A0C);
                releaseWallpaper(target.getBackground());
                target.setBackground(new LayerDrawable(new Drawable[]{image, shade}));
            });
        });
    }

    private static void releaseWallpaper(Drawable background) {
        if (!(background instanceof LayerDrawable)) return;
        LayerDrawable layers = (LayerDrawable) background;
        if (layers.getNumberOfLayers() < 1) return;
        Drawable first = layers.getDrawable(0);
        if (first instanceof CoverDrawable) {
            ((CoverDrawable) first).release();
        }
    }

    public void applyAccent(View root) {
        if (root == null) return;
        applyAccentRecursive(root, getAccentColor());
    }

    private static void applyAccentRecursive(View view, int accent) {
        if ("aurel-accent".equals(view.getTag()) && view instanceof TextView) {
            ((TextView) view).setTextColor(accent);
        }
        if (view instanceof ViewGroup) {
            ViewGroup group = (ViewGroup) view;
            for (int i = 0; i < group.getChildCount(); i++) {
                applyAccentRecursive(group.getChildAt(i), accent);
            }
        }
    }

    private Bitmap decode(Uri uri, int targetSize) {
        try {
            BitmapFactory.Options bounds = new BitmapFactory.Options();
            bounds.inJustDecodeBounds = true;
            try (InputStream stream = context.getContentResolver().openInputStream(uri)) {
                if (stream == null) return null;
                BitmapFactory.decodeStream(stream, null, bounds);
            }
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null;

            int sample = 1;
            while (bounds.outWidth / sample > targetSize
                    || bounds.outHeight / sample > targetSize) {
                sample *= 2;
            }
            BitmapFactory.Options options = new BitmapFactory.Options();
            options.inSampleSize = sample;
            options.inPreferredConfig = Bitmap.Config.RGB_565;
            try (InputStream stream = context.getContentResolver().openInputStream(uri)) {
                return stream == null ? null : BitmapFactory.decodeStream(stream, null, options);
            }
        } catch (Exception ignored) {
            return null;
        }
    }

    private static int deriveAccent(Bitmap bitmap) {
        long red = 0L;
        long green = 0L;
        long blue = 0L;
        long count = 0L;
        int step = Math.max(1, Math.max(bitmap.getWidth(), bitmap.getHeight()) / 48);
        for (int y = 0; y < bitmap.getHeight(); y += step) {
            for (int x = 0; x < bitmap.getWidth(); x += step) {
                int pixel = bitmap.getPixel(x, y);
                red += Color.red(pixel);
                green += Color.green(pixel);
                blue += Color.blue(pixel);
                count++;
            }
        }
        if (count == 0L) return CHAMPAGNE;

        float[] hsv = new float[3];
        Color.RGBToHSV((int) (red / count), (int) (green / count),
                (int) (blue / count), hsv);
        hsv[1] = Math.max(0.28f, Math.min(0.68f, hsv[1]));
        hsv[2] = 0.88f;
        return Color.HSVToColor(hsv);
    }

    /** Crops the image to cover the view, retaining aspect ratio. */
    private static final class CoverDrawable extends Drawable {
        private final Bitmap bitmap;
        private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG | Paint.FILTER_BITMAP_FLAG);
        private final Rect source = new Rect();
        private final RectF destination = new RectF();

        CoverDrawable(Bitmap bitmap, int alpha) {
            this.bitmap = bitmap;
            paint.setAlpha(alpha);
        }

        @Override public void draw(Canvas canvas) {
            Rect bounds = getBounds();
            if (bounds.isEmpty() || bitmap.isRecycled()) return;
            float scale = Math.max(bounds.width() / (float) bitmap.getWidth(),
                    bounds.height() / (float) bitmap.getHeight());
            float width = bounds.width() / scale;
            float height = bounds.height() / scale;
            int left = Math.max(0, (int) ((bitmap.getWidth() - width) / 2f));
            int top = Math.max(0, (int) ((bitmap.getHeight() - height) / 2f));
            source.set(left, top, Math.min(bitmap.getWidth(), left + (int) width),
                    Math.min(bitmap.getHeight(), top + (int) height));
            destination.set(bounds);
            canvas.drawBitmap(bitmap, source, destination, paint);
        }

        void release() {
            if (!bitmap.isRecycled()) bitmap.recycle();
        }

        @Override public void setAlpha(int alpha) { paint.setAlpha(alpha); }
        @Override public void setColorFilter(android.graphics.ColorFilter filter) {
            paint.setColorFilter(filter);
        }
        @Override public int getOpacity() { return PixelFormat.TRANSLUCENT; }
    }
}

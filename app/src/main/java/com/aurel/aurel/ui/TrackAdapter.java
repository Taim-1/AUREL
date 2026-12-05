package com.aurel.aurel.ui;

import android.content.ContentResolver;
import android.content.Context;
import android.graphics.Bitmap;
import android.graphics.BitmapFactory;
import android.graphics.Typeface;
import android.graphics.drawable.GradientDrawable;
import android.net.Uri;
import android.os.Handler;
import android.os.Looper;
import android.util.LruCache;
import android.view.Gravity;
import android.view.View;
import android.view.ViewGroup;
import android.widget.BaseAdapter;
import android.widget.FrameLayout;
import android.widget.ImageView;
import android.widget.LinearLayout;
import android.widget.TextView;

import com.aurel.aurel.data.MusicTrack;

import java.io.InputStream;
import java.util.List;
import java.util.Locale;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;

/** Recycled local music rows with asynchronous, memory-cached album artwork. */
public final class TrackAdapter extends BaseAdapter {
    private final Context context;
    private final ContentResolver resolver;
    private final List<MusicTrack> tracks;
    private final Handler mainHandler = new Handler(Looper.getMainLooper());
    private final ExecutorService artworkExecutor = Executors.newSingleThreadExecutor();
    private final ConcurrentHashMap<String, Boolean> pending = new ConcurrentHashMap<>();
    private final LruCache<String, Bitmap> artworkCache;
    private final LruCache<String, Boolean> missingArtwork = new LruCache<>(128);
    private volatile boolean closed;

    public TrackAdapter(Context context, List<MusicTrack> tracks) {
        this.context = context.getApplicationContext();
        this.resolver = this.context.getContentResolver();
        this.tracks = tracks;

        int cacheBytes = (int) Math.max(2L * 1024L * 1024L,
                Runtime.getRuntime().maxMemory() / 10L);
        artworkCache = new LruCache<String, Bitmap>(cacheBytes) {
            @Override
            protected int sizeOf(String key, Bitmap value) {
                return value.getAllocationByteCount();
            }
        };
    }

    @Override public int getCount() {
        return tracks.size();
    }

    @Override public MusicTrack getItem(int position) {
        return tracks.get(position);
    }

    @Override public long getItemId(int position) {
        return getItem(position).id;
    }

    @Override public boolean hasStableIds() {
        return true;
    }

    @Override public View getView(int position, View recycled, ViewGroup parent) {
        RowHolder holder;
        LinearLayout row;

        if (recycled instanceof LinearLayout && recycled.getTag() instanceof RowHolder) {
            row = (LinearLayout) recycled;
            holder = (RowHolder) row.getTag();
        } else {
            row = new LinearLayout(context);
            row.setOrientation(LinearLayout.HORIZONTAL);
            row.setGravity(Gravity.CENTER_VERTICAL);
            row.setPadding(dp(12), dp(8), dp(12), dp(8));

            FrameLayout artworkFrame = new FrameLayout(context);
            GradientDrawable artworkBackground = roundedBackground(0xFF1B1A18);
            artworkFrame.setBackground(artworkBackground);
            artworkFrame.setClipToOutline(true);

            TextView placeholder = new TextView(context);
            placeholder.setText("A");
            placeholder.setTextColor(0xFFD9BC82);
            placeholder.setTextSize(20);
            placeholder.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
            placeholder.setGravity(Gravity.CENTER);
            artworkFrame.addView(placeholder,
                    new FrameLayout.LayoutParams(-1, -1));

            ImageView image = new ImageView(context);
            image.setScaleType(ImageView.ScaleType.CENTER_CROP);
            image.setBackground(roundedBackground(0xFF1B1A18));
            image.setClipToOutline(true);
            artworkFrame.addView(image, new FrameLayout.LayoutParams(-1, -1));

            row.addView(artworkFrame, new LinearLayout.LayoutParams(dp(54), dp(54)));

            LinearLayout textColumn = new LinearLayout(context);
            textColumn.setOrientation(LinearLayout.VERTICAL);
            textColumn.setGravity(Gravity.CENTER_VERTICAL);
            LinearLayout.LayoutParams columnParams =
                    new LinearLayout.LayoutParams(0, -2, 1f);
            columnParams.leftMargin = dp(13);
            row.addView(textColumn, columnParams);

            TextView title = new TextView(context);
            title.setTextColor(0xFFF0EDE7);
            title.setTextSize(14);
            title.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
            title.setMaxLines(1);
            textColumn.addView(title, new LinearLayout.LayoutParams(-1, -2));

            TextView metadata = new TextView(context);
            metadata.setTextColor(0xFF969188);
            metadata.setTextSize(10);
            metadata.setMaxLines(1);
            LinearLayout.LayoutParams metadataParams =
                    new LinearLayout.LayoutParams(-1, -2);
            metadataParams.topMargin = dp(5);
            textColumn.addView(metadata, metadataParams);

            holder = new RowHolder(title, metadata, image, placeholder);
            row.setTag(holder);
        }

        MusicTrack track = getItem(position);
        holder.title.setText(track.title);

        long seconds = TimeUnit.MILLISECONDS.toSeconds(track.durationMs);
        String duration = String.format(Locale.ROOT, "%d:%02d",
                seconds / 60, seconds % 60);
        holder.metadata.setText(track.artist + "  •  "
                + track.album + "  •  " + duration);

        bindArtwork(holder, track.getArtworkUri());
        return row;
    }

    private void bindArtwork(RowHolder holder, Uri uri) {
        if (uri == null) {
            holder.artworkImage.setTag(null);
            holder.artworkImage.setImageDrawable(null);
            holder.artworkImage.setVisibility(View.GONE);
            holder.artworkPlaceholder.setVisibility(View.VISIBLE);
            return;
        }

        String key = uri.toString();
        holder.artworkImage.setTag(key);
        Bitmap cached = artworkCache.get(key);
        if (cached != null && !cached.isRecycled()) {
            holder.artworkImage.setImageBitmap(cached);
            holder.artworkImage.setVisibility(View.VISIBLE);
            holder.artworkPlaceholder.setVisibility(View.GONE);
            return;
        }

        holder.artworkImage.setImageDrawable(null);
        holder.artworkImage.setVisibility(View.GONE);
        holder.artworkPlaceholder.setVisibility(View.VISIBLE);

        if (closed || missingArtwork.get(key) != null
                || pending.putIfAbsent(key, Boolean.TRUE) != null) return;

        artworkExecutor.execute(() -> {
            Bitmap decoded = decodeArtwork(uri);
            if (decoded != null && !closed) {
                artworkCache.put(key, decoded);
            } else if (decoded == null && !closed) {
                missingArtwork.put(key, Boolean.TRUE);
            }
            pending.remove(key);

            if (decoded == null || closed) return;
            mainHandler.post(() -> {
                if (closed || !key.equals(holder.artworkImage.getTag())) return;
                holder.artworkImage.setImageBitmap(decoded);
                holder.artworkImage.setVisibility(View.VISIBLE);
                holder.artworkPlaceholder.setVisibility(View.GONE);
            });
        });
    }

    private Bitmap decodeArtwork(Uri uri) {
        try {
            BitmapFactory.Options bounds = new BitmapFactory.Options();
            bounds.inJustDecodeBounds = true;
            try (InputStream stream = resolver.openInputStream(uri)) {
                if (stream == null) return null;
                BitmapFactory.decodeStream(stream, null, bounds);
            }
            if (bounds.outWidth <= 0 || bounds.outHeight <= 0) return null;

            int sample = 1;
            while (bounds.outWidth / sample > 192
                    || bounds.outHeight / sample > 192) {
                sample *= 2;
            }

            BitmapFactory.Options options = new BitmapFactory.Options();
            options.inSampleSize = sample;
            options.inPreferredConfig = Bitmap.Config.RGB_565;
            try (InputStream stream = resolver.openInputStream(uri)) {
                return stream == null
                        ? null : BitmapFactory.decodeStream(stream, null, options);
            }
        } catch (Exception ignored) {
            return null;
        }
    }

    public void close() {
        closed = true;
        artworkExecutor.shutdownNow();
        mainHandler.removeCallbacksAndMessages(null);
        pending.clear();
        artworkCache.evictAll();
        missingArtwork.evictAll();
    }

    private GradientDrawable roundedBackground(int color) {
        GradientDrawable drawable = new GradientDrawable();
        drawable.setColor(color);
        drawable.setCornerRadius(dp(11));
        return drawable;
    }

    private int dp(float value) {
        return (int) (value * context.getResources().getDisplayMetrics().density + 0.5f);
    }

    private static final class RowHolder {
        final TextView title;
        final TextView metadata;
        final ImageView artworkImage;
        final TextView artworkPlaceholder;

        RowHolder(TextView title, TextView metadata, ImageView artworkImage,
                  TextView artworkPlaceholder) {
            this.title = title;
            this.metadata = metadata;
            this.artworkImage = artworkImage;
            this.artworkPlaceholder = artworkPlaceholder;
        }
    }
}

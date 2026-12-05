package com.aurel.aurel.ui;

import android.content.Context;
import android.graphics.Typeface;
import android.view.View;
import android.view.ViewGroup;
import android.widget.BaseAdapter;
import android.widget.LinearLayout;
import android.widget.TextView;

import com.aurel.aurel.data.MusicTrack;

import java.util.List;
import java.util.Locale;
import java.util.concurrent.TimeUnit;

/** Recycled, allocation-light rows for the local music list. */
public final class TrackAdapter extends BaseAdapter {
    private final Context context;
    private final List<MusicTrack> tracks;

    public TrackAdapter(Context context, List<MusicTrack> tracks) {
        this.context = context;
        this.tracks = tracks;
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
            row.setOrientation(LinearLayout.VERTICAL);
            row.setPadding(dp(14), dp(12), dp(14), dp(12));

            TextView title = new TextView(context);
            title.setTextColor(0xFFF0EDE7);
            title.setTextSize(15);
            title.setTypeface(Typeface.DEFAULT, Typeface.BOLD);
            title.setMaxLines(1);
            row.addView(title, new LinearLayout.LayoutParams(-1, -2));

            TextView metadata = new TextView(context);
            metadata.setTextColor(0xFF969188);
            metadata.setTextSize(11);
            metadata.setMaxLines(1);
            LinearLayout.LayoutParams metadataParams =
                    new LinearLayout.LayoutParams(-1, -2);
            metadataParams.topMargin = dp(5);
            row.addView(metadata, metadataParams);

            holder = new RowHolder(title, metadata);
            row.setTag(holder);
        }

        MusicTrack track = getItem(position);
        holder.title.setText(track.title);

        long seconds = TimeUnit.MILLISECONDS.toSeconds(track.durationMs);
        String duration = String.format(Locale.ROOT, "%d:%02d",
                seconds / 60, seconds % 60);
        holder.metadata.setText(track.artist + "  •  "
                + track.album + "  •  " + duration);

        return row;
    }

    private int dp(float value) {
        return (int) (value * context.getResources().getDisplayMetrics().density + 0.5f);
    }

    private static final class RowHolder {
        final TextView title;
        final TextView metadata;

        RowHolder(TextView title, TextView metadata) {
            this.title = title;
            this.metadata = metadata;
        }
    }
}

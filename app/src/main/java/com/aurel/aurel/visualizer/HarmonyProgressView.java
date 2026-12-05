package com.aurel.aurel.visualizer;

import android.content.Context;
import android.graphics.Canvas;
import android.graphics.Paint;
import android.graphics.RectF;
import android.util.AttributeSet;
import android.view.MotionEvent;
import android.view.View;

import androidx.annotation.Nullable;

/** A slim seek line with a soft Harmony waveform blended into its progress track. */
public final class HarmonyProgressView extends View {
    public interface SeekListener {
        void onStart();
        void onPreview(float progress);
        void onCommit(float progress);
    }

    private final Paint paint = new Paint(Paint.ANTI_ALIAS_FLAG);
    private final RectF rect = new RectF();
    private final float[] waveform = new float[64];
    private float progress;
    private int accent = 0xFFD9BC82;
    private float density;
    private boolean tracking;
    private SeekListener listener;

    public HarmonyProgressView(Context context) {
        super(context);
        init();
    }

    public HarmonyProgressView(Context context, @Nullable AttributeSet attrs) {
        super(context, attrs);
        init();
    }

    public HarmonyProgressView(Context context, @Nullable AttributeSet attrs, int defStyleAttr) {
        super(context, attrs, defStyleAttr);
        init();
    }

    private void init() {
        density = getResources().getDisplayMetrics().density;
        setFocusable(true);
        setClickable(true);
        setContentDescription("Playback progress");
    }

    public void setSeekListener(SeekListener listener) {
        this.listener = listener;
    }

    public void setProgress(float value) {
        progress = clamp(value);
        invalidate();
    }

    public void setAccentColor(int color) {
        accent = color;
        invalidate();
    }

    public void setWaveform(float[] values) {
        if (values == null) return;
        int count = Math.min(waveform.length, values.length);
        int offset = waveform.length - count;
        for (int i = 0; i < offset; i++) waveform[i] *= 0.68f;
        for (int i = 0; i < count; i++) {
            float incoming = clamp(values[i]);
            waveform[offset + i] = Math.max(incoming, waveform[offset + i] * 0.64f);
        }
        invalidate();
    }

    @Override
    protected void onMeasure(int widthMeasureSpec, int heightMeasureSpec) {
        int desiredHeight = (int) (34 * density + 0.5f);
        int width = MeasureSpec.getSize(widthMeasureSpec);
        int height = resolveSize(desiredHeight, heightMeasureSpec);
        setMeasuredDimension(width, height);
    }

    @Override
    protected void onDraw(Canvas canvas) {
        super.onDraw(canvas);
        float width = getWidth();
        float center = getHeight() * 0.5f;
        float start = 6 * density;
        float end = Math.max(start + 1, width - 6 * density);
        float available = end - start;
        float playedX = start + available * progress;

        paint.setStrokeWidth(2.2f * density);
        paint.setStrokeCap(Paint.Cap.ROUND);
        paint.setColor(0xFF35332F);
        canvas.drawLine(start, center, end, center, paint);

        paint.setColor(accent);
        canvas.drawLine(start, center, playedX, center, paint);

        float barWidth = 1.8f * density;
        float spacing = available / Math.max(1, waveform.length - 1);
        for (int i = 0; i < waveform.length; i++) {
            float energy = waveform[i];
            float height = (1.2f + energy * 9.5f) * density;
            float x = start + spacing * i;
            paint.setColor(x <= playedX ? accent : 0x777D776B);
            rect.set(x - barWidth * 0.5f, center - height,
                    x + barWidth * 0.5f, center + height);
            canvas.drawRoundRect(rect, barWidth, barWidth, paint);
        }

        paint.setColor(0x55D9BC82);
        canvas.drawCircle(playedX, center, 8.5f * density, paint);
        paint.setColor(accent);
        canvas.drawCircle(playedX, center, 4.1f * density, paint);
    }

    @Override
    public boolean onTouchEvent(MotionEvent event) {
        switch (event.getActionMasked()) {
            case MotionEvent.ACTION_DOWN:
                tracking = true;
                if (getParent() != null) {
                    getParent().requestDisallowInterceptTouchEvent(true);
                }
                updateFromTouch(event.getX(), false);
                if (listener != null) listener.onStart();
                return true;
            case MotionEvent.ACTION_MOVE:
                if (!tracking) return false;
                updateFromTouch(event.getX(), true);
                return true;
            case MotionEvent.ACTION_UP:
                if (!tracking) return false;
                updateFromTouch(event.getX(), true);
                tracking = false;
                if (listener != null) listener.onCommit(progress);
                performClick();
                return true;
            case MotionEvent.ACTION_CANCEL:
                if (tracking) {
                    tracking = false;
                    if (listener != null) listener.onCommit(progress);
                }
                return true;
            default:
                return true;
        }
    }

    @Override
    public boolean performClick() {
        super.performClick();
        return true;
    }

    private void updateFromTouch(float x, boolean preview) {
        float left = 6 * density;
        float right = Math.max(left + 1, getWidth() - 6 * density);
        setProgress((x - left) / (right - left));
        if (preview && listener != null) listener.onPreview(progress);
    }

    private static float clamp(float value) {
        return Math.max(0f, Math.min(1f, value));
    }
}

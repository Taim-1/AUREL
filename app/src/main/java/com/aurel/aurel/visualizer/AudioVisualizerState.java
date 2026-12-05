package com.aurel.aurel.visualizer;

/** Lock-free, single-writer audio level history shared by the audio and UI threads. */
public final class AudioVisualizerState {
    private static final float[] HISTORY = new float[64];
    private static volatile int nextPosition;

    private AudioVisualizerState() { }

    public static void publish(float rms, float peak) {
        float level = Math.max(rms * 2.4f, peak * 0.72f);
        HISTORY[nextPosition] = Math.max(0f, Math.min(1f, level));
        nextPosition = (nextPosition + 1) % HISTORY.length;
    }

    /** Copies samples oldest-to-newest into the caller's reusable buffer. */
    public static void copyTo(float[] destination) {
        if (destination == null || destination.length == 0) return;
        int cursor = nextPosition;
        int count = Math.min(destination.length, HISTORY.length);
        int start = (cursor - count + HISTORY.length) % HISTORY.length;
        int offset = destination.length - count;
        for (int i = 0; i < offset; i++) destination[i] = 0f;
        for (int i = 0; i < count; i++) {
            destination[offset + i] = HISTORY[(start + i) % HISTORY.length];
        }
    }

    public static void reset() {
        for (int i = 0; i < HISTORY.length; i++) HISTORY[i] = 0f;
        nextPosition = 0;
    }
}

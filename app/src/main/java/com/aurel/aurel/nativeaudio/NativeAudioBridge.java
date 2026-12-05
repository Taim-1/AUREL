package com.aurel.aurel.nativeaudio;

/** Safe Java entry point for the optional native PCM analyzer. */
public final class NativeAudioBridge {
    private static final boolean LOADED;

    static {
        boolean loaded;
        try {
            System.loadLibrary("aurel_dsp");
            loaded = true;
        } catch (UnsatisfiedLinkError error) {
            loaded = false;
        }
        LOADED = loaded;
    }

    private NativeAudioBridge() { }

    public static boolean isAvailable() {
        return LOADED;
    }

    /** Returns RMS and peak values normalized to the 0..1 range. */
    public static float[] analyzePcm16(short[] samples, int sampleCount) {
        if (!LOADED || samples == null || samples.length == 0 || sampleCount <= 0) {
            return new float[]{0f, 0f};
        }
        int safeCount = Math.min(samples.length, sampleCount);
        float[] result = nativeAnalyzePcm16(samples, safeCount);
        return result == null || result.length < 2
                ? new float[]{0f, 0f} : result;
    }

    private static native float[] nativeAnalyzePcm16(short[] samples, int sampleCount);
}

package com.aurel.aurel.visualizer;

import androidx.media3.common.C;
import androidx.media3.common.audio.AudioProcessor;
import androidx.media3.common.audio.BaseAudioProcessor;
import androidx.media3.common.util.UnstableApi;

import com.aurel.aurel.nativeaudio.NativeAudioBridge;

import java.nio.ByteBuffer;
import java.nio.ByteOrder;

/** Read-only PCM tap: outputs the exact input audio while sampling a tiny analysis window. */
@UnstableApi
public final class HarmonyAudioProcessor extends BaseAudioProcessor {
    private static final int MAX_ANALYSIS_SAMPLES = 512;
    private static final long ANALYSIS_INTERVAL_NS = 50_000_000L;

    private final short[] analysisSamples = new short[MAX_ANALYSIS_SAMPLES];
    private long lastAnalysisNs;

    @Override
    protected AudioProcessor.AudioFormat onConfigure(
            AudioProcessor.AudioFormat inputAudioFormat) {
        return inputAudioFormat;
    }

    @Override
    public void queueInput(ByteBuffer inputBuffer) {
        int bytes = inputBuffer.remaining();
        if (inputAudioFormat.encoding == C.ENCODING_PCM_16BIT && bytes >= 2) {
            analyze(inputBuffer);
        }

        // Copy the same bytes to the sink. Analysis never changes audio content.
        ByteBuffer output = replaceOutputBuffer(bytes);
        output.put(inputBuffer);
        output.flip();
    }

    private void analyze(ByteBuffer inputBuffer) {
        long now = System.nanoTime();
        if (now - lastAnalysisNs < ANALYSIS_INTERVAL_NS) return;
        lastAnalysisNs = now;

        ByteBuffer samples = inputBuffer.duplicate().order(ByteOrder.nativeOrder());
        int originalPosition = samples.position();
        int totalSamples = samples.remaining() / 2;
        if (totalSamples <= 0) return;

        int used = Math.min(MAX_ANALYSIS_SAMPLES, totalSamples);
        int stride = Math.max(1, totalSamples / used);
        for (int i = 0; i < used; i++) {
            int sampleIndex = Math.min(totalSamples - 1, i * stride);
            analysisSamples[i] = samples.getShort(originalPosition + sampleIndex * 2);
        }

        float[] levels = NativeAudioBridge.analyzePcm16(analysisSamples, used);
        if (levels.length >= 2) {
            AudioVisualizerState.publish(levels[0], levels[1]);
        }
    }

    @Override
    protected void onReset() {
        lastAnalysisNs = 0L;
        AudioVisualizerState.reset();
    }
}

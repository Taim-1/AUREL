package com.aurel.aurel.visualizer;

import org.junit.After;
import org.junit.Before;
import org.junit.Test;

import static org.junit.Assert.assertEquals;
import static org.junit.Assert.assertTrue;

public final class AudioVisualizerStateTest {
    @Before
    public void setUp() {
        AudioVisualizerState.reset();
    }

    @After
    public void tearDown() {
        AudioVisualizerState.reset();
    }

    @Test
    public void copiesPublishedLevelsOldestToNewest() {
        AudioVisualizerState.publish(0.1f, 0.1f);
        AudioVisualizerState.publish(0.2f, 0.2f);

        float[] values = new float[64];
        AudioVisualizerState.copyTo(values);

        assertEquals(0f, values[61], 0f);
        assertEquals(0.24f, values[62], 0.001f);
        assertEquals(0.48f, values[63], 0.001f);
    }

    @Test
    public void clampsLevelsAndResetClearsHistory() {
        AudioVisualizerState.publish(2f, 2f);
        float[] values = new float[64];
        AudioVisualizerState.copyTo(values);
        assertTrue(values[63] <= 1f);

        AudioVisualizerState.reset();
        AudioVisualizerState.copyTo(values);
        for (float value : values) assertEquals(0f, value, 0f);
    }
}

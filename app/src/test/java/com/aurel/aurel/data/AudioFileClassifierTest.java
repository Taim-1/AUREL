package com.aurel.aurel.data;

import org.junit.Test;

import static org.junit.Assert.assertFalse;
import static org.junit.Assert.assertTrue;

public final class AudioFileClassifierTest {
    @Test
    public void excludesCommonVoiceAndCallRecordings() {
        assertTrue(AudioFileClassifier.isLikelyRecording(
                "Voice Recording 001", "recording.m4a", "Music/"));
        assertTrue(AudioFileClassifier.isLikelyRecording(
                "Unknown", "Call_Recording_2026.mp3", "Downloads/"));
        assertTrue(AudioFileClassifier.isLikelyRecording(
                "Unknown", "memo.wav", "Recordings/"));
        assertTrue(AudioFileClassifier.isLikelyRecording(
                "Voice Note", "message.ogg", "WhatsApp/"));
    }

    @Test
    public void excludesNotificationAndRingtoneFolders() {
        assertTrue(AudioFileClassifier.isLikelyRecording(
                "tone", "tone.mp3", "Notifications/"));
        assertTrue(AudioFileClassifier.isLikelyRecording(
                "alarm", "alarm.mp3", "Alarms/"));
        assertTrue(AudioFileClassifier.isLikelyRecording(
                "ring", "ring.mp3", "Ringtones/"));
    }

    @Test
    public void keepsNormalSongsAndHandlesMissingMetadata() {
        assertFalse(AudioFileClassifier.isLikelyRecording(
                "The Night We Met", "the-night-we-met.mp3", "Music/Albums/"));
        assertFalse(AudioFileClassifier.isLikelyRecording(
                null, "track.flac", null));
        assertFalse(AudioFileClassifier.isLikelyRecording(
                "Voice of the Soul", "voice-of-the-soul.mp3", "Music/"));
    }
}

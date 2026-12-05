package com.aurel.aurel.nativeaudio;
public final class NativeAudioBridge {
 static {System.loadLibrary("aurel_dsp");}
 private NativeAudioBridge(){}
 public static native float[] analyzePcm16(short[] samples);
}
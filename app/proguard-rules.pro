-keep class androidx.media3.** { *; }
-keep class com.aurel.aurel.playback.** { *; }

# JNI resolves this bridge by its original class and native method names.
-keep class com.aurel.aurel.nativeaudio.NativeAudioBridge { *; }

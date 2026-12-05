# AUREL

Native offline Android music player. Application code is Java; performance-sensitive audio analysis is C++ via Android NDK. No Flutter, Dart, or Kotlin source is included in this project tree.

Minimum Android version: 7.0 (API 24). Playback uses AndroidX Media3. The app scans MediaStore music entries and plays local files offline. Timed lyrics are supported from local LRC files; availability depends on locally stored lyrics or embedded metadata.

This is the initial native foundation, not a finished product. Library filtering, persistent playlists, full player UI, visualizer integration, album art, accessibility, and device testing remain active engineering work.

Build requirements: Android Studio, Java 17, Android SDK 35, Android NDK, and CMake 3.22.1. A green CI workflow is required before calling a build verified.

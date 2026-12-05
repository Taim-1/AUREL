# AUREL

AUREL is a native offline Android music player built with Java 17 and C++17.

## Platform and build
- Minimum Android version: Android 7.0 (API 24).
- AndroidX Media3 for playback, media sessions, and system media controls.
- Android NDK and CMake for native PCM analysis.
- Android SDK 35; Gradle 8.9 in CI.
- No Kotlin, Dart, or Flutter source code.

## Implemented foundation
- Local audio indexing through MediaStore with recording-folder/name filtering heuristics.
- Search across song, artist, and album metadata.
- Artist, album, Favorites, and all-songs browsing.
- Persistent offline playlists in SQLite, including rename and delete.
- A persistent SQLite playback queue, so large libraries are not passed through Binder intents.
- Background playback through Media3 MediaSessionService with next/previous, shuffle, repeat, and seek controls.
- Local listening history and album-art retrieval from Android's media provider.
- Local LRC timestamp parsing utilities.
- Native C++ PCM RMS and peak analysis through JNI.

## Important limitations
- Whether an audio file is a song or a recording cannot be classified perfectly from metadata alone; the library uses MediaStore flags and practical path/name filters.
- Lyrics are available only when supplied locally (embedded or as matching LRC files); the app does not fetch lyrics from a server.
- PCM analysis is a native utility foundation. A live visualizer pipeline still needs device-level audio validation before it can be described as fully integrated.
- The current UI and playback foundation require real-device testing across Android 7 through current Android releases.

## CI
GitHub Actions runs JVM unit tests and builds the debug APK on pushes and pull requests to main.

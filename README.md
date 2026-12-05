# AUREL

AUREL is a native offline Android music player built with Java 17 and C++17.

## Platform and build
- Minimum Android version: Android 7.0 (API 24).
- Compiles and targets Android 16 (API 36), the current stable Android platform.
- Android Gradle Plugin 9.5.0 with Gradle 9.6.0 and Java 17.
- AndroidX Media3 for playback, media sessions, and Android system media controls.
- Android NDK 28.2 and CMake 3.22.1 for native PCM audio analysis.
- No Kotlin, Dart, or Flutter source code.

## Implemented foundation
- Local audio indexing through MediaStore with practical recording-name and folder filters.
- Search by song, artist, and album; artist, album, all-songs, recent, and Favorites browsing.
- Cached local album artwork in library rows and the now-playing screen.
- Persistent offline playlists in SQLite, including add, rename, delete, and duplicate protection.
- A persistent SQLite playback queue, queue browsing, and direct track selection.
- Player actions to add/remove the current track from Favorites.
- Background playback through Media3 MediaSessionService with next/previous, shuffle, repeat, seek, and system media controls.
- Locally selected LRC documents with timestamp parsing and synchronized line highlighting.
- Local appearance settings: champagne, silver, bronze accents, and a user-selected device wallpaper with a dark readability overlay.
- Ribbon-style AUREL mark used by the launcher, splash screen, and library header.
- Harmony visualizer integrated into the seek line. A Media3 PCM audio processor samples PCM16 without changing the audio stream; C++ computes RMS and peak values through JNI.

## Limitations and validation
- Song-versus-recording classification is heuristic; media metadata and filename/path filters cannot classify every file perfectly.
- Lyrics currently require a user-selected local timestamped LRC file. Automatic extraction of embedded lyrics is not implemented.
- Harmony analysis currently reads PCM16 output. Other audio output formats may not produce visualizer data, while playback remains unchanged.
- GitHub Actions validates JVM tests plus debug and minified release builds. Real-device tests across Android 7 through current Android releases are still required for final playback, notifications, document permissions, artwork and visualizer behavior.

## CI
GitHub Actions runs JVM unit tests, builds the debug APK, and builds the minified release APK on pushes and pull requests to main.

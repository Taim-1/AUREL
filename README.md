# AUREL

AUREL is a native offline Android music player built with Java 17 and C++17.

## Platform and build
- Minimum Android version: Android 7.0 (API 24).
- Compiles against Android 17 (API 37), the latest stable Android release. The target SDK remains API 36 until Android 17 behavior changes are validated on physical devices.
- Android Gradle Plugin 9.5.0 with Gradle 9.6.0 and Java 17.
- AndroidX Media3 1.11.1 for playback, media sessions, and Android system media controls; AppCompat 1.8.0 and Core 1.19.1.
- Android NDK 28.2 and CMake 3.22.1 for native PCM audio analysis.
- No Kotlin, Dart, or Flutter source code.

## Implemented foundation
- Local audio indexing through MediaStore with practical recording-name and folder filters. The library automatically refreshes after audio-library changes, with a short debounce to avoid repeated scans.
- Search by song, artist, and album; artist, album, all-songs, recent, and Favorites browsing.
- Cached local album artwork in library rows and the now-playing screen.
- Persistent offline playlists in SQLite, including add, rename, delete, and duplicate protection.
- A persistent SQLite playback queue, queue browsing, and direct track selection.
- Player actions to add/remove the current track from Favorites. Favorites are loaded off the UI thread and refreshed when returning from the player.
- Background playback through Media3 MediaSessionService with next/previous, shuffle, repeat, seek, and system media controls.
- Locally selected LRC documents with timestamp parsing and synchronized line highlighting.
- Local appearance settings: champagne, silver, bronze accents, and a user-selected device wallpaper with a dark readability overlay.
- Ribbon-style AUREL mark used by the launcher, splash screen, and library header.
- Harmony visualizer integrated into the seek line. A Media3 PCM audio processor samples PCM16 without changing the audio stream; C++ computes RMS and peak values through JNI.

## Optional streaming-service handoff
- The Sources screen opens official Spotify and SoundCloud searches, using the provider app when Android resolves the official link and otherwise the provider website. The player can prefill the current track title and artist for one-tap discovery.
- This is an external handoff, not native in-app streaming, account linking, or playlist import. Provider playback and sign-in stay in the provider's own app or website.
- AUREL does not download, cache, proxy, or combine provider audio with the local library. Local playback and offline playlists remain independent.
- Deeper Spotify App Remote or SoundCloud API features require provider-side application registration, credentials, user consent, and compliance with each provider's current approval and platform rules. No provider secrets are stored in this repository.

## Limitations and validation
- Song-versus-recording classification is heuristic; media metadata and filename/path filters cannot classify every file perfectly.
- Lyrics currently require a user-selected local timestamped LRC file. Automatic extraction of embedded lyrics is not implemented.
- Harmony analysis currently reads PCM16 output. Other audio output formats may not produce visualizer data, while playback remains unchanged.
- JVM tests cover recording exclusion and streaming-search URL construction. GitHub Actions builds debug and minified release APKs and uploads the artifacts for 14 days. The release APK is unsigned until release-signing credentials are configured securely. Real-device tests across Android 7 through Android 17 are still required for playback, notifications, document permissions, artwork, MediaStore refresh, and visualizer behavior.

## CI
GitHub Actions runs JVM unit tests, builds the debug APK, and builds the minified release APK on pushes and pull requests to main.

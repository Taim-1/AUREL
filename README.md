# AUREL

AUREL is an offline-first Android music player designed around a calm, premium listening experience.

## Product principles
- Local music playback. No account, streaming catalog, or server dependency.
- Read embedded artist, album, title, duration, and artwork metadata where available.
- Filter likely voice recordings from the music library using media classification and metadata heuristics.
- Playlists, favorites, queue, and recently played are local-first.
- Lyrics are read from embedded metadata when supported or matching local LRC sidecar files.
- Background playback uses Android media-session integration.
- Deep charcoal and warm champagne-gold identity with restrained motion.

## Compatibility
Android 7.0 (API 24) and newer. Platform permissions and media access are handled according to Android version. Real-device verification is required across representative Android versions and manufacturers.

## Development
Install Flutter stable, then run:
1. `flutter pub get`
2. `dart format lib test`
3. `flutter analyze`
4. `flutter test`
5. `flutter build apk`

## Honest limitations
- Lyrics cannot be guaranteed for every track offline. AUREL displays embedded lyrics or local LRC files when available.
- Media metadata is inconsistent across devices. AUREL uses Android's music classification, duration, and metadata checks; a small number of files may still need manual review.
- APK size is not inflated artificially. Assets and native playback dependencies are included only when they improve the product.

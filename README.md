# AUREL — Feel the Music

AUREL is being rebuilt as a premium, offline-first Android music player for audio files already stored on the user's device.

## Product direction

- No sign-in, accounts, subscriptions, backend, cloud database or music catalogue service.
- Read the device's indexed music library through Android MediaStore after the user grants audio permission.
- Keep audio files on the device; AUREL does not upload music or personal photos.
- Background playback, media notification/lock-screen controls, queue, shuffle, repeat, seek and playback speed.
- Local favourites and playlists.
- One consistent charcoal-and-champagne identity; an optional wallpaper subtly influences dark surfaces without changing AUREL's gold brand accent.
- Dedicated Songs, Artists and Albums browsing, with album grouping kept distinct per artist.
- Wallpaper appearance is restored locally on the next launch; brand colors remain champagne gold.
- Palette sampling happens on-device; personal photos are never uploaded.
- AUREL's champagne-gold identity is fixed across every screen; there are no selectable color themes.
- No fake catalogue, streaming claims or network dependency for local playback.

## Architecture

- Flutter UI and application state.
- Android MediaStore bridge for reliable device audio discovery.
- just_audio + just_audio_background for playback and media controls.
- SharedPreferences for local favourites, playlists and appearance settings.
- App-private storage for a copied wallpaper image and locally persisted palette colors.

## Build

The Android native project is maintained as reviewed source under `platform/android`. Generate the Flutter Android wrapper and apply the reviewed platform files:

```bash
bash tool/bootstrap_android.sh
flutter pub get
dart run flutter_launcher_icons
flutter analyze
flutter test
flutter build apk --debug
```

## Current scope

This rebuild is the foundation, not a claim that every advanced audio effect is already implemented. Device-specific equalizer support, gapless/crossfade tuning, richer visualizers and expanded library views must be validated on real Android hardware before release.

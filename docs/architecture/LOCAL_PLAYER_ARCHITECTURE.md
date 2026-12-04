# AUREL local-player architecture

## Product boundary

AUREL is a device-local music player. It has no user account, Firebase, Cloudflare, remote catalogue, upload endpoint or online music provider. Music bytes remain on the device.

## Audio discovery

Android MediaStore is the source of truth for indexed audio. The app requests READ_MEDIA_AUDIO on Android 13+ and READ_EXTERNAL_STORAGE on older Android versions. The native bridge returns only metadata and content URIs; it does not copy audio files. A user can rescan after adding files.

## Playback

just_audio owns the playback queue and transport state. just_audio_background exposes Android media-session, notification and lock-screen controls. MediaItem tags carry title, artist, album and artwork URI. Audio focus is configured as a music session.

## Personalisation

Theme palettes and the selected wallpaper path are persisted locally. A wallpaper is selected through the Android photo picker and copied into AUREL's private support directory so the app does not depend on a temporary picker cache path. Favourites and playlists are stored locally only.

## Privacy and permissions

Only audio-library permission is requested for scanning. Photo selection uses the system picker. AUREL does not request broad file-management access, microphone access, contacts, location or network permission. It does not transmit music metadata, audio bytes, wallpaper images or listening history.

## Performance

- Keep metadata in memory for the active session.
- Query MediaStore only on initial load and explicit rescan.
- Use pageless, lazy list rendering for large libraries.
- Decode artwork on demand and let Flutter's image cache reuse thumbnails.
- Avoid full-file copies and whole-library artwork preloading.
- Persist compact IDs and settings rather than audio data.

## Validation still required

Run Flutter analyze/tests and Android debug build in CI. Then test permission denial/retry, large libraries, content URI playback, Bluetooth controls, notification controls, audio focus interruptions, process recreation and image-picker wallpaper persistence on real Android devices.

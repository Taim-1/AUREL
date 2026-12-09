# AUREL streaming integrations

## Current behavior

AUREL is a local-first Android music player. The optional **Music Sources** screen opens official Spotify and SoundCloud search pages through Android intents. The currently playing track can prefill a title-and-artist query.

This is an external handoff:
- Provider playback remains in the provider's official app or website.
- Provider sign-in and consent are handled by that provider.
- AUREL does not download, cache, proxy, remix, or add provider audio to the local library.
- AUREL playlists, queue, favorites, lyrics, and offline playback remain local.
- No AUREL account is created or required.

## Spotify App Remote: optional future capability

Spotify's Android App Remote SDK can control the Spotify app and read its player metadata. It is not an SDK for embedding Spotify audio inside AUREL.

Before enabling it in a release, the app owner must:
1. Register AUREL in Spotify's Developer Dashboard.
2. Configure the Android package name and the signing-certificate fingerprint(s).
3. Whitelist the exact redirect URI and supply the resulting Spotify Client ID through local build configuration.
4. Import Spotify's official App Remote AAR from its SDK release into the Android project.
5. Require Spotify to be installed and let each user explicitly authorize the `app-remote-control` scope.

Any implementation must remain a remote controller for the Spotify app. Do not pipe Spotify audio into AUREL's local player, visualizer, audio processor, or media library. Review Spotify's current platform rules before release; the Android SDK documentation specifically warns that streaming applications may not be commercial and prohibits altering or synchronizing Spotify content with visual media.

## SoundCloud API: external handoff remains the safe default

SoundCloud's current API uses OAuth 2.1 and requires PKCE for authorization-code exchange. The current developer documentation says all API usage requires a registered application and that app registration requires Artist Pro. It also describes clients as confidential and requires a Client Secret for token issuance.

A Client Secret must never be embedded in an Android APK, committed to this repository, or placed in a public client. A deeper SoundCloud API integration would therefore require an approved server-side credential broker and explicit user consent. AUREL currently has no account system or backend by design, so the official website/app handoff is retained rather than shipping an unsafe secret.

## Configuration and release checklist

- Keep all provider client secrets out of Git and APK resources.
- Do not add a fake Client ID or pretend that the provider is connected when configuration is absent.
- Verify provider approval, redirect URIs, package identifiers, signing fingerprints, and platform terms before enabling deeper integrations.
- Test external handoff both with provider apps installed and with only a browser available.
- Keep all local-player features fully usable when either provider is absent, offline, or disconnected.

Official references:
- Spotify Android SDK: https://developer.spotify.com/documentation/android/tutorials/getting-started
- Spotify SDK repository: https://github.com/spotify/android-sdk
- SoundCloud API guide: https://developers.soundcloud.com/docs
- SoundCloud app registration: https://developers.soundcloud.com/docs/api/register-app.html

# AUREL Privacy Policy

**Draft status:** This policy reflects the current source tree and must be reviewed and published at a stable public URL, with a working privacy contact address, before a public release.

**Last updated:** 1 December 2026

## 1. Overview

AUREL is a music discovery and playback application. You can use it without creating an account. AUREL does not include advertising or a subscription requirement in the current application design.

AUREL follows a download-first playback rule: the app only enables playback for a full recording whose exact source item passes AUREL's provider and listed-licence checks. Audio files that you explicitly download are stored in the app's private storage on your device.

## 2. Information stored on your device

When you use AUREL without an account, the app stores the library information needed for local use, which may include:

- Your favourites and playlists.
- A limited listening history.
- Your selected app and playback settings.
- Metadata about recordings you have chosen to download.
- Full audio files you have explicitly downloaded, stored in AUREL's private app directory.

Optional lyrics-service credentials are stored using Android secure storage. They are not included in account sync.

Device-only data remains on the device until you remove it, clear the app's data, or uninstall AUREL. Downloaded files can be removed from the Downloads screen.

## 3. Account and cloud sync

Signing in is optional. If you create an account or connect Google/email sign-in:

- Firebase Authentication manages your sign-in identity.
- AUREL stores your selected username in the account profile.
- Firestore may store your favourites, playlists, a limited listening history, and download-reference metadata needed to restore the library on another device.
- AUREL does not upload the audio files themselves or the local file paths of your downloads to Firestore.

Firebase processes account information under Google's applicable privacy terms and settings.

Signing out does not delete your account or cloud library.

## 4. Music catalogue and search providers

When you search or browse, AUREL sends catalogue queries to the providers enabled in that build. Depending on configuration, catalogue services may include Internet Archive, Wikimedia Commons, Openverse, MusicBrainz, ListenBrainz, and Last.fm.

These services may receive ordinary network request information such as your IP address, request time, and the search terms or catalogue identifiers needed to answer the request. Each provider has its own terms and privacy policy.

AUREL does not send your Firebase password, account authentication tokens, private lyrics API key, or downloaded audio files to music catalogue providers.

## 5. Lyrics

Lyrics are optional. If you configure a Musixmatch API key, AUREL sends matching track metadata to the Musixmatch API to request lyrics or timed subtitles. The key is stored on the device using Android secure storage. Lyrics results are cached in memory for the current app session and are not included in cloud library sync.

Lyrics availability and permitted display depend on the provider's current plan, content restrictions, and terms.

## 6. How AUREL uses information

AUREL uses the information described above to:

- Provide playback, downloads, playlists, favourites and listening history.
- Keep personal library data available across devices when you enable account sync.
- Restore a download reference so you can check whether the same recording can be downloaded again.
- Search music catalogues and match duplicate recordings conservatively.
- Display source, creator and licence attribution where required.

The current repository does not include an advertising SDK or a third-party analytics SDK. Network and infrastructure providers may still process operational data as part of serving their services.

## 7. Sharing and third parties

AUREL sends information only to the services needed for the feature you use, including Firebase Authentication/Firestore, enabled catalogue providers, and the optional lyrics provider when configured.

AUREL does not sell your personal information. AUREL does not use Firebase, Cloudflare or the catalogue index to host your downloaded music files.

Provider names and logos are not used as AUREL's consumer brand. Required artist, creator, source and licence attribution remains visible where applicable.

## 8. Account deletion

You can delete your account from **Profile → Account & Sync → Delete AUREL account**.

AUREL asks you to re-authenticate before deletion. It then removes the account profile and the known AUREL library documents from Firestore and requests deletion of the Firebase Authentication account.

Deleting the account also clears that account's local synced favourites, playlists, listening history and download-reference metadata. Full audio files already downloaded to the device are device-owned and are intentionally kept. Remove those files from the Downloads screen if you do not want to retain them.

If the Firebase sign-in account cannot be deleted after the cloud library is removed, AUREL displays an error and allows you to retry while signed in. Do not interpret a sign-out as account deletion.

## 9. Security

AUREL uses Firebase Authentication for account sign-in, Firestore rules scoped to each authenticated user, private app storage for offline audio, and Android secure storage for optional lyrics credentials.

No client-side application can guarantee absolute security. Keep your device and sign-in credentials secure, and do not share API keys or passwords.

## 10. Children's privacy and age requirements

AUREL does not intentionally request sensitive personal information to provide basic local playback. Third-party services may have their own minimum-age and guardian-consent requirements. AUREL keeps services disabled where their current terms or rights requirements have not been cleared for the intended use.

## 11. Changes and contact

This policy may be updated as AUREL's features and service providers change. Before public release, the project owner must publish a stable web copy and provide a monitored privacy contact address.

**Privacy contact:** Not yet published. This is a release-blocking item and must be filled in before public distribution.

## 12. Provider references

- Firebase privacy and security: https://firebase.google.com/support/privacy
- Google privacy policy: https://policies.google.com/privacy
- Internet Archive rights guidance: https://archivesupport.zendesk.com/hc/en-us/articles/360014759692-Rights
- Wikimedia Commons reuse: https://commons.wikimedia.org/wiki/Commons:Reuse
- Openverse terms: https://docs.openverse.org/terms_of_service/
- MusicBrainz: https://musicbrainz.org/doc/About
- ListenBrainz: https://listenbrainz.org/privacy/
- Musixmatch terms: https://www.musixmatch.com/legal/terms

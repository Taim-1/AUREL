# AUREL engineering changelog

## 2026-12-01 — Catalogue ranking and player download actions

- Removed obsolete Audius, Jamendo, SoundCloud, Spotify and Apple Music source-priority entries. Only Internet Archive and Wikimedia Commons rank as approved audio sources; Openverse, Last.fm, ListenBrainz and MusicBrainz remain metadata tiers.
- Updated artist-catalogue and ranking test fixtures to use the current source policy.
- Aligned Home category gradients with AUREL's restrained champagne, bronze and charcoal visual system.
- Added direct offline-download, progress, cancel and saved-state controls to the Now Playing screen.
- Added a release-readiness checklist covering rights, Android device acceptance, Firebase Spark, Cloudflare Free, privacy publication and signing.
- GitHub Actions run 943 passed on commit `bf5d56b07a702c01204335e86f7fc4481fb4ea35` before the latest release-document updates. The exact current head must pass again before merge or release.

## 2026-12-01 — Account privacy and offline download UX

- Added an in-app Privacy & Data page and a draft policy at `docs/legal/PRIVACY_POLICY.md`; a public URL and privacy contact remain release blockers.
- Added re-authenticated account deletion covering the known Firestore profile and library collections, followed by Firebase Authentication account deletion.
- Preserved device-owned downloads when deleting cloud account data.
- Persisted a pending-deletion UID before touching cloud data. If Auth deletion fails, cloud restore/sync remains blocked, sign-out is disabled, and the account screen offers a retry path.
- Added visible download progress and cancellation, with temporary-file cleanup.
- Rejected HTTP 206 partial responses and Content-Length mismatches so incomplete audio never enters the offline library.
- Removed the obsolete Jamendo app-ID settings panel; Jamendo is not an active playable/downloadable source.
- No production merge, Firebase/Cloudflare deployment, APK/AAB build, or public release was performed.

## 2026-12-01 — Free-only catalogue cleanup

- Removed Spotify, SoundCloud and Apple Music adapter wiring from the Flutter catalogue and app composition. These commercial token-backed integrations are not compatible with the approved zero-billing baseline or the current independent-player policy.
- Removed the app's dependency on the Firebase Functions token broker. Openverse remains anonymous and metadata-only; it does not depend on a token service.
- Removed the Firebase Functions TypeScript build from CI and removed the legacy Functions source/package from the active branch. Firebase stays Spark-only for authentication and compact personal-library sync.
- Kept the legal playable/downloadable provider allowlist unchanged: conditional Internet Archive and Wikimedia Commons items only.
- Audius remains disabled pending the required guardian review and separate item-level offline permission review.

## 2026-12-01 — Download-first playback enforcement

- Adopted the hard product invariant: a recording cannot play unless the same provider item passes AUREL's full-file download eligibility checks.
- Fixed seven obsolete Flutter test fixtures on `feature/download-first-catalog`; GitHub Actions run 832 completed successfully with Flutter analysis and tests passing.
- Added regression coverage proving that forged download flags from Audius, Jamendo, SoundCloud, Spotify, Apple Music, Openverse, Last.fm, ListenBrainz, and MusicBrainz cannot make those providers playable or downloadable.
- Tightened Creative Commons parsing so a versioned licence label must match the version in its canonical URL. Non-commercial and no-derivatives licence claims remain rejected.
- Hardened the low-level playback controller so it rejects ineligible tracks and filters them from the playback queue, even if a future caller bypasses the UI/controller layer.
- Updated track information and Downloads messaging to disclose that Internet Archive and Wikimedia rights metadata may originate from uploaders. AUREL's checks are technical eligibility checks, not a legal certification of ownership.
- Reviewed additional candidate catalogues: Uncommon Ear remains disabled pending rights/terms confirmation; Free To Use is excluded because its free licence does not cover digital products; Free Music Archive is excluded due its API/hotlink restrictions.
- Restricted download redirects to approved provider delivery hosts; unrelated HTTPS CDNs are rejected.
- Required the online stream URL and download URL to identify the exact same media file and the stream host to belong to the approved provider.
- Required local playback records to retain eligible provider/licence evidence; a local path or `isDownloaded` flag alone cannot bypass the policy.
- Added regression tests for unapproved redirect hosts, forged local files, unrelated stream hosts, and mismatched stream/download file URLs.
- No production merge, API activation, paid service, APK/AAB build, or deployment was performed. Real-device playback/download QA remains outstanding.

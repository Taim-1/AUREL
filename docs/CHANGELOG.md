# AUREL engineering changelog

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

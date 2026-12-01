# AUREL Release Readiness Checklist

Status: engineering work in progress. Nothing in this checklist is marked complete unless the repository or a real environment provides evidence.

## 1. Code and automated verification

- [ ] Latest commit on `feature/download-first-catalog` has a successful GitHub Actions run covering Flutter formatting, analysis, all tests, Worker tests, catalogue-ingestion tests and remote catalogue API build.
- [ ] Review the final diff and confirm there are no stale paid-provider token references, obsolete stream-only policies or unused credentials in active app composition.
- [ ] Dependency and license audit for every Flutter and Android dependency.
- [ ] Confirm no secret, private API key, service-account key, signing key or password is committed.
- [ ] Run static analysis and a full test suite against the exact release commit, not an earlier run.

## 2. Rights and music catalogue

- [ ] Recheck current Internet Archive and Wikimedia Commons API terms and each source's media-delivery rules before release.
- [ ] Verify representative live items from each enabled provider, including source permalink, exact file identity, accepted licence label/version, author/attribution and redirect chain.
- [ ] Verify every completed download is the exact same full file as the in-app stream, and that partial/truncated or untrusted responses are rejected.
- [ ] Review an appropriate sample of uploader-provided rights statements. Automated metadata checks are not legal certification that an uploader owns every right.
- [ ] Do not enable Dogmazic or ccMixter until their live API responses expose exact per-recording licence, attribution, full media route and explicit permission for user-selected offline copies.
- [ ] Keep Jamendo, Audius, SoundCloud, Spotify, Apple Music, stream-only and metadata-only sources outside the playable/downloadable allowlist unless their current terms and item-level permissions change and are reviewed.
- [ ] Secure direct written licensing for mainstream commercial catalogue recordings before offering any such recording.
- [ ] Keep the 100-million metadata target separate from the number of unique full recordings AUREL is legally allowed to play and download.

## 3. Android device acceptance tests

- [ ] Install on at least one current Android phone and one lower-memory/older supported phone.
- [ ] Cold start, splash-to-home transition, tab navigation, search typing, pagination and repeated refresh.
- [ ] Verify every Play, queue, play-next, autoplay, radio and background-play entry path rejects non-downloadable tracks.
- [ ] Verify full download, progress, cancellation, network loss, redirect validation, Content-Length mismatch, low storage and retry.
- [ ] Verify no partial file appears in Downloads after a failed or cancelled transfer.
- [ ] Verify offline playback with airplane mode enabled; confirm there is no remote-stream fallback in Offline mode.
- [ ] Verify download persistence across app restart, account sign-out and account deletion.
- [ ] Verify background playback, notification controls, lock-screen controls, audio focus interruptions, wired/Bluetooth disconnects and phone calls.
- [ ] Verify seek bar, Harmony animation, shuffle, repeat, queue, playback speed, sleep timer and equalizer behaviour.
- [ ] Verify Arabic and English layouts, RTL rendering, long names, accessibility labels and system font scaling.
- [ ] Run a sustained playback/download session and inspect memory use, dropped frames, battery use and crash logs.

## 4. Firebase Spark account and privacy

- [ ] Confirm the Firebase project remains on Spark and has no billing account attached.
- [ ] Set only the required client configuration values through approved build-time configuration; never commit them.
- [ ] Apply and verify `firestore.rules` on the intended Firebase project.
- [ ] Verify Email/Password account creation, sign-in, verification, password reset and optional Google sign-in on the signed release certificate.
- [ ] Verify favourites, playlists and bounded history sync across two installations.
- [ ] Verify failed/offline sync does not erase local data or silently enable billing.
- [ ] Verify account deletion re-authentication, Firestore nested-collection deletion, pending-deletion recovery, sync blocking, and local download preservation.
- [ ] Publish `docs/legal/PRIVACY_POLICY.md` at a stable public URL.
- [ ] Add and monitor a real privacy contact address. This is currently missing and blocks public release.

## 5. Cloudflare Free catalogue service

- [ ] Verify the intended Cloudflare account is on the Free plan and has no billing/payment method attached.
- [ ] Bind the existing `aurel-catalog-free` D1 database to the Worker, apply migrations and verify the binding with live smoke tests.
- [ ] Deploy the Worker and test health, manifest, stats, search, pagination, quota exhaustion and unavailable-database behaviour.
- [ ] Do not claim a populated catalogue index until the actual ingestion job has run and unique-row counts have been measured.
- [ ] Build and verify an ingestion process that respects source terms, API rate limits, CC0/CC BY dataset licences, deduplication rules and deletion/correction requirements.
- [ ] Keep all audio out of Worker, D1, Firebase and the metadata index.

## 6. Signing and distribution

- [ ] Decide on the supported distribution route. GitHub Releases are the no-store baseline; a commercial app store or third-party distribution service may have separate account or fee requirements.
- [ ] Create and safely back up a production Android signing key. Do not use the CI debug certificate as the release key.
- [ ] Verify release signing, package ID `com.aurel.aurel`, version code/version name, notification icon, app icon and manifest permissions.
- [ ] Build release APK/AAB only after all previous sections are accepted.
- [ ] Test the signed release artifact on a real device before publishing it.
- [ ] Publish release notes, privacy URL, support contact, attribution details and known limitations.

## Current known blockers

1. No real-device Android acceptance evidence has been recorded in this repository.
2. The privacy policy is a repository draft; there is no published stable URL or privacy contact address.
3. Cloudflare Worker/D1 deployment and catalogue population are not verified. The D1 migration alone does not populate the index.
4. Dogmazic and ccMixter are candidates only; neither is in the runtime audio allowlist.
5. The free catalogue cannot provide a Spotify-scale licensed commercial catalogue. Mainstream commercial recordings need direct licences/permissions.
6. No production APK/AAB has been built, signed or published from this work.

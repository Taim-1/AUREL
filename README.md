# AUREL

**AUREL — Feel the Music**

A premium Android music app built with Flutter, preserving the approved champagne-gold ribbon-A identity and black/charcoal visual system.

## Project status

AUREL is still under development. Android release packaging is intentionally deferred. GitHub Actions verifies the Cloudflare Worker, Python catalogue-ingestion tools, remote catalogue API container, Dart formatting, Flutter analysis and Flutter tests. It does **not** deploy production infrastructure or build/publish an APK/AAB. The retired Firebase token broker is not part of the active zero-billing architecture.

The permanent product constraint is **zero billing**: no credit card, no trial-credit dependency, no automatic plan upgrade and no paid fallback. Free quotas are finite. When a quota is exhausted, the related cloud feature must pause or degrade gracefully.

## Product direction

- One unified catalogue and one in-app player.
- Search and browse paginated provider catalogues; never download a 100-million-record index to the phone.
- Count distinct sound recordings, not provider copies or release-track appearances.
- Deduplicate conservatively using recording MBIDs, valid ISRCs, provider-native IDs and a cautious metadata fallback.
- Keep meaningful alternate recordings separate, including genuine live performances, remixes, acoustic versions and remasters.
- **Download-first playback is mandatory:** AUREL must not play a recording online unless the exact same recording has an independently verified, permitted offline-download route from the same provider.
- The player, autoplay, radio, queue and background audio all use the same eligibility gate. Stream-only, preview-only, metadata-only and unknown-provider audio is never sent to the player.
- Users explicitly choose downloads. AUREL validates the HTTPS redirect chain, audio content type and file signature before moving a file into its private app storage.
- Offline mode plays only validated AUREL-managed files. Missing or corrupt local files never fall back to a network stream while Offline mode is enabled.
- Audio bytes and local paths are never uploaded to Firebase, Cloudflare or the catalogue index. Account sync stores only limited metadata needed to re-download an eligible recording on another device.
- A title may remain visible as catalogue metadata even when AUREL cannot legally offer its recording. Metadata does not grant playback or download rights.
- Favourites, playlists, account profile and a compact listening history are personal data, not music catalogue storage.
- Preserve the AUREL visual reference; do not add theme selection or replace the established brand.

## Catalogue source roles

| Source | Role | Download-first decision |
|---|---|---|
| Audius | Removed from the active app | No Audius requests or playback path are wired into the application. Legacy Audius records fail the download-first gate. |
| Openverse | Openly licensed audio discovery metadata | Audio disabled until AUREL independently verifies the original source page and host terms. Openverse expressly does not verify the licences it indexes; its licence field alone is not rights clearance. |
| Internet Archive | Audio discovery | Only an individual audio item with an accepted reusable licence and a validated public audio file. A public download URL alone is not permission. |
| Wikimedia Commons | Openly licensed audio | Only an individual file with CC BY, CC BY-SA, CC0 or Public Domain Mark, after file-type and attribution checks. |
| Jamendo | Removed from the active app | No Jamendo requests, app-ID setup or playback/download path are wired into the application. |
| SoundCloud | Removed from the app | No token-backed SoundCloud metadata or audio integration is included. |
| MusicBrainz | Recording identity, artist/release metadata and ISRC matching | Metadata only; does not provide recording rights. |
| ListenBrainz | Public-community popularity aggregates | Metadata/popularity only; no recording rights. |
| Last.fm | Artist/track discovery and chart metadata | Metadata only and non-commercial conditions must be rechecked before enabling. |
| Spotify / Apple Music | Removed from the app | AUREL does not call their catalogues, use their metadata or bundle a token broker. Reconsider only after explicit written approval and a compatible no-billing design. |

Provider names and branding do not appear as AUREL's consumer identity. Legal creator/license attribution remains visible when required.

The exact provider allowlist, item-level evidence checks, download validation and private-storage rules are specified in [the Download-First Music Policy](docs/architecture/DOWNLOAD_FIRST_CATALOG_POLICY.md). At present, only individual Internet Archive and Wikimedia Commons records with an accepted file-level licence can enter the download/playback path; Openverse is metadata-only, while Jamendo and Audius have been removed from the active application. This policy intentionally makes the legal playable catalogue smaller than a general stream-only search result. It cannot grant rights to mainstream commercial recordings. Those recordings can be enabled only through a licence or written permission that expressly authorizes AUREL's intended offline downloads.

## Additional open-catalogue candidates

Dogmazic and ccMixter have been reviewed as possible future sources, but neither is enabled for playback or downloads yet.

Dogmazic's official catalogue page reports 61,915 tracks by 4,736 artists across 44 licence families. Its published licence breakdown includes 7,054 CC BY, 2,180 CC BY-SA, and 1,261 Public Domain/CC0 entries (10,495 provider-reported entries across those categories). These are catalogue statistics, not AUREL-verified downloadable recordings. Per-item API metadata, exact full-file URLs, attribution, redirects, and permission for user-selected offline copies still require live verification.

ccMixter provides a beta Query API intended for third-party mobile apps with per-upload licence metadata. It also requires live verification of complete-file URLs, source/creator attribution, exact item licences, redirects, rate limits, and permission for user-selected offline copies. See [the catalogue source review](docs/catalogue-sources.md). Provider-wide catalogue counts are not AUREL's downloadable-song count.

## No-billing cloud architecture

The Cloudflare Edge control plane is implemented in cloud/worker/. It exposes /healthz and /v1/manifest, plus optional read-only D1-backed catalogue stats, search and community-popularity endpoints. It never proxies audio or claims a measured global catalogue count. The D1 schema, deployment helper and a bounded local snapshot exporter now exist. The exporter reads an already-imported active PostgreSQL MusicBrainz/ListenBrainz snapshot, selects a small popularity-first CC0 subset and produces a D1-compatible SQL file under strict row, estimated-storage and per-statement limits. It does not provision PostgreSQL, download upstream dumps, upload SQL or deploy anything. No production D1 database has been populated; deploying the migration alone still leaves the index empty. The Worker and D1 binding remain undeployed until the account owner deploys them from a Free-plan Cloudflare account. See cloud/worker/DEPLOYMENT.md.


See:
- docs/architecture/FREE_ONLY_CLOUD_ARCHITECTURE.md
- docs/architecture/UNIQUE_RECORDING_COUNTING.md
- docs/architecture/REMOTE_CATALOG_AND_STREAMING.md
- docs/architecture/100M_POPULAR_CATALOG_STRATEGY.md

The intended baseline is Flutter + Cloudflare Workers Free for AUREL-owned lightweight edge endpoints + optional small Cloudflare D1 cache + Firebase Spark for account identity and compact personal-library sync. Music audio remains at authorized providers. Firebase Cloud Functions and a hosted PostgreSQL production catalogue are excluded from the permanent-free plan.

Important limits, reviewed 2026-11-29:
- Cloudflare Workers Free: 100,000 requests/day, 10 ms CPU/request and 50 subrequests/request.
- Cloudflare D1 Free: 10 databases, 500 MB/database and 5 GB total account storage.
- Firebase Firestore Spark: 1 GiB, 50,000 reads/day, 20,000 writes/day, 20,000 deletes/day and 10 GiB monthly outbound transfer.
- Firebase Cloud Functions require Blaze billing; do not deploy them or attach a billing account.

These quotas can change and are not unlimited capacity. They cannot hold a searchable full metadata copy of 100 million recordings. AUREL must not claim that this infrastructure guarantees 100 million records or millions of users. It is the safest no-payment starting architecture, with graceful degradation at quota limits.

## Catalogue count truth

See [the source capacity audit](docs/architecture/CATALOGUE_CAPACITY_AUDIT.md) for provider-published volumes, request limits, and the distinction between live discovery and AUREL's imported index.


MusicBrainz reported 41,174,737 Recording entities, 59,310,516 Track entities and 6,476,626 Recording entities with ISRCs on 2026-11-29. Track entities are release appearances, not unique recordings. These are source metadata counts, not AUREL's imported count. The repository contains no bundled audio files and no populated production database. AUREL's imported unique count is 0; the verified global provider-wide unique count is unknown. The 100-million target remains unmet.

## Playback and identity rules

- Keep one visible row per verified recording identity.
- Retain source IDs and alternatives internally for permitted fallback.
- Do not merge when verified MBIDs or ISRCs conflict.
- Title + credited artist + duration is only a conservative fallback.
- A canonical popularity redirect is not proof that two versions are the same recording.
- Lana Del Rey remains a required artist-search and catalog QA case.
- Lyrics appear only when an authorized source provides them; do not embed copyrighted lyrics from unauthorized sources.
- No scraping, protected-stream extraction, DRM circumvention or unlicensed copies.

## Release readiness

See [the release checklist](docs/release/RELEASE_CHECKLIST.md) for the exact Android device, provider-rights, Firebase Spark, Cloudflare Free, privacy, signing and distribution checks still required. The checklist separates automated CI evidence from work that cannot be verified from GitHub alone.

## Privacy and account deletion

AUREL includes an in-app **Profile → Privacy & Data** page and a re-authenticated **Account & Sync → Delete AUREL account** flow. Account deletion removes the known Firestore profile/library collections, then deletes the Firebase Authentication identity. Device-owned downloads are intentionally retained and can be removed separately from Downloads.

The implementation has a durable local pending-deletion marker: if cloud library deletion succeeds but Firebase Auth deletion fails, cloud sync stays paused and the user can re-authenticate and retry. See [the draft privacy policy](docs/legal/PRIVACY_POLICY.md). Its public URL and a monitored privacy contact address are release blockers; the draft is not yet a published legal notice.

## Account data

Firebase Spark may provide email/password and supported social sign-in, with Firestore storing only compact user records. Firestore is not used for music audio or the complete song catalogue. When Spark quotas are exhausted, sync pauses until reset; local personal data must remain usable. Keep the Firebase project off Blaze and do not deploy Cloud Functions.

## Development and verification

Use Flutter 3.50.1 stable (Dart 3.14):

    bash tool/bootstrap_android.sh
    flutter pub get
    dart run flutter_launcher_icons
    dart format lib test
    flutter analyze
    flutter test

Python catalogue tools:

    python -m pip install -r tool/catalog_ingestion/requirements.txt
    python -m unittest discover -s tool/catalog_ingestion/tests -v

The PostgreSQL importers and FastAPI service are portable research/engineering tools. They require a database you operate and are not part of the no-billing production deployment. Never set up a paid host or enable billing to run them.

## Build and release policy

Do not generate an APK/AAB while catalogue architecture and product acceptance work is in progress. Before release, AUREL must pass real-device playback, interruption/background/lock-screen, search, deduplication, user sync, accessibility, low-memory and battery tests. A successful CI run is not a substitute for Android device QA.

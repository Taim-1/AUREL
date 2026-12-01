# AUREL project structure

AUREL is organized by responsibility. Presentation code does not call provider APIs, provider adapters do not depend on Flutter widgets, and playback/download validation does not know how catalogue search is implemented.

```text
AUREL/
├── .github/workflows/             # Verification CI; release packaging deferred
├── assets/branding/               # Approved AUREL identity artwork
├── docs/
│   ├── architecture/              # Project, catalogue, rights and ranking contracts
│   ├── branding/                  # Approved visual reference
│   └── setup/                     # Firebase and credential setup
├── functions/src/                 # Legacy token-broker source; not deployed in the $0 baseline
├── lib/
│   ├── core/theme/                 # Fixed Champagne Noir design system
│   ├── data/
│   │   ├── catalog/
│   │   │   ├── artist_catalog.dart
│   │   │   ├── catalog_identity.dart
│   │   │   ├── catalog_ranking.dart
│   │   │   ├── local_track_priority.dart
│   │   │   └── music_catalog_service.dart
│   │   │   └── providers/          # Isolated official catalogue adapters
│   │   ├── models/                 # Track, playlist, licence and lyrics models
│   │   ├── repositories/           # Local library and user-state persistence
│   │   └── services/               # Playback, verified downloads, account, lyrics and sync
│   ├── presentation/
│   │   ├── screens/                # Home, Search, Artist/Album, Library, Player, Downloads
│   │   ├── widgets/                # Shared artwork, player and list components
│   │   └── app_shell.dart
│   ├── app.dart
│   └── main.dart                   # Dependency composition and startup
├── platform/android/               # Reviewed Android manifest, activity and resources
├── tool/bootstrap_android.sh       # Generate Gradle project and apply AUREL Android files
├── test/                            # Model, catalogue, rights and service tests
├── firestore.rules
├── firebase.json
└── pubspec.yaml
```

## Dependency direction

- Presentation depends on the controller and models; it never calls a catalogue API directly.
- `AurelController` coordinates user actions, download preparation, queue preparation, and local state.
- `MusicCatalogService` coordinates adapters, error isolation, canonical identity, deduplication, source eligibility, and ranking.
- `CatalogIdentity` owns cross-source recording matching and is covered by unit tests.
- `ArtistCatalog` creates deterministic artist-track and album groupings from catalogue metadata; it never invents discography details.
- `LocalTrackPriority` prefers a validated AUREL-managed download only when the saved track retains its own eligible source and licence evidence.
- Each provider adapter converts one official external API into the shared `Track` model.
- Repositories own persistence. Provider adapters never write to user libraries.
- `PlaybackController` rejects ineligible tracks even if a future caller bypasses presentation/controller guards.
- `DownloadService` validates the provider, exact media file, redirect hosts, response MIME/signature, private destination, and saved-file integrity.
- Audio is never stored in Firebase, Cloudflare D1, or the remote metadata index.

## Adding a catalogue source

1. Create one adapter in `lib/data/catalog/providers/`.
2. Normalize results to `Track`, including stable recording identity, full media URL, download URL, creator, source page, exact licence, and attribution.
3. Mark metadata-only and preview-only items as non-playable.
4. Require the exact same full media file for streaming and downloading.
5. Restrict provider hosts and every redirect; do not allow arbitrary HTTPS destinations.
6. Add parser, licence, failure, pagination, download, local-restore, and identity tests.
7. Add the source to the playable/downloadable allowlist only after its current terms explicitly permit both full in-app playback and offline copies for AUREL's intended use.
8. Keep provider identity internal. Required creator/licence attribution remains available in track details.

## Local media boundary

AUREL does not provide a phone-wide music browser and does not request Android audio-library permissions. It does not query MediaStore or scan unrelated phone folders. User-selected eligible recordings are saved only in AUREL's private Downloads directory after full-file validation. A local path or legacy `isDownloaded` flag is not rights proof.

The current provider allowlist, item-level evidence checks, download validation, and source caveats are specified in `DOWNLOAD_FIRST_CATALOG_POLICY.md`.

## Verification and release

GitHub Actions validates Firebase token-broker TypeScript source, Python catalogue-ingestion tests, the remote catalogue API container, Worker tests, Dart formatting, Flutter analysis, and Flutter tests. It does not build or publish a release APK/AAB. Release packaging remains deferred until all provider permissions are reviewed and real Android-device playback/download acceptance tests pass.

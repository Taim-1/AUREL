# AUREL project structure

AUREL is organized by responsibility. Presentation code does not call provider APIs, provider adapters do not depend on Flutter widgets, and playback does not know how catalogue search is implemented.

```text
AUREL/
├── .github/workflows/             # Verification CI; release packaging deferred
├── assets/branding/               # Approved AUREL identity artwork
├── docs/
│   ├── architecture/              # Project, catalogue and ranking contracts
│   ├── branding/                  # Approved visual reference
│   └── setup/                     # Firebase and credential setup
├── functions/src/                 # Server-side short-lived catalogue tokens
├── lib/
│   ├── core/theme/                 # Fixed Champagne Noir design system
│   ├── data/
│   │   ├── catalog/
│   │   │   ├── artist_catalog.dart
│   │   │   ├── catalog_identity.dart
│   │   │   ├── catalog_ranking.dart
│   │   │   ├── local_track_priority.dart
│   │   │   └── music_catalog_service.dart
│   │   │   └── providers/          # One isolated adapter per catalogue
│   │   ├── models/                 # Track, playlist and lyrics models
│   │   ├── repositories/           # Local library and user-state persistence
│   │   └── services/               # Playback, lyrics, account, cloud data codec and legacy save guard
│   ├── presentation/
│   │   ├── screens/                # Home, Search, Artist/Album, Library, Player, Listening History
│   │   ├── widgets/                # Shared artwork, player and list components
│   │   └── app_shell.dart
│   ├── app.dart
│   └── main.dart                   # Dependency composition and startup
├── platform/android/               # Reviewed Android manifest, activity and resources
├── tool/bootstrap_android.sh       # Generate Gradle project and apply AUREL Android files
├── test/                            # Model, catalogue identity/grouping and service tests
├── firestore.rules
├── firebase.json
└── pubspec.yaml
```

## Dependency direction

- Presentation depends on the controller and models; it never calls a catalogue API directly.
- `AurelController` coordinates user actions and local state.
- `MusicCatalogService` coordinates adapters, error isolation, canonical identity, deduplication and ranking.
- `CatalogIdentity` owns cross-source recording matching and is covered by unit tests.
- `ArtistCatalog` creates deterministic, tested artist-track and album groupings from catalogue metadata; it never invents discography details.
- `lib/data/catalog/local_track_priority.dart` remains as compatibility code for legacy local records. Startup clears legacy managed audio; the current streaming-only product does not create new downloads or select an offline copy.
- Each provider adapter converts one external API into the shared `Track` model.
- Repositories own persistence. Provider adapters never write to user libraries.
- Playback, account, lyrics and cloud-library sanitization services remain independent from catalogue adapters. The legacy download service only blocks permanent saves and removes old managed files.

## Adding a catalogue source

1. Create one adapter in `lib/data/catalog/providers/`.
2. Normalize results to `Track`, including real recording ID/ISRC, duration, artwork, licence, attribution and playback capability.
3. Mark metadata-only and preview-only items as non-playable. Never invent a stream URL.
4. Store item-level offline-rights evidence only for audit; permanent audio saving is disabled in the current product.
5. Add the adapter to `MusicCatalogService` and dependency composition in `main.dart`.
6. Add parser, licence, failure, pagination and identity tests; update catalogue documentation.
7. Keep provider identity internal. Required creator/licence attribution remains available in track details.
8. Verify official API access, Android app terms, rate limits and current playback/download rights before enabling it.

## Streaming-only boundary

AUREL does not provide a phone-wide music browser and does not request Android audio-library permissions. It does not query MediaStore or scan folders. Audio streams from an authorized provider after Play; only short in-memory buffers and bounded metadata/artwork caches are allowed. Permanent audio saving and app-managed offline caches are disabled. The former Downloads screen is Listening History.

## Verification and release

GitHub Actions validates the optional Firebase token-broker TypeScript source, Python catalogue-ingestion tests, the remote catalogue API Docker image, Dart formatting, Flutter analysis and Flutter tests. It does not build or publish an APK/AAB. Release packaging is deferred until provider rights review and real Android-device acceptance testing are complete.

# AUREL account and personal-library sync — Firebase Spark only

**Billing rule:** keep the AUREL Firebase project on the no-cost Spark plan. Do not add a billing account, switch to Blaze, deploy Cloud Functions, or enable any paid Google Cloud service.

## Supported responsibilities

Firebase is used only for:
- Email/password and Google account authentication.
- A user-selected AUREL username.
- Compact personal data: favourites, playlists and a bounded recent-listening history.
- Restoring personal-library metadata after reinstall or signing in on another device.

Firebase is not used for:
- The global music catalogue or 100-million recording index.
- Audio files, audio streaming, artwork hosting or permanent audio cache.
- Provider token brokering through Cloud Functions or other paid backend services.
- Background jobs, large-scale ingestion or analytics pipelines.

## Firebase project setup

1. Use the existing AUREL Firebase project.
2. Confirm its Android app package is com.aurel.aurel.
3. In Authentication, enable Email/Password and Google.
4. Create the Cloud Firestore database using the Standard edition.
5. Keep the project on the Spark plan. Do not link a Google Cloud billing account.
6. Apply the repository's firestore.rules rules.
7. Add the SHA-1 and SHA-256 fingerprints for the actual Android signing certificate under Project settings → Your apps → AUREL Android. A debug fingerprint and a release fingerprint are different.
8. Configure the Google OAuth Web application client ID required by the Google Sign-In Flutter SDK.

The Spark plan provides no-cost authentication options and a limited Firestore quota. Current Firestore Spark limits are 1 GiB stored data, 50,000 document reads/day, 20,000 writes/day, 20,000 deletes/day and 10 GiB monthly outbound transfer. These are usage ceilings, not unlimited capacity.

When Firestore reaches its Spark quota, cloud reads/writes can be unavailable until the quota resets. AUREL must preserve local user data, queue or pause sync safely, surface a clear sync status and never prompt the user to enable paid billing.


## Flutter runtime configuration

The Dart account service initializes Firebase using explicit `String.fromEnvironment` values. The presence of `google-services.json` by itself does **not** populate these Dart values in this project. Supply the Firebase Android app configuration and Google OAuth Web client ID at Flutter run/build time.

Retrieve the values from Firebase Console → Project settings → Your apps → AUREL Android and from the Google OAuth Web application client configuration. The Firebase API key, App ID, Project ID and Messaging Sender ID are client configuration identifiers; do not use a service-account JSON/private key or provider secret here.

For local development, set shell environment variables without writing the values into source files, then run:

    flutter run \
      --dart-define=AUREL_FIREBASE_API_KEY="$AUREL_FIREBASE_API_KEY" \
      --dart-define=AUREL_FIREBASE_APP_ID="$AUREL_FIREBASE_APP_ID" \
      --dart-define=AUREL_FIREBASE_PROJECT_ID="$AUREL_FIREBASE_PROJECT_ID" \
      --dart-define=AUREL_FIREBASE_MESSAGING_SENDER_ID="$AUREL_FIREBASE_MESSAGING_SENDER_ID" \
      --dart-define=AUREL_GOOGLE_SERVER_CLIENT_ID="$AUREL_GOOGLE_SERVER_CLIENT_ID"

The same `--dart-define` arguments are required for a future local release build. Do not commit the values, put them into Dart constants, upload a service-account private key, or paste them into chat. When any required Firebase value is absent, AUREL deliberately keeps cloud account sync disabled and continues in local guest mode.

`google-services.json` can remain in the local Android project if native Firebase plugins require it, but it does not replace these compile-time Dart definitions. Google Sign-In also needs the correct SHA-1/SHA-256 fingerprint for the actual signing certificate; the GitHub Actions debug certificate fingerprint is not the same as a local or future release signing certificate.

## Firebase CLI deployment

The repository's firebase.json intentionally includes Firestore rules only. Deploy only those rules:

    firebase deploy --only firestore:rules

Do not run a general deployment command that might publish optional backend services. No Firebase Functions source or provider-token broker is part of the active AUREL app. Cloud Functions deployment requires Blaze billing and is outside the permanent-free architecture.

## GitHub Actions configuration

The Android verification workflow can read the following non-secret Firebase client configuration values from repository Actions secrets when needed:

- AUREL_FIREBASE_API_KEY
- AUREL_FIREBASE_APP_ID
- AUREL_FIREBASE_PROJECT_ID
- AUREL_FIREBASE_MESSAGING_SENDER_ID
- AUREL_GOOGLE_SERVER_CLIENT_ID

These values must not include a service-account private key, provider client secret, or private signing key. Never paste secret values into GitHub issues, code, screenshots or chat.

## Firestore data model

Private data remains scoped under the signed-in user's UID:

    users/{uid}
      username
      lastLibrarySyncAt

    users/{uid}/library/favorites/items/{trackKey}
      track
      sortOrder

    users/{uid}/library/recentlyPlayed
      schemaVersion: 3
      tracks: up to 100 sanitized recent track records
      updatedAt
      legacyItemsPurgedAt (migration marker)

    users/{uid}/library/playlists/items/{playlistKey}
      id
      name
      trackCount
      sortOrder
      schemaVersion
      updatedAt

    users/{uid}/library/playlists/items/{playlistKey}/tracks/{trackKey}
      track
      sortOrder

Do not store audio bytes, local paths, offline download URLs, signed/expiring playback or artwork URLs, provider access tokens, or a full catalogue record in user documents. A public HTTPS playback reference may be retained only for an allowlisted source when its terms permit it; Provider URLs with credential or expiry query parameters are stripped. Recent history is compacted into one document, capped at 100 records and 700 KiB; legacy per-track history documents are removed once during migration. Playlist tracks belong in a subcollection rather than a growing array in one Firestore document.

The rules allow a signed-in user to access only documents under their own UID. Review firestore.rules before any production release. App Check and abuse controls should be evaluated without enabling paid products.

## Account recovery and offline behavior

A user signs in with the same Firebase account after reinstall. AUREL restores the username, favourites, playlists and recent-listening metadata within available Spark quotas. Audio bytes are not uploaded to Firestore and are not restored from the cloud.

The app must continue to allow local playback controls and local personal-library access when Firebase is unavailable. Cloud sync failure must not clear or overwrite newer local changes. Conflict handling and retry behavior must be covered by tests before claiming reliable multi-device sync.

## Music metadata integrations

The free baseline uses public, anonymous or user-configured metadata endpoints only where their current terms permit:

- Openverse uses anonymous search for discovery metadata. Its licence fields are not proof of rights and its results never become playable audio in AUREL.
- Internet Archive and Wikimedia Commons use public metadata APIs. Exact item rights, source URL, attribution and same-file download eligibility are validated before audio can play.
- MusicBrainz and ListenBrainz provide metadata and popularity evidence only; they do not supply recording rights.
- Last.fm is disabled until all current non-commercial, attribution, linking and caching requirements are approved.
- Jamendo and Audius have been removed from the active application; no requests or audio adapters are wired into the catalogue.
- SoundCloud, Spotify and Apple Music are removed from the application; there is no provider-token broker.
- Internet Archive and Wikimedia Commons are the only currently enabled audio adapters. Both require exact item-level rights, attribution, source-page and same-file download checks.
- Openverse is discovery metadata only. MusicBrainz and ListenBrainz supply identity/popularity metadata only; they never authorize playback or downloads.
- Dogmazic and ccMixter remain candidate sources only. They must not be enabled until their current API exposes exact per-item rights, attribution and complete-file download behavior compatible with AUREL's policy.

Firebase Cloud Functions are not part of AUREL's Spark-only deployment. Do not add a paid token proxy or enable another provider without a documented no-billing design and current third-party permission covering AUREL's exact use.

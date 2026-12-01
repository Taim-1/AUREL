# AUREL remote catalogue and download-first playback model

AUREL is a cloud-assisted, provider-federated music catalogue. The phone requests small metadata pages and obtains audio only from an approved provider for an exact recording/version. AUREL does not download a global catalogue or store audio in the cloud.

## Non-negotiable product rules

- Every recording that AUREL can play must also have a full-file download path inside AUREL.
- The stream URL and download URL must identify the exact same audio file. A different file on the same host is not sufficient.
- The stream host, download host, and every redirect must remain within the selected provider's approved delivery infrastructure.
- The selected item must carry an accepted item-level rights declaration and source page. Unknown, unsupported, preview-only, metadata-only, stream-only, non-commercial, or no-derivatives items fail closed.
- A local path or `isDownloaded` flag alone never grants playback. The downloaded item must retain its eligible provider/licence evidence and pass saved-file validation.
- The user may stream an eligible track before choosing Download. The Downloads screen contains only complete, validated files saved by the user in AUREL's private app storage.
- Never bulk-download a catalogue or upload audio to Firebase, Cloudflare, or the metadata index.
- One result per verified recording identity, while genuine versions such as live recordings, remixes, acoustics, and remasters remain distinct.

See `DOWNLOAD_FIRST_CATALOG_POLICY.md` for the authoritative provider and licence allowlist.

## Current conditional audio allowlist

- **Internet Archive:** an exact public audio item, its original item page, a supported item-declared CC BY, CC BY-SA, CC0, or Public Domain Mark status, and a public audio file. Its rights information may be uploader-supplied and is not a guarantee of ownership.
- **Wikimedia Commons:** a direct HTTPS audio file from `upload.wikimedia.org`, its individual file page on `commons.wikimedia.org`, and an accepted item-level CC BY, CC BY-SA, CC0, or Public Domain Mark declaration.

These technical checks do not certify that an uploader owns all rights in a recording. The UI must retain the individual source page, creator/attribution, and licence details.

## No-billing backend

- Flutter keeps provider adapters, search aggregation, identity-aware deduplication, pagination, playback, download validation, and user experience.
- Cloudflare Workers Free hosts lightweight AUREL-owned APIs and never proxies audio.
- Cloudflare D1 Free is a bounded metadata index/cache. It is not an audio host and cannot be called a 100-million-recording index until populated and measured.
- Firebase Spark is limited to authentication and compact personal-library sync. Firestore is not the music catalogue and never stores audio.
- Firebase Cloud Functions and hosted PostgreSQL are excluded from the permanent-free baseline.
- Provider discovery remains direct from official provider APIs under each source's terms and request limits.

## D1 metadata API contract

The Worker uses an optional binding named `CATALOG_DB`. If it is absent, catalogue endpoints return HTTP 503 and the app continues using its direct provider adapters.

- `GET /v1/catalog/stats` returns the actual row counts and snapshot information for the bounded D1 subset; it never labels that subset as a global count.
- `GET /v1/catalog/search?q=...` returns MusicBrainz recording metadata, valid MBIDs/ISRCs, and an opaque query-bound cursor.
- `GET /v1/catalog/popular?window=all_time|30d|90d` returns metadata joined to aggregated ListenBrainz community counts.
- All D1 results are metadata-only. They never include an audio URL, licence grant, or Play capability.
- A separate approved provider must match the exact recording and prove both playback and download eligibility before AUREL can use its audio.
- D1 stores only CC0 MusicBrainz core metadata and aggregate ListenBrainz statistics; no individual listen history, raw listen events, or audio.
- Schema: `cloud/worker/migrations/0001_catalog.sql`.
- Deployment steps and quotas: `cloud/worker/DEPLOYMENT.md`.

The database is optional and its binding, deployment, ingestion, and population must be verified separately. A migration or working API is not evidence that the index is populated or that a 100-million count exists.

## Identity and popularity

- Use valid MusicBrainz Recording MBIDs first, then valid ISRCs, followed by cautious title/credited-artist/duration matching.
- Canonical representative mappings roll up popularity only; they do not erase original recording IDs or genuine alternate versions.
- ListenBrainz counts describe its public contributing community, not worldwide music streams.
- Keep provider records, unique metadata recordings, release-track appearances, popularity-backed recordings, download-eligible playable recordings, and validated local downloads as separate counters.
- Every currently playable online recording is also download-eligible. Do not claim that metadata count equals playable/downloadable library size.

## Failure behavior

- One provider failing must not cancel successful results from others.
- Respect per-source rate limits, pagination, attribution, caching, retention, and deletion rules.
- Apply bounded parallelism, timeouts, cancellation, and pagination.
- If a free cloud quota is exhausted, pause the cloud-only feature and keep the local player and personal data available.
- Never fall back to paid hosting, paid APIs, or automatic billing.
- Never show a Play action for an unavailable, metadata-only, or non-downloadable recording.

## Deployment status

The Worker source and D1 migration are implemented and covered by CI tests. The Worker and D1 database are not yet verified as deployed and populated. No production PostgreSQL database or complete MusicBrainz/ListenBrainz ingestion is confirmed. The 100-million metadata target is unmet, and the legal download-capable catalogue is a separate, smaller set.

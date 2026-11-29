# AUREL remote catalogue and streaming model

AUREL is a cloud-assisted, provider-federated music catalogue. The phone requests small result pages and plays audio only from a source that authorizes that exact recording/version. The app does not download a global catalogue or store streamed audio permanently.

## Product rules

- One result per verified recording identity, regardless of how many providers list it.
- Preserve genuine alternate recordings such as live performances, remixes, acoustic recordings and remasters when they are distinct.
- Metadata-only catalogue entries never receive an active Play action.
- The source must authorize the exact in-app playback route. Metadata access is not a playback license.
- Permanent audio saving is disabled. Short player buffers are allowed; AUREL must not create durable audio files or a permanent offline cache.
- The phone keeps only compact personal data and bounded metadata/artwork cache.

## No-billing backend direction

The production direction is documented in FREE_ONLY_CLOUD_ARCHITECTURE.md.

- Flutter keeps the provider adapters, search aggregation, identity-aware deduplication, pagination, player and user experience.
- Cloudflare Workers Free is the intended edge layer for AUREL-owned lightweight endpoints, not an audio relay or a host for the complete music database.
- Cloudflare D1 Free may be used for small bounded operational metadata/cache only, never as a 100-million-record database.
- Firebase Spark is limited to account identity and compact user-library synchronization. Firestore is not the music catalogue.
- Firebase Cloud Functions and hosted PostgreSQL are excluded from the permanent-free deployment.
- Public source catalogues remain at their providers. AUREL searches each approved source under its own rate limits and cache rules.

## Existing remote PostgreSQL prototype

The repository contains tool/catalog_ingestion/catalog_api.py, a read-only FastAPI metadata API, PostgreSQL schema and MusicBrainz/ListenBrainz importers. These are portable engineering and CI-tested tools. They demonstrate secure bulk import, MusicBrainz identity handling, keyset pagination and community popularity aggregation.

They are **not deployed as the permanent-free production backend**. Hosting PostgreSQL, importing the complete dumps and operating the API require storage, compute, backups and network capacity not provided by the current no-billing plan. Do not configure a paid database or activate billing to make this prototype run.

lib/data/catalog/aurel_remote_catalog_service.dart remains an optional client for that prototype and returns metadata-only tracks. It is not proof that a production index or 100-million dataset exists.

Cloud user-library data is sanitized by `CloudTrackCodec`: it never stores audio bytes, local paths, offline download URLs, provider authorization headers, OAuth-bound SoundCloud streams, or signed/expiring URLs. Public HTTPS playback references are retained only for the explicit provider allowlist and only where the provider's terms permit it. Artwork and source-page URLs with token/expiry parameters are removed. Recent history is stored in one compact document (up to 100 records and 700 KiB), with legacy per-track documents purged once.

## ListenBrainz popularity identity

ListenBrainz popularity is grouped by the active MusicBrainz canonical-recording redirect snapshot for all-time, 30-day and 90-day rankings. The source recording MBIDs and recording rows are not rewritten. A canonical popularity result includes a diagnostic source-variant count, which describes how many source recording IDs contributed to that one community-popularity row; it is not an additional song count.

The ranked API returns the canonical representative MBID once, then joins that representative to the active MusicBrainz metadata snapshot. If no canonical snapshot is loaded, each source MBID remains its own popularity group. The ranking is still only ListenBrainz public-community activity, not global streaming counts.

## Data layers and counters

Keep separate:
- provider records;
- verified unique recording identities;
- unresolved identity candidates;
- popularity-backed recordings;
- currently playable unique recordings;
- records with explicit offline rights (audit only).

Only the verified unique recording counter can be measured against the 100-million objective. Follow UNIQUE_RECORDING_COUNTING.md for matching, provenance and acceptance rules.

## Failure behavior

- One provider failing must not cancel successful results from other providers.
- Respect each source's rate limits and cache terms.
- Apply bounded parallelism, timeouts, cancellation and pagination.
- If free cloud quotas are exhausted, pause the cloud-only feature and keep the local player and already-saved personal data available.
- Never fall back to paid hosting, paid APIs or automatic billing.
- Never claim that an unavailable or metadata-only record can be played.

## Deployment status

The Cloudflare Worker and D1 cache are not yet implemented or deployed. No production PostgreSQL database is configured. No MusicBrainz/ListenBrainz dump has been imported into a production catalogue. The 100-million target is not reached.

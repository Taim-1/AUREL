# AUREL remote catalogue and streaming model

AUREL is a cloud-assisted, provider-federated music catalogue. The phone
requests small pages and plays audio only from a source that authorizes the
exact recording/version. The app does not download a global catalogue or store
streamed audio permanently.

## Product rules

- One result per verified recording identity, regardless of provider copies.
- Preserve genuine alternate recordings such as live performances, remixes,
  acoustic recordings and remasters when evidence establishes they are distinct.
- Metadata-only catalogue entries never receive an active Play action.
- The source must authorize the exact in-app playback route. Metadata access is
  not a playback license.
- Permanent audio saving is disabled. Short player buffers are allowed; AUREL
  must not create durable audio files or a permanent offline cache.
- The phone keeps only compact personal data and bounded metadata/artwork cache.

## No-billing backend

- Flutter keeps provider adapters, search aggregation, identity-aware
  deduplication, pagination, the player and user experience.
- Cloudflare Workers Free is the edge gateway for lightweight AUREL-owned APIs.
- The Worker implements health and manifest endpoints plus optional
  D1-backed /v1/catalog/search and /v1/catalog/popular endpoints.
- Cloudflare D1 Free is strictly a bounded CC0 metadata index/cache. Its
  allocation cannot hold the full 100-million-record index with useful fields
  and indexes.
- Firebase Spark is limited to account identity and compact user-library sync.
  Firestore is not the music catalogue.
- Firebase Cloud Functions and hosted PostgreSQL are excluded from the
  permanent-free deployment.
- Official provider catalogues remain at their providers; Flutter continues
  direct provider discovery under source-specific terms and request limits.

## D1 metadata API contract

The Worker requires an optional binding named CATALOG_DB. If it is absent,
catalogue endpoints return HTTP 503 and the app can continue using its direct
provider adapters.

- GET /v1/catalog/stats returns the real row counts and snapshot information
  for the bounded D1 subset; it never labels that subset as a global count.
- GET /v1/catalog/search?q=... returns MusicBrainz recording metadata,
  valid MBIDs/ISRCs, and an opaque query-bound cursor.
- GET /v1/catalog/popular?window=all_time|30d|90d returns metadata joined
  to aggregated ListenBrainz community counts.
- Both endpoints return metadata-only results with no stream URL or Play
  capability. A provider adapter must independently match the recording and
  verify playback rights before it can become playable.
- D1 stores only CC0 MusicBrainz core metadata and aggregate ListenBrainz counts.
  It does not store individual ListenBrainz users, raw listen events or audio.
- Schema is in cloud/worker/migrations/0001_catalog.sql.
- Deployment steps and quotas are in cloud/worker/DEPLOYMENT.md.

The database is optional and not yet bound/deployed/populated. A working API
implementation is not proof of an imported catalogue or a 100-million count.

## Existing PostgreSQL research prototype

The repository retains tool/catalog_ingestion/catalog_api.py, PostgreSQL
schema and MusicBrainz/ListenBrainz importers as portable engineering tools.
They demonstrate signed/checksummed imports, snapshot handling, canonical
identity and keyset pagination. They are not deployed as the permanent-free
production backend. Do not activate billing or provision paid hosting to run
them.

## Identity and popularity

- Use MusicBrainz Recording MBIDs first, then valid ISRCs and cautious
  title/credited-artist/duration matching, following
  UNIQUE_RECORDING_COUNTING.md.
- Canonical representative mappings are used only for popularity roll-up;
  they do not erase original recording IDs or genuine alternate versions.
- ListenBrainz statistics describe its public contributing community, not all
  worldwide music streams.
- Keep provider records, verified unique recordings, unresolved candidates,
  popularity-backed recordings and playable recordings as separate counters.

## Failure behavior

- One provider failing must not cancel successful results from others.
- Respect each source's rate limits and cache terms.
- Apply bounded parallelism, timeouts, cancellation and pagination.
- If a free cloud quota is exhausted, pause the cloud-only feature and keep the
  local player and personal data available.
- Never fall back to paid hosting, paid APIs or automatic billing.
- Never claim that an unavailable or metadata-only record can be played.

## Deployment status

The Worker source and D1 migration are implemented and covered by CI tests.
The Worker and D1 database are not deployed or populated. No production
PostgreSQL database is configured. No complete MusicBrainz/ListenBrainz snapshot
has been imported into a production catalogue. The 100-million target remains
unmet.

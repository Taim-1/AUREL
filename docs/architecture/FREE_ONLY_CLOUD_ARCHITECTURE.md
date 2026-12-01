# AUREL zero-billing cloud architecture

**Status:** Architecture decision for the no-payment product baseline  
**Reviewed:** 2026-11-29  
**Non-negotiable:** No credit card, no billing account, no trial-credit dependency, no automatic paid fallback.

## Decision

AUREL will use a small, stateless edge layer for AUREL-owned API behavior, official provider APIs for catalogue discovery and audio delivery, and Firebase Spark only for account identity and compact personal-library sync.

The free-tier cloud is not the music catalogue itself. Provider catalogues remain with their providers. AUREL fetches small pages when a user searches or browses, verifies track-level capability and rights, and merges recordings inside the app. It does not copy the providers' complete catalogues or audio files into AUREL infrastructure.

## Target topology

1. **Flutter Android client**
   - Keeps the approved AUREL interface, player, search aggregation, identity matching and pagination.
   - Requests only the visible page.
   - Uses bounded metadata/artwork cache.
   - Stores no cloud audio. User-selected, rights-eligible recordings may be saved only in AUREL private app storage after validation; no automatic catalogue downloads.
2. **Cloudflare Workers Free — AUREL edge gateway**
   - Provides AUREL-owned health and manifest endpoints, plus optional read-only D1-backed catalogue stats, search and community-popularity endpoints.
   - The optional D1 binding is a bounded CC0 MusicBrainz metadata subset with aggregate ListenBrainz popularity; it is not the global catalogue.
   - Does not proxy protected audio or pretend to own source catalogues.
   - Must not become a fan-out point for every provider if doing so would breach subrequest, CPU or rate limits. Direct provider adapters remain available for sources whose terms and request policy allow client access.
3. **Cloudflare D1 Free — optional small operational index/cache**
   - May hold a bounded CC0 MusicBrainz recording metadata subset and aggregate ListenBrainz popularity rows for the Worker read-only endpoints.
   - The schema and API are implemented. A bounded local exporter can create a manual popularity-first SQL snapshot from an already-imported active PostgreSQL MusicBrainz/ListenBrainz snapshot; it defaults to 10,000 rows and a 100 MiB estimated storage cap. It is not automatic and has not been run against or deployed to a production D1 database. Applying the migration alone still creates an empty database.
   - Must not be represented as storage for 100 million complete recording records.
   - Current free account limit: 10 databases, 500 MB per database and 5 GB total account storage. Free D1 is intended for prototyping and experimentation; it is not a 100-million-record production database.
4. **Firebase Spark — user accounts and personal data**
   - Keep email/password and supported social authentication.
   - Firestore holds only compact user data: username, favourites, playlist metadata/tracks and a bounded recent-history list.
   - Free Firestore quota: 1 GiB stored data, 50,000 document reads/day, 20,000 writes/day, 20,000 deletes/day and 10 GiB monthly outbound transfer.
   - Firestore is not the music index and must never store audio.
   - When Spark quota is exhausted, cloud sync pauses/degrades until quota reset; local app functionality remains available.
5. **Official music providers**
   - Supply search metadata and, for the current two approved sources only, full-file audio delivery when item rights allow.
   - Keep the provider-owned catalogue and audio at the source; AUREL downloads only the exact user-selected file to private device storage.
   - Every playable result must also have a full-file download path. A metadata match alone never enables Play.

## Explicitly excluded from the zero-billing baseline

- Firebase Cloud Functions: deploying them requires the Blaze billing plan and they are not part of the active app. The token broker and SoundCloud, Spotify, Apple Music, Jamendo and Audius integrations have been removed from the active Flutter composition.
- Hosted PostgreSQL or any database requiring a paid instance, credit card, trial credits or an attached billing account.
- R2 or any object-storage bucket for music audio. AUREL does not re-host commercial audio.
- Paid serverless fallback, automatic plan upgrades, or paid usage after a quota is reached.
- Using a personal computer, phone or home network as production hosting.

The existing PostgreSQL importers and FastAPI API are retained as portable engineering/research tools and CI-tested components. They are **not** the production deployment for the permanent-free architecture. Do not run the large imports into an unapproved hosted database.

## Capacity rules and graceful degradation

The official free-tier limits reviewed on 2026-11-29 include:

| Service | Free limit relevant to AUREL | Design response |
|---|---:|---|
| Cloudflare Workers | 100,000 requests/day; 10 ms CPU/request; 50 subrequests/request | Cache small safe responses, validate input, avoid provider fan-out, return clear 429/503 when exhausted |
| Cloudflare D1 | 10 databases/account; 500 MB/database; 5 GB/account; 50 D1 queries per Worker invocation | Operational cache only; indexed queries; do not store the full catalogue |
| Firebase Firestore Spark | 1 GiB; 50,000 reads/day; 20,000 writes/day; 20,000 deletes/day; 10 GiB egress/month | Sync small user data, batch writes, pause cloud sync at quota, preserve local changes |

Free-tier quotas and vendor terms can change. Re-check official terms before deployment and periodically afterward. AUREL must never switch to a paid plan automatically. No one should attach a billing account to the Firebase project or enable a paid Cloudflare plan for AUREL.

## 100-million unique recordings: hard feasibility boundary

A 100-million-recording target is not achievable by placing complete metadata for every recording in the free D1/Firestore allocation described above. At 5 GB total D1 storage, the absolute average storage budget would be only about 50 bytes per recording for 100 million rows, before indexes, schema overhead, artist credits, release links, rights evidence, popularity aggregates or operational overhead. A useful searchable catalogue needs substantially more.

Therefore:

- The app will federate paginated search against legitimate source catalogues and retain only bounded cache data.
- AUREL may report an exact global unique count only when it has a complete, auditable set of canonical recording identities or source-published totals that can be reconciled without double-counting.
- Search-result totals, provider item counts, release-track appearances, listens, albums, and Wikidata item totals are not unique-song totals.
- If a verified 100-million full index later becomes a hard requirement, it requires a data host or provider that explicitly grants enough free storage and query capacity for that dataset. No such provider is currently established in this project. AUREL must not invent one or silently introduce payment.

The product can still offer a useful and growing multi-source catalogue under the free-only constraint. It must not claim that the 100-million target has been reached until the unique-identity evidence proves it.

## Operational safeguards

- Keep provider credentials out of Flutter source, Git and logs.
- Do not store audio bytes, audio URLs with durable authorization, user listen identities from public datasets, or private provider tokens in Firestore.
- Use request timeouts, bounded concurrency, pagination, cancellation, stale-response rejection and per-provider failure isolation.
- Respect source-specific rate limits and caching requirements; never place provider responses in a generic cache if that source's terms prohibit it.
- Keep metadata identity, popularity evidence, download eligibility, and playback eligibility as separate fields. For AUREL's current product, download eligibility is a prerequisite for playback.
- Allow user-initiated offline downloads only when the exact recording and provider terms allow it. Never bulk-mirror provider catalogues or upload audio to cloud storage.
- When a quota is reached, show an honest unavailable/degraded state. Never retry in a way that creates unexpected charges.

## Implementation status

- Implemented in Flutter: provider adapters, multi-source collection, conservative recording deduplication, popularity evidence, remote-catalogue client, per-source failure isolation and paginated results.
- Implemented as portable tools: MusicBrainz/ListenBrainz importers, PostgreSQL schema and read-only FastAPI metadata API; CI builds/tests these components.
- Implemented but not deployed: Cloudflare Worker control plane in cloud/worker/, with /healthz, /v1/manifest, optional D1-backed /v1/catalog/stats, /search and /popular endpoints, CORS/security headers, conditional caching, Node tests and CI verification. The D1 binding is supplied only through a temporary deployment config; it is not committed to Git.
- Implemented as a local/manual tool: `tool.catalog_ingestion.d1_snapshot_exporter` exports a small CC0 MusicBrainz subset with ListenBrainz popularity aggregates under strict row, estimated-storage and SQL-statement caps. It requires an active PostgreSQL snapshot, is read-only against PostgreSQL, produces a local replacement SQL file, and never uploads or deploys data. It is not an automatic ingestion service.
- Not implemented/deployed: a populated production D1 index or automated scheduled ingestion. Provider federation in the Flutter app remains the active discovery path. The Worker never proxies audio.
- Not implemented/deployed: production Cloudflare D1 operational cache, production cloud database, complete 100-million index and global unique-count proof.
- Not enabled in the free-only baseline: Firebase Functions token broker and token-backed commercial catalogue integrations.
- Not claimed: production-scale capacity, 100 million imported recordings, or 100 million playable recordings.

## Official references

- Cloudflare Workers limits: https://developers.cloudflare.com/workers/platform/limits/
- Cloudflare D1 limits: https://developers.cloudflare.com/d1/platform/limits/
- Cloudflare D1 free-plan FAQ: https://developers.cloudflare.com/d1/reference/faq/
- Firebase pricing plans: https://firebase.google.com/docs/projects/billing/firebase-pricing-plans
- Firestore quotas: https://firebase.google.com/docs/firestore/quotas

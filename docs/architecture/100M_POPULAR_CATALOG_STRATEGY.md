# AUREL: 100-million-recording ambition, popularity first

## Product target

## Verified metadata-scale baseline (2026-11-29)

MusicBrainz's official statistics page reported **41,174,737 recording entities** and **59,310,516 release-track appearances**. These numbers must not be conflated: one recording can appear on multiple releases, and a release track is not automatically a unique recording identity. MusicBrainz alone therefore does not meet the 100-million unique-recording target.

The most useful bulk-ingestion path is the official MusicBrainz JSON Data Dumps, alongside the normalized PostgreSQL snapshot. The JSON files are JSONL and are refreshed twice weekly. Most entity content is CC0; the `annotation`, `genres`, `ratings` and `tags` fields are separately licensed CC BY-NC-SA 3.0 and must be excluded from AUREL's general-purpose commercial-compatible index. The official page notes that the standalone Recording JSON dump contains only standalone recordings; other recordings are embedded in Release entities. An importer must therefore consume both Recording and Release dumps, preserve MBIDs and deduplicate the embedded entries. Do not equate release-track appearances with unique recordings.

The CC0 core `mbdump.tar.bz2` PostgreSQL snapshot is also available and includes Artist, Release and Recording tables. MetaBrainz permits commercial use of CC0 data but strongly encourages financial support; this does not create playback rights for any sound recording. The snapshots have not yet been imported into AUREL. A production index requires a separate backend database, streaming import jobs, checksum/signature verification, idempotent upserts, incremental refresh and a reviewed storage/egress plan. Do not enable paid billing or create paid infrastructure without explicit approval.

The public MusicBrainz web API is rate-limited to one request per second per application/IP. It is suitable for targeted matching and lookup, not for harvesting tens of millions of entities. The API and bulk database are different ingestion paths; do not crawl the public API to simulate a dump.

ListenBrainz publishes public user-listen data under CC0, with full dumps about twice monthly and daily incremental dumps. This is a useful candidate for deriving an aggregate popularity signal by MusicBrainz Recording MBID, not for counting listen events as songs. AUREL should process it into aggregate per-recording counts only; it must not import user identities or expose individual listening histories. A published 2024 dataset analysis counted 876 million listens and 12.1 million recordings, demonstrating that millions of listens do not equal hundreds of millions of unique songs.

Wikidata contains more than 120 million items overall, but that is a general knowledge graph, not 120 million songs. Its CC0 data can enrich selected artist/work relationships, but the total item count must never be reported as a music catalogue count.

Openverse's audio-search API is valuable for live discovery and per-item license/attribution checks, but each query is bounded to the top 10,000 relevant/recent results. It must not be treated as an exhaustive bulk catalogue export.

ccMixter remains a candidate because it publishes a public query API for third-party/mobile apps. It stays disabled until AUREL verifies an actual response end-to-end: direct audio media endpoint, stable item identity, creator attribution, exact per-upload CC license and permitted playback. Never infer a stream URL from a metadata page.

Official references:

- MusicBrainz statistics: https://musicbrainz.org/statistics
- MusicBrainz database download and per-file licenses: https://musicbrainz.org/doc/MusicBrainz_Database/Download
- MusicBrainz data license: https://musicbrainz.org/doc/About/Data_License
- MusicBrainz API rate limits: https://musicbrainz.org/doc/MusicBrainz_API/Rate_Limiting
- Openverse API: https://api.openverse.org/v1/
- ccMixter Query API: https://license.ccmixter.org/query-api


AUREL's long-term ambition is to index up to 100 million distinct recording identities, with famous and demonstrably popular music ranked before obscure long-tail material.

This is an ambition, not a current catalogue-size claim or a promise that 100 million tracks can all be played in AUREL. Every screen and metric must distinguish:

1. **Indexed recordings** — unique recording metadata AUREL can identify and search.
2. **Popularity-backed recordings** — indexed recordings with a traceable chart, listening-statistics or provider-popularity signal.
3. **Download-eligible recordings** — full recordings whose exact source item, provider terms, and track-level rights allow a full-file download inside AUREL.
4. **Playable recordings** — the subset of download-eligible recordings whose stream URL identifies the exact same file, passes the provider-host checks, and is currently authorized for in-app playback.
5. **Available playable recordings** — playable and download-eligible recordings whose stream/download file passed a recent availability check.

Never add these counters together. Never call metadata-only results songs available to play.

## Why the existing app should not be deleted and restarted

The current code already has useful foundations: provider adapters, per-source failure isolation, identity-aware deduplication, alternate-source fallback, metadata-only protection, track-level license checks, and paginated search. Replacing the project would throw away working safety and identity rules without creating any new licensed catalogue.

The next work should evolve these foundations behind stable interfaces. A backend ingestion/index service can be added later without making the Flutter app responsible for crawling or retaining millions of records.

## Catalogue layers

### A. Recording identity index

- Use stable MusicBrainz recording MBIDs and ISRCs where supplied.
- Keep meaningful versions separate: live, remix, acoustic, remaster, radio edit, instrumental, demo and other explicit variants.
- Use title + credited artist + duration only as a conservative fallback match.
- Preserve provenance and source identifiers for every metadata field.
- Treat provider metadata licences and retention rules independently. Do not assume a public API grants bulk-download or permanent-storage rights.
- A large metadata database is not an audio library.

### B. Popularity evidence

Store each signal with its provenance instead of pretending that unrelated provider scores are directly comparable:

- provider and chart name;
- chart scope (global, country, genre, artist, or provider-only);
- rank position and chart size;
- observation time and applicable time window;
- source URL and any required attribution;
- whether the signal is a measured listening statistic, an editorial chart, or a provider-local ranking.

Use this evidence to create explicit tiers. Global and country chart matches should outrank provider-local discovery rankings. Provider-local popularity should never be described as worldwide fame. Unknown popularity must remain unknown; do not manufacture a score from a source's ordinal position and then label it global popularity.

ListenBrainz's site-wide all-time recording statistics are a useful seed, but its official documentation says it calculates only the top 1,000 all-time recordings. It cannot be the 100-million-recording source.

Last.fm can contribute additional chart metadata only when AUREL has the required approval and follows its attribution, caching and usage terms. Keep it disabled until then.

Apple Music charts are a potential popularity reference, but access and use are governed by Apple's developer authorization and content-use restrictions. Apple says its bulk feed is for publicly promoting Apple Music content in an app and prohibits using that feed for unrelated internal indexing or analysis. Do not repurpose it as a generic cross-platform ranking database.

### C. Authorized playback index

A metadata match may be connected to an audio candidate only when all of the following are true:

- the provider explicitly authorizes third-party in-app playback and full-file offline downloading for AUREL's intended use;
- the exact item is a complete recording, not a preview, sample, excerpt, purchase-only, or otherwise restricted file;
- the exact item-level rights declaration and source page are retained, and mandatory creator attribution is available;
- the stream URL and download URL identify the identical media file;
- the media host and every download redirect remain within the approved provider delivery infrastructure;
- the download service validates the full response, audio signature, and saved-file integrity before it marks the local item complete;
- the source remains available and the candidate is the same recording/version.

A famous recording with no authorized downloadable AUREL source remains indexed-but-unavailable. Never replace it with an unofficial upload, cover, remix, live version, or a different song to make the Play button work.

### D. Provider ingestion

- Use official APIs, documented bulk exports, or explicitly authorized feeds only.
- Follow per-provider rate limits, pagination, caching, attribution, retention, and deletion rules.
- Use cursor-based incremental ingestion where supported; do not repeatedly crawl the same pages.
- Make ingestion idempotent and resumable.
- Record provider errors and freshness separately from zero-result responses.
- Keep API secrets on a backend; never ship client secrets in Flutter.
- Do not enable paid billing, paid tiers, or paid developer accounts without explicit approval.

## Popularity-first ranking policy

Order candidates using this hierarchy:

1. download eligibility first (a stream-only or metadata-only result cannot become playable);
2. verified global or country chart evidence;
3. verified genre/artist chart evidence;
4. provider-local popularity (for example, Audius trending or Jamendo popularity);
5. relevant search order;
6. metadata completeness as a tie-breaker.

Within a tier, use actual chart rank, scope, and recency. Do not compare raw play counts from unrelated providers as if they shared the same measurement population. Do not assign arbitrary base scores that imply global popularity.

A chart-only metadata result can enrich a playable same-recording candidate through a verified MBID or ISRC match. It must not create an audio URL or become playable by itself.



### Remote ListenBrainz popularity feed

When ListenBrainz aggregates have been imported, the read-only catalogue API
can expose cursor-paginated metadata pages ranked by all-time, 30-day or
90-day public-community listen events. The feed joins each aggregate to the
active MusicBrainz Recording snapshot and carries the complete ISRC list for
cross-provider matching. The Flutter discovery aggregator may use this
metadata only to enrich the same recording returned by an approved playable
provider. A metadata-only result is never made playable by the popularity
count.

The visible provenance must remain "ListenBrainz public community". These
counts are not Spotify streams, not a worldwide population sample and not
additional song identities. Each recording still counts once after MBID/ISRC
deduplication.



### Pre-ranked popularity indexes for cloud discovery

The catalogue API reads indexed materialized views for all-time, 30-day and
90-day ListenBrainz public-community activity. The unique MBID indexes support
recording lookup, while composite rank indexes support stable top-list paging.
After a full or incremental ListenBrainz import, AUREL refreshes these views
concurrently; a daily refresh keeps rolling popularity windows current.
The source aggregate views remain authoritative. Materialized views are
query-serving snapshots, not additional recordings and not additional listens.

## Honest 100M measurement

The target dashboard must show at least:

- unique indexed recording identities;
- unique popularity-backed recording identities;
- unique currently download-eligible recording identities;
- unique currently playable recording identities (always a subset of download-eligible recordings);
- unique validated local download identities;
- unique playable/downloadable recordings with global/country chart evidence;
- percentage of chart-seed recordings matched to an authorized same-file download/playback source;
- duplicate and rejected-version counts;
- last successful refresh time by source.

Count a recording once, regardless of how many providers return it. Count distinct legitimate versions separately. Do not count albums, artists, metadata rows, preview clips, duplicate source copies, or API pages as songs.

## Practical delivery phases

1. **Stabilize popularity semantics:** chart provenance, scope, evidence tier and real rank are now represented separately in Track; provider-local ranks no longer masquerade as a shared global score. Home/Discover only shows playable recordings with a popularity signal.
2. **Build a trusted popular seed:** collect only chart/listening sources whose terms permit AUREL's intended public use; include multiple regions and genres when permitted.
3. **Resolve identities:** match seed entries to MBID/ISRC and preserve version distinctions.
4. **Resolve downloadable audio:** query providers that authorize both full in-app playback and a full-file offline copy for the exact recording; enable Play only after the same-file source/download checks pass.
5. **Expand long-tail metadata separately:** use licensed metadata sources for search coverage without allowing obscure records to flood Home.
6. **Scale ingestion only after measuring rights and cost:** estimate storage, database reads/writes, egress, provider quotas and refresh workloads before choosing infrastructure.


## Cloud-first catalogue: 100M records without filling the phone

The 100M goal is a remote recording index, not 100M audio files on every
device. AUREL must query the server only for the page the user needs, using
stable recording MBIDs, server-side indexes and cursor pagination. It must
never copy the entire catalogue to Android storage.

The remote index contains metadata and identity links. At search time, AUREL
requests a small page, merges identities with approved providers, and displays
metadata-only records without a Play action when no exact download-eligible
source exists. AUREL may stream an eligible file after the user presses Play,
but that exact file must also be downloadable under the same source permission.

The user-initiated Download action saves that exact full file into AUREL's
private Downloads directory after response, audio-signature, and file-integrity
validation. Browsing, searching, liking, and adding tracks to playlists do not
silently download audio. AUREL never downloads the whole catalogue. Metadata
and artwork caches remain bounded and are never used as audio caches.

The remote API and mobile adapter are implemented as foundations in
tool/catalog_ingestion/catalog_api.py and
lib/data/catalog/aurel_remote_catalog_service.dart. The app uses that
adapter only when AUREL_CATALOG_API_BASE_URL is configured. A populated
PostgreSQL database and a deployed HTTPS API are still required; no live
100-million catalogue is claimed by this integration.

A metadata index alone does not create the Spotify-sized playable catalogue.
Full-recording playback still requires provider approval and per-recording
rights, availability checks, and a resolver that returns a fresh authorized
stream at playback time. Spotify's developer platform itself restricts
streaming to Premium users and disallows commercial streaming integrations;
it is not a source that can simply be copied into AUREL.

## Current reality and release gate

There is no established free public API in the current AUREL integration set that grants rights to stream 100 million famous commercial recordings in a third-party app without ads, subscriptions, or licensing agreements. A 100-million metadata index and a 100-million legally playable library are different projects. Do not claim the latter unless provider contracts and track-level playback checks actually support it.

The no-cost baseline remains limited to sources whose current terms permit the intended use. If a provider's terms are unclear, disable that provider until reviewed. Do not scrape, bypass DRM, extract protected streams, use leaked credentials, or ingest unlicensed copies.


## Canonical recording mapping: optional popularity roll-up, not deletion

MetaBrainz publishes a CC0 canonical mapping twice a month. It maps each
MusicBrainz Recording MBID to a representative canonical Recording MBID and
canonical release. The mapping is built to group representative versions for
common uses such as recommendations. Its own documentation explicitly notes
that it can map singles, EP appearances, live recordings and remasters to the
same representative recording, and that canonical choices can change between
snapshots.

AUREL imports this mapping into a versioned table and uses it only to roll up
ListenBrainz community-listen events. It must not replace original Recording
MBIDs, erase alternate recording rows, provide playback permission, or
automatically classify a recording as the official studio version. The raw
unique-recording count and canonical representative-group count remain
separate metrics. Keep source variants accessible internally for identity and
version review.


## Track-level rights registry and progress dashboard

The ingestion schema separates provider-wide app permission from per-recording
permissions. A candidate is not considered playable unless its provider policy
has been explicitly approved for public mobile-app playback and full-file
offline downloading, the exact track has a documented rights basis, it is a
complete recording rather than a preview or sample, and availability was
verified in the last 24 hours. The same source item must provide the exact
stream/download media file, and both routes must pass the provider-host policy.
Rights evidence is rechecked within 90 days. Download eligibility is a
prerequisite for playback, not a separate optional capability.

AUREL stores stable provider item identifiers and rights/attribution evidence,
not expiring media URLs or access tokens. The provider adapter requests fresh
playback authorization at runtime. No policy is automatically approved by the
schema.

The \`aurel_catalog_target_progress\` view reports unique metadata recordings,
release-track appearances, ListenBrainz popularity-backed recordings,
canonical representative groups, provider copies, currently playable
recordings and currently downloadable recordings independently. These values
are intentionally not combined into one inflated total.


## Time-aware community popularity

The ListenBrainz importer stores all-time counts and a separate 90-day daily
aggregate. The daily input is derived from each listen's UTC Unix
`listened_at` timestamp, but the persisted record is only
(recording MBID, UTC calendar date, count). The importer does not store user
identities, precise timestamps or raw listen rows. Database views expose
30-day and 90-day per-recording counts independently from all-time counts.

Every snapshot is imported with an explicit UTC `window_end_date`. Daily
incrementals are applied in chronological order against the active full
snapshot. A replacement full snapshot resets the active base and makes
incremental counts attached to the previous base disappear from the active
views. Deleted listens may remain represented until the next complete full
snapshot, because ListenBrainz incremental dumps do not carry deletion records.

These measures are ListenBrainz public-community listen events, not worldwide
stream counts or commercial chart rankings. Use them as one signal for recency
and relative community interest, never as the only basis for calling a track
globally famous.


## Atomic MusicBrainz snapshot publication

Artist, Recording and Release dumps are imported into versioned staging tables
keyed by a single MusicBrainz snapshot ID. AUREL's public metadata views expose
only the active snapshot. The active pointer changes only in the same database
transaction that marks the final Release checkpoint complete, and only after
all three entity dump checkpoints have completed. A failed or interrupted
import therefore cannot replace the last complete catalogue with a partial
one. Snapshot IDs use the official sortable timestamp form and older snapshots
cannot roll back a newer active snapshot.

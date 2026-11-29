# AUREL music catalogue: no-cost source policy

This document describes the default provider configuration. A free API does not automatically mean that every recording may be embedded, streamed, or redistributed in a mobile app. AUREL only exposes a playable URL when the provider and the individual recording permit the intended use.

## Large-scale catalog sources reviewed (2026-11-29)

**Current AUREL product boundary:** AUREL is streaming-only. Provider download flags and licence terms may be recorded as rights evidence, but permanent audio saving, offline audio caches and the former Downloads UI are disabled. The in-app Downloads view is Listening History. Do not describe a source's download endpoint as an enabled AUREL feature.

### Discogs release metadata — research only, not enabled

Discogs has a large monthly release database export (artists, labels, master releases and releases), which could enrich edition/track-list metadata. Its release rows are release editions, not unique audio recordings; they must never be added directly to AUREL's unique-song count. Discogs also contains community-contributed records and images, so images and marketplace/user data require separate rights handling.

Current decision: **not integrated and not queried by AUREL**. Discogs' current API Terms state that access to its API and Content is not permitted for a person below the minimum age of consent in their jurisdiction (and specify 18 in the US). Since this project owner is under 18, do not create or use a Discogs API integration under their account. Any future use of a public data dump must be reviewed separately against the exact dump license and applicable age/contract terms by an eligible adult or organization before ingestion.

- Official API terms and CC0/restricted-data split: https://support.discogs.com/hc/en-us/articles/360009334593-API-Terms-of-Use
- Official Terms of Service and data-dump licensing distinction: https://support.discogs.com/hc/en-us/articles/360009334333-Terms-of-Service
- Public monthly dump index: https://data.discogs.com/

Do not use third-party mirrors or crawlers as a workaround for these restrictions. If later approved, import only the explicitly CC0 metadata fields, exclude user/marketplace data and images unless separately licensed, and map release track rows to recording identities with conservative matching.

### ccMixter Query API — candidate for licensed independent recordings

Status: **API and licensing model reviewed; not yet integrated or approved for playback in AUREL.**

The official ccMixter Query API is publicly callable by remote URL and explicitly describes third-party websites and mobile apps as intended use cases. It supports JSON output, upload search, numeric limit plus offset pagination, sorting by upload rank, and license filters. Its documented license codes include Attribution (by), NonCommercial (nc), ShareAlike (sa), NoDerivatives (nod) and Public Domain (pd). The API documentation also exposes links_by and links_by_lic views that include attribution/license information.

- API documentation: https://ccmixter.org/query-api
- Public API permission statement and rights-holder explanation: https://ccmixter.org/about
- Terms: https://ccmixter.org/terms

Integration gates:
1. Use the official Query API only; do not scrape HTML, use third-party downloaders, or work around anti-leech responses.
2. First run a small schema probe against f=json and documented dataview=links_by_lic; verify stable fields for upload ID, title, artist, source page, exact license URL, attribution and permitted media URL. The public docs describe dataview names and formats but do not fully specify a stable JSON schema for every field.
3. For the default AUREL catalogue, allow only individually verified CC BY or CC0/Public Domain recordings. CC BY-SA may be evaluated only after the app's redistribution/attribution obligations are designed. Exclude NC from any commercial-capable build, and exclude ND if AUREL transforms/remixes the audio. Never infer license from the site homepage or artist profile.
4. Persist the original upload ID, source page, license URL/version, attribution text, and retrieval time. Show attribution where required.
5. The API's limit is capped by the server's configured query limit (typically 100–200); use offset pagination politely and respect server limits. This is not a bulk dump and should not be advertised as millions of tracks.
6. Treat each upload as a separate source asset until matched to a MusicBrainz Recording MBID or manually reviewed. Title/artist similarity alone must not grant playback rights to a different recording.

Why it is useful: a small but focused source of independent Creative Commons music with a documented API and attribution metadata. It expands the legally playable independent catalogue; it does not materially solve the 100-million mainstream commercial catalogue target.

### MusicBrainz core database — primary metadata expansion candidate
### MusicBrainz JSON entity dumps — preferred ingestion format

MetaBrainz also publishes JSONL dumps twice weekly. These are easier to stream through a purpose-built importer than restoring a complete PostgreSQL mirror. Most entity data is CC0; the `annotation`, `genres`, `ratings` and `tags` fields are CC BY-NC-SA 3.0 and are not part of AUREL's baseline index.

Important import detail: the Recording JSON dump contains standalone recordings only. Recordings attached to releases are embedded in the Release dump. Consume both, use the MusicBrainz Recording MBID as the identity key and deduplicate by MBID; preserve release-track appearance separately. Do not add a second copy of an embedded recording just because the same MBID is in another source file.

- JSON dump schema and file semantics: https://musicbrainz.org/doc/Development/JSON_Data_Dumps
- MetaBrainz dataset formats and update schedule: https://metabrainz.org/datasets/postgres-dumps

### ListenBrainz public listens — aggregate popularity candidate

ListenBrainz's public listen data is published under CC0. Full listens dumps are published around twice per month, with incremental dumps daily. AUREL may derive a global aggregate count per MusicBrainz Recording MBID from the public records, but must not import or display individual users' listening histories or user identities. Listen events are evidence for popularity; they are not extra song records.

Use only aggregated per-recording statistics in AUREL's popularity index. Rebuild or reconcile aggregates against full snapshots because deleted listens are not fully represented in incremental dumps.

- Data downloads and CC0 status: https://listenbrainz.org/data/
- Dump layout and incremental caveats: https://listenbrainz.readthedocs.io/en/latest/users/listenbrainz-dumps.html


MusicBrainz publishes signed database snapshots. Its `mbdump.tar.bz2` core database contains Artist, Release and Recording entities and is released under CC0. The official live statistics page reported 41,174,737 recordings and 59,310,516 tracks on 2026-11-29. These are different entity types: a track is a position/appearance on a release, not necessarily a unique recording. AUREL must never present the 59.3m track rows as 59.3m distinct songs.

Only the core snapshot is CC0. Derived tags, ratings, annotations, statistics and several other supplementary dumps have separate CC BY-NC-SA terms. Do not silently include those files in a general-purpose index. The live replication feed is also CC BY-NC-SA. The public web service is free for non-commercial use and is limited to one request per second per application/IP, so it is for targeted lookups, not crawling tens of millions of entities. A scalable import would need a separate backend database and a reviewed storage/hosting plan; do not add billing or launch infrastructure without approval.

- Database stats: https://musicbrainz.org/statistics
- Core dump and file-level licence list: https://musicbrainz.org/doc/MusicBrainz_Database/Download
- Data licence: https://musicbrainz.org/doc/About/Data_License
- API rate limits: https://musicbrainz.org/doc/MusicBrainz_API/Rate_Limiting

### Openverse Audio — useful live discovery, not a bulk-dump route

The official API documents an audio search endpoint and audio statistics by content source. Anonymous and registered API access is available, but all clients are rate-limited. Its search is deliberately bounded to the top 10,000 relevant/recent records per query; the API explicitly says not to page through it as an exhaustive bulk-download mechanism. Continue using it as a source-at-a-time search/discovery provider and validate each item's audio URL, individual license and attribution. Do not claim its overall media ambitions or image counts as music-track counts.

- API specification: https://api.openverse.org/v1/
- Audio search is bounded to the top 10,000 relevant results; see the audio_search endpoint documentation.

### ccMixter — approved API candidate, not yet enabled

ccMixter documents its public Query API as available to third-party websites and mobile applications. The query API supports license filters, including `lic=by` (Attribution), and its uploads are shared under Creative Commons licences. CC BY and CC BY-SA permit commercial reuse subject to attribution and, for BY-SA adaptations, ShareAlike requirements. AUREL will initially consider only clearly identified CC BY / CC BY-SA / CC0 / Public Domain material.

The API's existence does not prove that a particular result contains a stable direct audio URL or all required attribution fields. Keep ccMixter disabled until a live sample has been inspected, the exact response fields and media endpoint are verified, each track's licence is parsed conservatively, and playback is tested without scraping or guessing URLs.

- Query API: https://license.ccmixter.org/query-api
- License/API permission notes: https://license.ccmixter.org/about
- Creative Commons licence permissions: https://creativecommons.org/cc-licenses/

### Discogs — rejected for bulk mirroring

Discogs API terms prohibit replicating or duplicating the API or its content except as permitted by the terms. Do not use it as a mass-harvest source to inflate AUREL's indexed catalogue. Reconsider only for a narrowly scoped, explicitly compliant feature after legal/terms review.

- API terms: https://support.discogs.com/hc/en-us/articles/360009334593-API-Terms-of-Use

## What the 100M target means

Use separate counters for (1) unique recording identities, (2) release-track appearances, (3) metadata search entries, (4) popularity-backed recordings, and (5) recordings with authorized playable audio. AUREL's "100M unique songs" target refers to unique recording identities, not the sum of track appearances, provider copies, releases, metadata rows, preview clips or albums. The current MusicBrainz snapshot is a strong metadata baseline, but by itself it is far below 100M unique recordings and provides no audio files or playback rights. Do not claim the goal has been achieved by counting its 59M track appearances.

## Enabled in the no-cost baseline

| Source | Role | Access and usage notes |
| --- | --- | --- |
| Audius | Search, trending and playable audio | Public API access works without a key; the optional API key is a rate-limit credential. Use only tracks that the API exposes as streamable. |
| Jamendo | Search, popular tracks and genre discovery | Requires the registered application ID. AUREL combines popular tracks with one fuzzy-tag OR search across lounge, classical, electronic, jazz, pop, hip-hop, relaxation, rock, songwriter, world, metal and soundtrack, then deduplicates the combined results. Jamendo's free API access is for non-commercial apps; AUREL stays ad-free and subscription-free. Its API terms prohibit designing the app for offline access, so AUREL streams Jamendo tracks only and never offers them as downloads. |
| Internet Archive | Open audio search and playback | Uses the public Advanced Search and item metadata APIs. A track is surfaced only when its item has an explicitly supported CC BY, CC BY-SA, CC0 or Public Domain Mark declaration and a public audio file. |
| Openverse | Openly licensed audio search | Uses anonymous API access in the default app configuration. The response's individual license, media type, secure media URL and source page are checked before playback. |
| Wikimedia Commons | Open audio search and playback | Uses the public MediaWiki API. A track is surfaced only when its audio MIME type, secure file URL and individual license metadata pass validation. |
| ListenBrainz | Discovery metadata and aggregate popularity signal | Metadata only; public listen dumps are reduced to per-recording MBID event counts. Usernames, user IDs and raw listening histories are not retained. The counts describe the ListenBrainz public community, not worldwide streams. |
| MusicBrainz | Recording and artist metadata | Metadata only; it never supplies a fabricated audio stream. |

## Optional providers kept disabled by default

- SoundCloud: requires approved API access and a permitted playback method. A source is not activated merely because a client ID exists.
- Spotify: metadata only. It requires the optional token-broker path, so it is not called in the no-cost baseline.
- Apple Music: metadata only. It requires Apple developer signing credentials and the optional token-broker path, so it is not called in the no-cost baseline.
- Last.fm: metadata only and disabled until the required written approval and API configuration exist.

The optional SoundCloud, Spotify and Apple Music paths are controlled by MusicCatalogService flags. All three default to false.

## Reviewed but not integrated as playable sources

- Free Music Archive: its official developer page says its API was shut down, direct hotlinking is not allowed, and app developers must not forward user searches or scrape returned HTML without explicit approval.
- Free To Use: its free license is restricted to user-generated content and excludes digital products such as mobile apps. App use needs a separate license.
- Freesound: the API is free only for non-commercial use; its terms also prohibit using the API to replicate Freesound. It is primarily a sound-effects library rather than a full music streaming catalogue.
- ccMixter: it offers a public query API for third-party apps, but individual uploads have different Creative Commons terms. AUREL will not guess a stream URL or treat a metadata/search link as audio. Add it only after its current per-upload license and actual media endpoint are validated end-to-end.

## Rules that apply to every provider

1. Never present metadata-only results as playable.
2. Do not download unless the specific recording explicitly permits it.
3. Keep the original source page, license URL/name and creator attribution with every open-licensed track.
4. Do not merge different recordings or meaningful versions just to inflate the result count.
5. Respect provider rate limits; do not scrape websites or bypass access controls.
6. No paid plan, billing enablement or new paid developer account is required by the default configuration.
7. Jamendo audio is stream-only in AUREL; never enable Jamendo offline downloads or persistent copies.

## Official references

- Audius API: https://docs.audius.org/
- Jamendo API: https://developer.jamendo.com/v3.0
- Internet Archive APIs: https://archive.org/developers/
- Openverse API: https://api.openverse.org/v1/
- Wikimedia Commons API: https://www.mediawiki.org/wiki/API:Main_page
- ListenBrainz API: https://listenbrainz.org/api/
- ListenBrainz public data dumps and incremental-dump semantics: https://listenbrainz.readthedocs.io/en/latest/users/listenbrainz-dumps.html
- MusicBrainz API: https://musicbrainz.org/doc/MusicBrainz_API
- Free Music Archive app developers: https://freemusicarchive.org/app-developers
- Free To Use license: https://freetouse.com/license
- Freesound API terms: https://freesound.org/docs/api/terms_of_use.html
- ccMixter query API: https://ccmixter.org/query-api
- ccMixter licensing overview: https://ccmixter.org/about


## Additional CC0 identity and popularity helpers

- **MusicBrainz Canonical Data:** MetaBrainz publishes canonical recording and release mappings under CC0, updated twice monthly. This is a representative-version mapping, not a rights source or an "official recording" certification. It deliberately groups some singles/EP/live/remaster variants together, and canonical MBIDs may change between snapshots. AUREL uses it only to aggregate community popularity and preserves every original recording MBID.
  - Documentation: https://musicbrainz.org/doc/Canonical_MusicBrainz_data
  - Data dump: https://data.metabrainz.org/pub/musicbrainz/canonical_data/
  - MetaBrainz license and update summary: https://metabrainz.org/datasets/derived-dumps

The canonical mapping is not counted as new songs. It only groups existing MusicBrainz recording identities. The associated popularity view is named aurel_listenbrainz_canonical_recording_popularity and reports public-community listen events, not worldwide stream counts.


## Playback rights and index counters

AUREL's backend schema has two separate gates: provider-level approval for
public mobile-app playback, and per-recording proof that this exact full
recording may be played through the app. A preview, an expiring URL, an API
key, an item page or an open metadata license does not by itself satisfy both
gates. Offline download requires a separate affirmative decision.

The SQL view \`aurel_catalog_target_progress\` is the authoritative counter
surface for the import database. It keeps unique recording metadata, release
appearances, popularity-backed recordings, canonical groups, provider copies,
currently playable recordings and currently downloadable recordings separate.


ListenBrainz recent popularity is also available as UTC daily aggregates. AUREL
keeps all-time counts separate from rolling 30-day and 90-day views, and stores
no usernames, user IDs, precise timestamps or raw listen events. A fresh full
dump is still needed to reflect deletions omitted from daily incrementals.

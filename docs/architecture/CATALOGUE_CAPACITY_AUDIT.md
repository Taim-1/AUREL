# AUREL catalogue capacity audit

**Snapshot date:** 2026-11-29  
**Product target:** 100,000,000 distinct sound recordings  
**Billing constraint:** permanently no-billing; no card, trial-credit, automatic upgrade or paid fallback.

## Counting policy

The target counts unique sound recordings. It does not count provider records, release rows, album appearances, metadata search results, audio files of arbitrary type, listens, uploads or duplicate copies as new songs.

AUREL tracks these separate measures:

1. **Provider records seen** — raw metadata entries returned by providers.
2. **Verified unique recordings** — distinct canonical recording identities after conservative matching.
3. **Download-eligible unique recordings** — full recordings whose exact source item and provider terms permit an offline copy inside AUREL.
4. **Playable unique recordings** — a subset of download-eligible recordings whose stream URL is the exact same media file and passes current provider-host and playback checks.
5. **Validated local downloads** — eligible files actually saved and validated in AUREL private storage.
6. **AUREL-imported unique metadata recordings** — records stored in a complete, auditable metadata index controlled by AUREL.

Only verified unique recordings can be compared with the 100-million objective. Provider counts must never be summed until all overlaps and alternate-version identities are reconciled.

## Officially published source volumes and limits

| Source | Published volume / limit | What it actually measures | AUREL decision |
|---|---:|---|---|
| MusicBrainz | 41,174,737 Recording entities; 59,310,516 Track entities; 6,476,626 Recording entities with ISRCs | Recordings are the closest public identity baseline. Tracks are release positions/appearances, not distinct recordings. ISRC coverage is a subset of recordings. | Primary open metadata/identity source; core dataset is metadata, not audio or playback permission. |
| Jamendo | More than 500,000 tracks; historical non-commercial API quota advertised up to 35,000 requests/month | Provider catalogue entries, not unique AUREL-downloadable recordings. | Metadata/research only in current AUREL. Its API terms prohibit apps designed for offline access, so it is excluded from playback/download even when individual metadata is available. |
| Openverse Audio | Search is intentionally bounded to the top 10,000 relevant/recent results per query; audio statistics are reported by source | Broad metadata records from many origins, not 10,000 unique songs globally and not an exhaustive catalogue export. | Metadata discovery only in the current build. Openverse does not verify each work's rights, and AUREL has not approved the media hosts for download-first playback. |
| Audius | Public API supports track search, trending, streams and other catalogue endpoints; no authoritative global unique-recording total was found in the official API documentation reviewed | Query/trending result pages, not an auditable global unique total and not download permission. | Audio is disabled in current AUREL pending guardian review, provider terms review, and explicit item-level full-file download rights. Do not infer permission from API flags. |
| Internet Archive | Public Advanced Search and per-item metadata APIs; no authoritative music-only unique-recording total established in this audit | Archive items can include talks, recordings, radio, sound effects and other audio; one item is not automatically one song. | Review the underlying item and exact rights/metadata individually. Do not treat all audio items as songs. |
| Wikimedia Commons | Public MediaWiki search and file metadata; no authoritative unique-song total established in this audit | Audio files and file pages, not necessarily complete musical recordings or distinct songs. | Require audio MIME type, valid source page, exact license and attribution. |
| Freesound | API access is described as free for non-commercial use; the service catalogs sounds and sound effects as well as audio | Sound assets are not equivalent to a song catalogue. Its API terms also restrict replication. | Not counted toward the song target and not enabled as a mainstream music provider. |

### Official references

- MusicBrainz live statistics: https://musicbrainz.org/statistics
- MusicBrainz core dump and license information: https://musicbrainz.org/doc/MusicBrainz_Database/Download
- Jamendo API catalogue and usage information: https://developer.jamendo.com/v3.0/docs
- Jamendo API overview: https://developer.jamendo.com/v3.0
- Openverse API, including audio search and audio statistics: https://api.openverse.org/v1/
- Audius API reference: https://docs.audius.co/api/
- Internet Archive developer APIs: https://archive.org/developers/
- Wikimedia Commons API: https://www.mediawiki.org/wiki/API:Main_page
- Freesound developer terms: https://freesound.org/help/developers/

## Why source counts cannot be added

The same recording may appear in MusicBrainz, Audius, Jamendo, an archive, and multiple release editions. Some sources publish release-track rows, some publish uploads or files, and some publish metadata-only identities. These are different units.

AUREL must:
- prefer a valid MusicBrainz Recording MBID for canonical identity;
- use a syntactically valid ISRC as strong cross-provider evidence, while checking recording/version compatibility;
- keep provider-native IDs to prevent duplicate ingestion from that provider;
- use title, credited artist and duration only as a conservative fallback;
- keep materially different live, remix, acoustic, demo, radio-edit and other genuine recordings separate;
- keep ambiguous matches unresolved and exclude them from the verified global count.

The complete rules are in UNIQUE_RECORDING_COUNTING.md.

## AUREL rights-capable catalogue is a separate count

The source volumes above are discovery/metadata figures, not the number of recordings AUREL may legally play or download. Under AUREL's current policy, every playable recording must also be downloadable as the same full media file from an approved provider. Only exact Internet Archive and Wikimedia Commons records that pass the item-level source, licence, attribution, host, and response checks may enter that pool. Jamendo, SoundCloud, Audius, Openverse, Spotify, Apple Music, MusicBrainz, Last.fm, and ListenBrainz do not contribute playable/downloadable audio in the current allowlist.

The current runtime and limitations are documented in `DOWNLOAD_FIRST_CATALOG_POLICY.md`. A free source's published catalogue size must never be reported as AUREL's downloadable or playable library size.

## Permanent-free hosting feasibility

The current free allocations cannot host a useful full metadata copy of 100 million recordings:

- Cloudflare D1 Free is limited to 500 MB per database and 5 GB total account storage.
- Firebase Firestore Spark is limited to 1 GiB of stored data and finite daily read/write quotas.
- Cloudflare Workers Free supplies finite request/CPU quotas, not a persistent 100-million-row database.

At 5 GB total D1 storage, even the theoretical average budget is only about 50 bytes per recording for 100 million rows before indexes, schema, artist credits, release relations, identifier aliases, rights evidence or search structures. This is not enough for a useful searchable index.

AUREL therefore uses provider-federated search with conservative deduplication and bounded caches in the no-billing baseline. This can discover recordings that remain at providers, but it cannot produce a verified global total unless a complete auditable set of identities is accessible. No permanent-free host with enough persistent storage/query capacity for the 100-million full index is established in this project.

## Measured AUREL state at this repository audit

- Bundled audio files in the repository: **0**
- Populated production music database: **none**
- MusicBrainz or ListenBrainz dumps imported into a production index: **none**
- AUREL-imported unique recordings: **0**
- Verified global unique recordings across every provider: **unknown / not measurable**
- 100-million target: **not reached**

Zero imported records is not a claim that live providers contain zero music. It means no global source dataset has been imported into an AUREL production index. Live provider search results are dynamic and must be counted per query/page after deduplication.

The AUREL Edge manifest intentionally reports verified_global_unique_recordings as null and current_index_status as not_deployed until a complete, auditable index exists. Do not replace null with the target number or with the sum of provider counters.

## Operational conclusion

The free-only project can build a useful federated music search and playback app with honest per-record rights checks, popularity ranking, unique-result grouping, personal-library sync and caching. It must not claim 100 million unique songs or millions of users before the data, storage and performance evidence exists.

If the 100-million full-index requirement and permanent-free hosting requirement remain simultaneous, the target is not currently demonstrated to be technically achievable with the reviewed free services. Continue adding legitimate sources for discovery, but do not lower deduplication, rights or count-integrity standards to inflate the total.

# AUREL unified music catalogue

## Goal

AUREL combines compatible music discovery and playback into one catalogue and one player. The user sees AUREL rather than a provider selector. Source identity remains internal for authorization, ranking, error isolation, deduplication, licence checks and the credits that a creator/platform requires.

The word "source" is not equivalent to "playable track". The catalogue distinguishes three capabilities:

- **Playable audio** — a permitted direct stream can be started inside AUREL.
- **Offline-rights evidence** — an item-level response may report offline rights. AUREL retains this only for rights auditing; permanent audio saving is disabled in the current product.
- **Metadata only** — recording information can improve discovery and matching but cannot be sent to the audio player.

## Current adapters

| Capability group | Adapter location | What it contributes |
|---|---|---|
| Playable audio | `providers/soundcloud_service.dart` | Public tracks that the API explicitly marks playable, with OAuth stream resolution and required creator/platform credit |
| Playable audio | `providers/audius_service.dart` | Track search and trending; streams only when `is_streamable`; any download flag is rights metadata only and does not enable local saving |
| Playable audio | `providers/jamendo_service.dart` | Independent catalogue and direct streaming; respects the registered application ID; AUREL does not save offline audio |
| Playable audio | `providers/openverse_service.dart` | Openly licensed music audio, creator, artwork and licence information; anonymous access works by default, with optional registered OAuth credentials for the authenticated rate-limit tier |
| Playable audio | `providers/internet_archive_service.dart` | Public audio items after metadata/file checks and an accepted item-level licence |
| Playable audio | `providers/wikimedia_commons_service.dart` | Direct audio files with an explicit CC BY, CC BY-SA, CC0 or Public Domain licence; credits and description link retained |
| Metadata only | `providers/spotify_catalog_service.dart` | Commercial recording metadata, artwork, duration and ISRC matching; no protected audio in AUREL's custom player |
| Metadata only | `providers/apple_music_catalog_service.dart` | Storefront-aware track metadata and ISRC matching; native MusicKit playback is not enabled in this Android build |
| Metadata only | `providers/music_brainz_service.dart` | Recording metadata, artist credit, duration and ISRC; non-commercial API use and one-request-per-second limit |
| Metadata only | `providers/lastfm_catalog_service.dart` | Track search, global top-track charts, artist top tracks, artist names, artwork, duration and Last.fm links; requires both an API key and explicit terms-approval flag; never supplies audio |
| Metadata only | `providers/listenbrainz_catalog_service.dart` | Public site-wide top-recording statistics, recording/release MBIDs and listening popularity; metadata only, no audio stream |

Last.fm is disabled by default and requires both `LASTFM_API_KEY` and `LASTFM_API_APPROVED=true`. Its API terms require non-commercial use unless a separate written commercial-use agreement is granted; public pages using its data require prior written approval, an approved AudioScrobbler button linked to Last.fm, track/artist/album catalogue links, response-header-aware caching, and storage below 100 MB. Obtain approval and the permitted attribution asset before setting the flag. AUREL labels Last.fm records as metadata-only and deliberately excludes them from the generic catalogue cache.

The provider adapters live in one folder. Playback, account, lyrics and cloud-library sanitization services remain in `lib/data/services/`. The former Downloads tab is now Listening History. Legacy download classes remain only to reject new permanent saves and remove files created by older AUREL builds; AUREL does not scan or import unrelated phone music files.

## Search and ranking

The search orchestrator:

1. Queries independent catalogue adapters with bounded results and per-source failure isolation.
2. Applies per-source pagination and request cancellation where supported.
3. Queries one public open-audio page in the same federated request batch, so the user does not wait for a second network round trip.
4. Queries Last.fm track search, artist top tracks and global charts as metadata-only results; these records can enrich discovery but can never enter the playback queue as audio.
5. Queries ListenBrainz site-wide popular recordings for global discovery; this popularity index is metadata-only and does not represent a complete recording database.
6. Queries the recording metadata catalogue through a single serialized one-request-per-second queue.
7. Matches exact MusicBrainz recording MBIDs first, then exact ISRCs; MBIDs and ISRCs are stored as separate identifiers.
8. Falls back to normalized title, artist and a duration difference of no more than five seconds, while preserving version labels such as Live, Remix and Acoustic.
9. Does not merge uncertain recordings when both verified identifiers and useful duration/album data are missing.
10. Ranks playable audio above metadata-only results. A match in a metadata catalogue never creates a fake audio URL.
11. Selects the best duplicate by deterministic online source priority: Audius, Jamendo, SoundCloud (only when explicitly enabled and approved), Internet Archive, Wikimedia Commons and Openverse. Metadata-only fallbacks follow Apple Music, Spotify, Last.fm, ListenBrainz and MusicBrainz.
12. Uses recording identity first for grouping; within each duplicate group, source priority selects the playback copy and metadata completeness breaks ties inside the same source tier.

## Source priority and quality

The priority order is internal and deterministic; it is not exposed as a provider picker in the listening UI. Online playable sources follow Audius → Jamendo → SoundCloud (only when enabled and approved) → Internet Archive → Wikimedia Commons → Openverse. Metadata-only discovery follows Apple Music → Spotify → Last.fm → ListenBrainz → MusicBrainz and can never outrank a playable recording. Within one source tier, richer verified recording identity, artwork, album and duration break ties. A lower-priority source cannot displace a higher-priority playable source merely because it has more metadata. All same-recording copies remain attached as internal alternatives rather than appearing as duplicate search results. If the preferred source fails during preparation or playback, AUREL retries the next eligible same-recording/version copy that is currently authorized.

## Playback and storage rights

- A catalogue page, artwork URL, preview URL, widget, or metadata record is not automatically a full playable recording.
- SoundCloud blocked/preview-only entries are not treated as full tracks. Creator/platform credit and the original work link remain in track details when required.
- Audius uses the response's `streamable` flag for playback. Its downloadable flag is retained only as rights metadata; AUREL does not save audio.
- Jamendo requires a real registered application client ID for production; the public sample client ID is test-only and is not included as the release default.
- Openverse searches only the accepted reusable licence set currently enabled by this build.
- Internet Archive items are resolved individually. Only public audio files with an explicit accepted licence are exposed.
- Wikimedia Commons audio is accepted only when the item's metadata identifies CC BY, CC BY-SA, CC0 or Public Domain. The adapter uses a descriptive User-Agent, caches query pages and makes one bounded search request per page.
- A MusicBrainz recording is metadata only. Its recording MBID and any supplied ISRC are separate exact matching identifiers; neither supplies an audio stream.
- Spotify and Apple Music metadata are not treated as audio. The Spotify Web API does not expose protected source audio for AUREL to copy into its own player. Apple Music playback requires the separate native MusicKit authorization and entitlement path.
- AUREL does not download or permanently cache audio, even when a source exposes a download permission. Short in-memory playback buffers are allowed; audio remains with the authorized provider.

## No external-app handoff and no scraping

Search, queue, player, lyrics, favourites, playlists and Listening History remain inside AUREL. Permanent offline audio saving is disabled; the app does not maintain a local music-file collection or scan unrelated phone music. The core Play action never hands the user to another music application. AUREL does not scrape consumer websites, extract protected streams, copy protected audio, proxy copyrighted audio, or bypass access controls.

An external provider name is not part of the normal Home/Search/Player/Profile experience. Source/creator attribution that is required by the relevant licence or platform terms remains available in track details.

## Deliberately not treated as playable

A catalogue that supplies only a widget, restricted metadata, previews, or undocumented endpoints is not represented as a playable AUREL source. That includes unsupported consumer-site scraping and sources whose access terms do not authorize a custom in-app player. A new adapter must pass the checklist below before it can enter the playable ranking.

## Credentials and environment

- Jamendo needs a registered read application ID in `JAMENDO_CLIENT_ID`.
- Audius can use public read access; an `AUDIUS_API_KEY` improves service limits.
- SoundCloud uses server-held OAuth credentials through the Firebase token broker.
- Spotify and Apple private credentials are not enabled in the permanent-free baseline; never embed secrets in Dart source, app assets or Android resources.
- MusicBrainz requires no API key for ordinary non-commercial read access, but its request-rate and User-Agent rules must be respected.
- Last.fm requires a registered API key supplied as `LASTFM_API_KEY` at build time. The key enables metadata search and charts only; it does not grant audio playback or download rights.
- ListenBrainz site-wide statistics are read from its public HTTPS API. Popularity data is a discovery signal, not a full music catalogue or an audio source.
- Openverse supports anonymous API access; registered client credentials may be used for its authenticated rate-limit tier. Anonymous access remains the fallback when credentials are absent.
- Wikimedia Commons and Internet Archive are public catalogues with their own access, licence and rate policies.

Missing credentials make the related adapter unavailable; other sources continue. Production credentials are described in `docs/setup/FIREBASE_AUTH_AND_SYNC.md`.

## New-source checklist

1. Confirm an official, currently supported API or feed.
2. Confirm third-party Android app access, terms, developer approval, scopes and rate limits.
3. Confirm full in-app audio playback—not merely metadata, a preview or a web widget.
4. Record any item-level offline-rights evidence for audit only; do not enable permanent saving in the current product.
5. Preserve recording ID/ISRC, version, artist, album, duration, artwork, source permalink and mandatory attribution.
6. Isolate the adapter in `lib/data/catalog/providers/`.
7. Add parser, licence, failure and pagination tests.
8. Add the adapter to ranking only after its real capabilities are verified.


## Request execution and server order

Search adapters are queried concurrently so a slow metadata catalogue does not hold up playable sources. The source order in `CatalogRanking` is the deterministic selection order after responses arrive; it is not a serial request order:

1. Audius
3. Jamendo
4. SoundCloud
5. Internet Archive
6. Wikimedia Commons
7. Openverse
8. Apple Music metadata
9. Spotify metadata
10. Last.fm metadata
11. ListenBrainz metadata
12. MusicBrainz metadata

A lower-ranked response can add a same-recording fallback or fill missing descriptive fields, but cannot replace the higher-ranked playable copy or make a metadata-only result playable. Pagination merges results across pages using the same recording identity rules.

Free Music Archive is intentionally not integrated as a hotlinked stream source: its official developer guidance says its API was shut down and direct hotlinking/HTML scraping is not permitted without explicit approval. See https://freemusicarchive.org/app-developers.

## Popularity-first discovery ordering

The catalogue uses two separate ranking decisions. Within a verified duplicate group, `CatalogRanking.compare` still chooses the best permitted playback copy using AUREL's deterministic provider order. Across distinct results, `CatalogRanking.compareForDisplay` first keeps playable recordings ahead of metadata-only records, then prefers tracks carrying an explicit popularity signal, and only then uses provider priority and metadata quality as tie-breakers. The strongest signal found on any same-recording metadata alternative is copied onto the playable result; it never changes the stream URL, licence, attribution or recording identity.

Popularity signals are intentionally tiered rather than presented as a universal cross-platform score: ListenBrainz site-wide recording-chart position is used as a broad community listening signal; Audius all-time trending and popular search ordering provide Audius-specific signals; Jamendo's all-time popularity chart and `boost=popularity_month` on genre discovery provide Jamendo-specific signals while retaining query relevance. Default Home/Discover now filters out any recording without a provider chart/popularity-order signal. Broad Openverse, Internet Archive and Wikimedia audio searches are intentionally excluded from Home/Discover so long-tail and incidental recordings cannot flood the first screen; those sources remain available for exact user-initiated searches. Last.fm global and artist charts contribute metadata-only popularity hints only after its API key and terms approval are configured. These provider-specific weights are ranking heuristics, not a comparable worldwide-stream-count scale. ListenBrainz, Spotify, Apple Music and MusicBrainz remain metadata-only; a chart match cannot make a track playable.

The ListenBrainz global recordings endpoint is an indicator from its own contributing listener community, not a census of worldwide streams. The provider documents its all-time recordings chart as limited to the top 1,000 recordings. AUREL therefore treats popularity as a ranking hint, not proof that the catalogue includes every famous track. Tracks without a verified match to an independently authorized audio source stay metadata-only.

## Popularity evidence

A recording's popularity is stored as explicit provenance, scope, evidence tier and one-based rank. Global chart evidence outranks country/region, artist/genre and provider-local charts; provider search order is the weakest signal. These ranks are not raw play counts and are not compared as if unrelated services measured the same population. Home/Discover only shows playable recordings with an explicit popularity signal. Metadata-only chart entries may enrich a verified same-recording playable result, but never appear as playable audio by themselves.


### Discovery pagination

Home/Discover pagination continues only while a source that can provide playable audio returns a full page. Metadata-only chart sources may enrich popularity evidence for matched recordings, but they must not keep the playable feed paging after audio-capable sources are exhausted.

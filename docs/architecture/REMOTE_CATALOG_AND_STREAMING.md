# AUREL remote catalogue and streaming model

AUREL should behave like a cloud-first streaming catalogue, not a bulk music
downloader. The 100-million ambition refers to a remote index of distinct
recording identities. A phone asks for a search page when needed; it never
receives the entire index or a folder of audio files.

The app may persist small user-owned data such as favorites, playlist entries,
playback position, and recently played IDs. Search pages and artwork should
use bounded caches. Audio is streamed from the authorized provider when the
user presses Play. The audio player may buffer short segments for continuous
playback, but AUREL must not turn a stream into a permanent local file unless
the user explicitly requests an offline copy and that exact source allows it.

## Remote index architecture

- PostgreSQL stores recording identities, release appearances, popularity
  aggregates, provider identifiers, and rights evidence.
- The API exposes read-only, paginated metadata search and ListenBrainz
  popularity endpoints. It never returns a made-up media URL and never relays
  protected audio.
- Search uses a PostgreSQL full-text GIN index and opaque keyset cursors.
  Results are fetched one page at a time; the mobile app does not preload
  all records.
- API responses contain recording MBID, title, artist credit, duration,
  ISRCs, release date, and source snapshot only.
- These remote records are metadata-only until an independent adapter
  resolves the same recording to an approved full-length stream.
- Playback URLs and short-lived authorization headers are resolved at play
  time and are never saved in favorites, playlists, or cloud library data.

## Implemented in this change

- tool/catalog_ingestion/catalog_api.py provides GET /healthz,
  GET /v1/catalog/search, GET /v1/catalog/popular, and
  GET /v1/catalog/progress.
- Popular pages may use all-time, 30-day, or 90-day ListenBrainz aggregates.
  They describe the ListenBrainz public community, not worldwide streams.
- Search cursors are bound to their original normalized query.
- Database connections are configured read-only by default.
- lib/data/catalog/aurel_remote_catalog_service.dart requests metadata pages
  only when AUREL_CATALOG_API_BASE_URL is configured.
- The Flutter search aggregator can merge these remote identities with
  provider results using MusicBrainz Recording MBIDs.
- API index results are always metadata-only; no Play or Download capability
  is inferred from a metadata record.

## Storage policy

- Never download the 100-million catalogue to a phone.
- Never download audio automatically when browsing, searching, favoriting,
  or adding a song to a playlist.
- Keep the remote index on the server. Keep user collections compact.
- Only cache metadata/artwork within bounded cache limits.
- Normal playback uses the source's supported streaming endpoint.
- Permanent offline audio saving is disabled in the current AUREL product.
  All supported catalog audio is streamed at play time; only short player
  buffers are permitted and AUREL does not persist audio files.
- Clearing app cache must not delete user playlists or favorites.
- The remote metadata index does not grant playback or offline rights.

## Deployment and configuration gates

The API requires a populated PostgreSQL database created from the approved
MusicBrainz/ListenBrainz ingestion pipeline. It does not create cloud resources
or enable billing. A read-only database role should be used by the API.

Set AUREL_CATALOG_DATABASE_URL only in the backend's secret manager.
Set Flutter's AUREL_CATALOG_API_BASE_URL at build time after the API has
been deployed over HTTPS.

Until a database is populated and an API endpoint is deployed, the remote
index integration remains disabled and the app continues using its existing
live provider adapters. This change does not claim that 100 million
records have been imported.

## What must remain separate

| Counter | Meaning |
| --- | --- |
| Indexed recordings | Unique metadata recording identities on the remote server |
| Popularity-backed recordings | Indexed identities with traceable popularity evidence |
| Playable recordings | Unique recordings with current approved full-recording playback |
| Downloadable recordings | Unique recordings with explicit offline rights |
| Device audio files | Files that the user explicitly saved for offline listening |

Do not sum these counters. Metadata counts are not streaming rights, and
provider copies are not new recordings.

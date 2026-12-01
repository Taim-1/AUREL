# AUREL smart catalogue and download-first source policy

## Product rule

AUREL never plays a recording unless the exact same full audio file has a source-authorized in-app download path. The user can stream the eligible file before choosing Download, but the Download action must always be available for that recording. Metadata, previews, widgets, provider stream flags, and unrelated download links do not grant rights.

See `DOWNLOAD_FIRST_CATALOG_POLICY.md` for the detailed allowlist and licence rules.

## Current source order

Only two providers currently enter the playable/downloadable source pool:

1. Internet Archive — conditional on the exact public audio item, an accepted item-declared rights basis, source-page retention, and provider-host checks.
2. Wikimedia Commons — conditional on the exact media file, an accepted file-level rights declaration, creator attribution, and provider-host checks.

All other integrated services are metadata-only or disabled for audio. No ranking score can override a failed rights check.

## Metadata and identity

- Prefer valid MusicBrainz Recording MBIDs, then valid ISRCs; use cautious title/artist/duration matching only as a fallback.
- Preserve real versions such as live, remixes, acoustic recordings, remasters, radio edits, and instrumentals.
- A metadata-only entry never receives an enabled Play or Download action.
- A metadata source can enrich title, artist, album, artwork, duration, identifiers, and popularity, but cannot lend audio URLs, licence evidence, or permission to another source.
- One verified recording appears once in search; distinct recordings and versions remain separate.

## Popularity-first presentation

Within the download-eligible playable pool, use traceable popularity evidence to prioritize well-known recordings. Record the provider, chart, scope, rank, observation date, and time window. Provider-specific popularity ranks are not worldwide stream counts and cannot be compared as if measured by one service.

A metadata-only chart entry can enrich an exact same-recording playable result only after reliable identity matching. It cannot create a playable track or make an ineligible source eligible.

## Playback, queue, and downloads

- Validate source and download eligibility before a track is sent to the player, queue, autoplay, radio, or background playback.
- The online stream URL must be identical to its download URL and pass the approved provider-host check.
- Manual download redirects must remain on approved provider delivery hosts; arbitrary HTTPS redirect hosts are rejected.
- The DownloadService validates the response, content type, file signature, final destination, and saved-file integrity.
- A local `isDownloaded` flag or path alone is not rights proof. Saved tracks require their own accepted provider and licence evidence.
- Downloads are user-initiated and saved in AUREL private app storage. Do not mirror provider libraries or automatically download all catalogue entries.
- Offline mode uses only validated local AUREL downloads and never falls back to a remote stream.

## Provider change checklist

1. Official API and documented third-party app permission.
2. Parent/legal-guardian review or provider approval when required by age or terms.
3. Current limits, caching, attribution, retention, and deletion requirements.
4. Explicit rights for both full in-app playback and offline download.
5. Exact recording/file identity and source page.
6. Matching stream/download media URL, approved hosts, and safe redirect handling.
7. Automated parser, licence, deduplication, queue, local restore, and download tests.
8. Keep the provider disabled until every gate passes.

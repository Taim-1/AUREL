# AUREL catalogue sources and rights status

Status: reviewed against official provider terms on 2026-12-01. A provider being free to query does not mean AUREL may store, stream, or distribute its audio.

## Product invariant

**AUREL never plays a recording unless that exact recording has a full-file download route that passes AUREL's provider, HTTPS, and item-level licence checks.** Stream-only, preview-only, metadata-only, unknown, and unsupported sources cannot play. A user may stream a track before tapping Download, but only where AUREL can also offer the full permitted offline file.

The app's checks establish technical eligibility based on source-provided metadata. They do not prove that the person who uploaded the file owns every copyright or related right. Track information links the original item page and explains this distinction.

## Current playable/downloadable allowlist

| Provider | Use in AUREL | Current status |
|---|---|---|
| Internet Archive | Full open-audio recording, source metadata, attribution | Enabled conditionally when the item declares an accepted CC BY, CC BY-SA, CC0, or Public Domain Mark status and the audio/source URLs pass host checks. |
| Wikimedia Commons | Full open-audio recording, attribution, individual licence page | Enabled conditionally when the file is audio, the media URL is HTTPS on `upload.wikimedia.org`, its source page is on `commons.wikimedia.org`, and its individual licence is accepted. |

### Accepted licence labels

AUREL currently accepts CC BY, CC BY-SA, CC0, and Public Domain Mark records. A versioned label must match its canonical licence URL. It rejects CC BY-NC, CC BY-ND, missing licences, unknown licences, mismatched versions, and non-canonical licence hosts.

CC BY and CC BY-SA require the correct creator/source attribution and licence link; BY-SA also has ShareAlike conditions. CC0 is a public-domain dedication. Public Domain Mark is a status declaration rather than a permission grant, so the individual item page still matters.

Official licence text:
- https://creativecommons.org/licenses/by/4.0/
- https://creativecommons.org/licenses/by-sa/4.0/
- https://creativecommons.org/publicdomain/zero/1.0/

## Metadata-only or disabled sources

| Provider | What AUREL may use | Why it cannot play or download now |
|---|---|---|
| Audius | None in the current enabled path; adapter remains disabled | Current terms require prior parent/legal-guardian permission for users aged 13–18. Exact creator/item rights and offline terms also need review; API download flags alone do not authorize AUREL. |
| Jamendo | Metadata may exist in legacy code; not enabled as audio | Jamendo API Terms prohibit designing apps to offer offline access. AUREL's product requires full offline download for every playable recording. |
| SoundCloud | Disabled | Current API Terms prohibit persistent storage and offline access; uploader download toggles are not AUREL's permission. |
| Openverse | Metadata discovery only | It is an index, not a blanket audio licence. Each original source and host must be independently reviewed; current AUREL does not use its media URLs for playback/download. |
| Spotify | No playback/download integration | Spotify developer policy restricts products that mimic or replace Spotify's core experience without prior written permission. Metadata does not grant local copies. |
| Apple Music | Metadata only where policy permits | Catalogue metadata/previews do not grant full audio/offline rights. |
| MusicBrainz | Artist, release, recording metadata | Metadata only; no audio rights. |
| Last.fm | Artist/popularity metadata | Metadata only; no audio rights. |
| ListenBrainz | Aggregate popularity metadata | Metadata only; no audio rights. |

## Additional sources reviewed

### Uncommon Ear — candidate, not enabled

The current API documents a music index using CC0, CC BY, and CC BY-NC entries, per-track licence status, an original source URL where available, and attribution fields. However:

- API access requires a private key, which must be kept server-side and never embedded in Flutter.
- Free accounts are limited to 20 calls/minute and 300 calls/day.
- `original_url` may be missing; `preview_url` is a lower-quality preview and does not satisfy AUREL's full-download requirement.
- Its terms forbid scraping/crawling or copying its catalogue/audio mirror in bulk to publish or resell as a competing library.
- The service says it checks source information but does not guarantee every rights claim.

It is not enabled until AUREL's third-party app use, use of original source URLs, and item-level licensing obligations are confirmed in writing or by a complete terms review.

- API: https://uncommonear.com/docs/api
- Terms: https://uncommonear.com/terms

### Free To Use — excluded

Its Free License allows assets in user-generated social content but explicitly prohibits use in Digital Products such as mobile apps. The API advertises stream/download routes, but those routes do not waive the licence. A paid licence would conflict with AUREL's $0 requirement.

- API: https://freetouse.com/api
- Licence: https://freetouse.com/license

### Free Music Archive — excluded pending written approval

Its official developer information says the API has been shut down and direct hotlinking is not permitted. Do not scrape its web pages or guess audio URLs.

- https://freemusicarchive.org/app-developers

### ccMixter — possible future integration, not enabled

The public Query API is documented for third-party websites and mobile apps and exposes per-upload licence filters. A future adapter must first pass a live schema probe that confirms the exact media URL, track-specific licence, attribution and source page. Do not scrape or construct audio URLs. Exclude NC items from the default app; assess BY-SA obligations separately.

- API: https://ccmixter.org/query-api
- About/licensing: https://ccmixter.org/about

## Counting rules and commercial catalogue expectations

Keep separate counters for unique recording identities, release-track appearances, provider metadata rows, popularity evidence, and currently downloadable playable recordings. Duplicate copies of a recording from multiple providers do not add new songs.

A free metadata API does not provide the rights to a famous commercial recording. A search result for Lana Del Rey, for example, may identify a recording but cannot make it downloadable. Mainstream catalogue expansion requires direct permission or a licence explicitly allowing AUREL full playback and offline copies. AUREL will not claim a Spotify-scale commercial catalogue on the basis of metadata.

## Operational rules

1. Never scrape or bulk-copy audio/catalogues against provider terms.
2. Never let a provider's `downloadable` boolean alone grant playback or offline permission.
3. Never use a preview or stream-only URL as a full recording.
4. Preserve source, creator, license, attribution, and source-page links with each downloaded item.
5. Keep streamed audio out of cloud storage and the metadata index.
6. Respect API rate limits and fail gracefully when free quotas are exhausted.
7. Recheck terms and limits before public release.

## Official references

- Internet Archive rights guidance: https://archivesupport.zendesk.com/hc/en-us/articles/360014759692-Rights
- Wikimedia Commons reuse guidance: https://commons.wikimedia.org/wiki/Commons:Reuse
- Jamendo API Terms: https://devportal.jamendo.com/api_terms_of_use
- SoundCloud API Terms: https://developers.soundcloud.com/docs/api/terms-of-use
- Audius Terms of Use: https://audius.co/documents/TermsOfUse.pdf
- Spotify Developer Policy: https://developer.spotify.com/policy
- Creative Commons legal code: https://creativecommons.org/licenses/by/4.0/legalcode.en

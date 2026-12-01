# AUREL Download-First Music Policy

Status: implemented as a technical eligibility gate on `feature/download-first-catalog`; source-level rights declarations remain subject to the limitations below.

## Non-negotiable product rule

AUREL must never offer online playback for a recording unless the **same recording** has a source URL and listed licence that pass AUREL's download-eligibility policy. A stream-only source is not playable. A preview, metadata-only result, excerpt, API key, or public URL never grants offline rights.

The product promise is therefore:

- Every recording that AUREL lets the player use must also have a full-file download path inside AUREL.
- The same item-level source and licence evidence must authorize both playback and the offline download.
- A track may play online before the user chooses Download, but it is never playable if its full permitted file cannot be downloaded.
- A successful HTTP response is not enough: AUREL validates content type and audio file signature before saving.
- Unknown providers and unknown licences fail closed.

**Important limitation:** AUREL's automated checks validate provider IDs, URL hosts, the source page, and the licence declaration returned by the source. They cannot prove that the uploader actually owns every copyright or neighbouring right in a recording. Do not describe this as legal certification or a guarantee that every uploader's claim is correct. The user-facing track details must link the individual source page and disclose this limitation.

## Current playable/downloadable provider allowlist

| Provider ID | Current state | Technical eligibility | Evidence limitation |
|---|---|---|---|
| `internet_archive` | Enabled conditionally | Public audio file on `archive.org`, item page on `archive.org`, and an accepted item-declared CC BY, CC BY-SA, CC0, or Public Domain Mark. | Internet Archive says rights information is often supplied by the uploader and it cannot guarantee copyright status. The app must clearly display this notice and link the item page. |
| `wikimedia_commons` | Enabled conditionally | Direct HTTPS audio file on `upload.wikimedia.org`, individual file page on `commons.wikimedia.org`, and accepted CC BY, CC BY-SA, CC0, or Public Domain Mark metadata. | Individual file authorship/licence information is supplied on the file page. Follow attribution and ShareAlike obligations; do not imply Wikimedia certifies the claim. |

Only these two providers currently pass the provider allowlist in `MusicCatalogService`.

## Provider decisions

| Provider | AUREL use | Playback / download rule |
|---|---|---|
| Audius | Disabled in the current downloadable catalogue | Do not activate without parent/legal-guardian review of the age requirement and separate confirmation that the exact creator/item licence plus current API terms allow AUREL's full-file offline use. The API's downloadable flag alone is insufficient. |
| Jamendo | Not enabled as an audio provider | Its API Terms say applications must not be designed to provide offline access. Do not add its audio to AUREL's playable/downloadable pool. |
| SoundCloud | Disabled for audio playback and downloads | Current API Terms prohibit persistent storage and offline access. An uploader's SoundCloud download toggle is not AUREL's permission. |
| Openverse | Metadata discovery only | Openverse is a search index and does not verify each work's rights. AUREL currently does not use Openverse-returned files for playback or downloads. |
| Spotify | Not an audio source | Do not use Spotify content to replace its core listening experience without prior written permission. Metadata is not a downloadable recording licence. |
| Apple Music | Metadata only, where policy permits | API/catalogue metadata and previews do not give AUREL offline rights. |
| MusicBrainz | Recording/artist metadata only | No audio rights. |
| Last.fm | Popularity/artist metadata only | No audio rights. |
| ListenBrainz | Aggregate popularity metadata only | No audio rights. |

## Licence allowlist and matching

The model accepts only these rights labels for the two enabled providers:

- CC BY
- CC BY-SA
- CC0
- Public Domain Mark

The licence name and canonical Creative Commons URL must agree. If the name contains a version, it must exactly match the version in the URL. The following are rejected for AUREL's default app catalogue:

- CC BY-NC and any other non-commercial licence.
- CC BY-ND and any other no-derivatives licence.
- Missing, unknown, malformed, non-HTTPS, mismatched, or non-canonical licence URLs.
- A licence URL whose host is not `creativecommons.org`.

CC BY and CC BY-SA allow redistribution subject to their attribution conditions; BY-SA has additional share-alike requirements. CC0 is a public-domain dedication. A Public Domain Mark is a status label, not a licence grant, so AUREL still needs an accurate public-domain claim on the individual item page.

Official licence references:
- CC BY 4.0: https://creativecommons.org/licenses/by/4.0/
- CC BY-SA 4.0: https://creativecommons.org/licenses/by-sa/4.0/
- CC0 1.0: https://creativecommons.org/publicdomain/zero/1.0/
- CC BY-NC 4.0 (not accepted): https://creativecommons.org/licenses/by-nc/4.0/
- CC BY-ND 4.0 (not accepted): https://creativecommons.org/licenses/by-nd/4.0/

## Runtime enforcement

- `Track.canDownloadDirectly` requires a secure HTTPS download URL, a valid HTTPS source page, an allowlisted provider, a matching host combination, and an accepted listed licence.
- `Track.canPlay` requires the same source's `canDownloadDirectly`, a full stream URL served by the approved provider, and an exact match between the stream URL and download URL; preview and metadata-only tracks fail closed.
- A local-file flag and path alone never grant playback. Saved files must retain their own eligible provider and item-level licence evidence before they can be played.

- Same-recording alternatives cannot lend their download permission to a different source or recording.
- `MusicCatalogService` additionally checks the provider allowlist when preparing playback, queues, and downloads.
- `AurelController` resolves the selected item and filters its queue before playback.
- `PlaybackController` independently rejects a track that fails `Track.canPlay` and removes ineligible items from its queue.
- `DownloadService` rechecks eligibility, follows redirects manually, requires HTTPS, restricts every redirect to the selected provider's delivery hosts, validates the response type and audio signature, writes to AUREL private storage, and rejects incomplete or malformed files.
- Saved downloads are revalidated on startup: the file must exist, be inside AUREL's private Downloads directory, have a valid audio signature, and retain an eligible source/licence record.
- Old or cloud-synced records without an eligible rights record do not become playable merely because they contain a URL or a local-path string.
- Metadata sources can enrich title, artist, album, ISRC, MBID, artwork, and popularity, but can never supply an audio URL or download permission to another provider's recording.

## User experience

- Metadata-only matches may be displayed as catalogue information but must not have a working Play, Play next, queue, autoplay, radio, or background-play path.
- The Download action appears only when the item passes the current provider and listed-licence checks.
- Track information shows creator, source page, licence, required attribution, and the relevant uploader-declaration notice.
- An item whose licence or source does not pass is never sent to the player.
- Offline mode contains only validated files in AUREL's private Downloads directory. It must not fall back to an online stream.
- Downloading remains user-initiated; do not silently mirror entire provider catalogues or download tracks in bulk.

## Catalogue and rights limitations

- No free catalogue API grants AUREL the right to download every mainstream commercial recording.
- A metadata entry for Lana Del Rey or another commercial artist is not an audio file and does not grant offline rights.
- The 100-million target cannot be achieved by counting provider duplicates, track appearances, metadata rows, or preview clips.
- Full mainstream commercial songs require a direct licence or written permission explicitly covering AUREL's intended full playback and offline download.
- If an item-level rights claim is unclear, omit its audio from the playable/downloadable pool.

## Additional sources reviewed

- **Uncommon Ear:** candidate only; not enabled. It exposes per-track CC0/CC BY/CC BY-NC metadata, but requires a secret API key for JSON API access, free accounts are limited to 300 calls/day, `original_url` can be absent, and its terms prohibit copying its catalogue/audio mirror in bulk to publish or resell as a competing library. Obtain written confirmation before using it as a third-party music-player source.
  - API: https://uncommonear.com/docs/api
  - Terms: https://uncommonear.com/terms
- **Free To Use:** excluded. Its Free License does not allow use in a digital product such as a mobile app; app use requires a paid licence.
  - API: https://freetouse.com/api
  - Licence: https://freetouse.com/license
- **Free Music Archive:** not enabled. Its official developer page says its API was shut down and direct hotlinking is not allowed.
  - https://freemusicarchive.org/app-developers
- **ccMixter:** possible future source only after a live schema probe verifies the direct media endpoint, exact per-upload licence, attribution data, and third-party app terms. Do not guess file URLs or scrape.
  - https://ccmixter.org/query-api
  - https://ccmixter.org/about

### Dogmazic — promising candidate, not enabled

Dogmazic's official page currently reports 61,915 tracks by 4,736 artists across 44 licence families (5,115 hours). It says the artists choose a free/open licence per track and confirms compatibility with Subsonic and Ampache clients, including mobile apps. The Subsonic standard defines a `download` endpoint that returns the original file without transcoding, but that does not prove Dogmazic's live server supports anonymous download for every item or that every individual licence allows AUREL's intended copy. Authentication, API quota, attribution fields, per-track licence metadata, exact media IDs, download behavior and redirect hosts remain **VERIFY** items before implementation.

AUREL must not enable the source merely because the catalogue is open or because a Subsonic/Ampache client can stream it. Before implementation, verify all of the following from the live official API and a representative item page:

- The API exposes each item's exact licence and canonical licence reference, stable track/file ID, creator, source permalink, and required attribution.
- The API exposes a full original audio file route and a separately verified download path that identify the exact same file.
- The exact licence is one AUREL currently accepts; do not infer rights from the server-wide statement that the catalogue is open.
- The server's current terms explicitly permit AUREL's third-party app use and user-selected offline copies; verify authentication requirements, rate limits, caching and download limits.
- Full-file audio delivery and download work without relying on a preview, radio stream, login session from another application, or an external provider app.

The reported catalogue total is a provider catalogue count, not AUREL's unique downloadable count. The current licence breakdown indicates a substantial potentially compatible subset, but the live API, per-item permission fields, and source-host/redirect behavior have not yet been verified.

- Official catalogue and mobile/API description: https://dogmazic.net/index.php/message/licences.php?lang=en
- Official licence table: https://dogmazic.net/licences.php?lang=en
- Official documentation: https://doc.musique-libre.org/?lang=en
- Authentication details, request quotas, API caching and download-specific conditions: **VERIFY** before enabling.

### ccMixter — promising candidate, not enabled

ccMixter's Query API 2.0 (beta) explicitly describes remote programmatic use and lists third-party mobile applications among its intended callers. The API supports JSON and paginated queries, per-upload licence filtering, and data views/templates that expose licence, attribution, stream and download links. Its licence values include Attribution, Share-Alike, NonCommercial, NoDerivatives and Public Domain; its terms state that artists retain ownership and are responsible for having the rights they upload.

AUREL must restrict discovery to the licence families that its own policy accepts and still validate every exact upload before playback/download. Before implementation, a live schema probe must verify:

- Exact upload ID, stable media/file ID, artist/creator, title, source permalink, full licence name/version, canonical licence URL, and attribution string.
- The original media file URL and its full download route; they must identify the exact same complete audio file.
- The media host and every redirect target, with no arbitrary third-party redirect or constructed filename.
- Current API rate limits, caching/retention terms, and whether the public API's downloadable route is allowed for persistent user-selected offline copies.
- No NC, ND, sampling-only, unknown, missing, or malformed licence records enter the playable/downloadable pool.

The API's third-party app permission is useful, but it does not replace the per-upload licence or prove that every uploaded sample or recording is fully cleared. The QAPI is beta and must be treated as such until the adapter passes live and regression tests.

- Query API: https://ccmixter.org/query-api
- Public mobile-app API permission and ownership explanation: https://ccmixter.org/about
- API command reference, including public download routes: https://ccmixter.org/commands/
- Upload terms and uploader rights representations: https://users.ccmixter.org/terms
- Current API limits and offline/cache-specific conditions: **VERIFY** before enabling.

## Official source terms to recheck before release

- Internet Archive rights guidance: https://archivesupport.zendesk.com/hc/en-us/articles/360014759692-Rights
- Wikimedia Commons reuse guidance: https://commons.wikimedia.org/wiki/Commons:Reuse
- Jamendo API Terms: https://devportal.jamendo.com/api_terms_of_use
- SoundCloud API Terms: https://developers.soundcloud.com/docs/api/terms-of-use
- Audius Terms of Use: https://audius.co/documents/TermsOfUse.pdf

These technical rules are not legal advice. Recheck all current provider terms and item-level rights before public distribution.

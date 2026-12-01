# AUREL unified music catalogue — current download-first policy

## Goal

AUREL combines compatible discovery, playback, and user-initiated offline downloads into one catalogue and one player. The user sees AUREL rather than a provider selector. Source identity remains internal for authorization, ranking, error isolation, deduplication, licence checks, and required creator attribution.

**Hard rule:** a track cannot play unless the exact same full audio file has a source-authorized download path inside AUREL. Online playback can happen before the user presses Download, but AUREL must always be able to offer that same file for download. Stream-only tracks are metadata-only in AUREL.

The authoritative detailed rule set is `DOWNLOAD_FIRST_CATALOG_POLICY.md`.

## Capability model

- **Download-eligible playable audio:** a complete recording whose exact source item, provider, file URL, source page, and licence pass AUREL's current policy. It can be streamed in-app and downloaded by the user.
- **Metadata only:** artist/recording/release/popularity information that can enrich search and matching, but cannot enter the player or download queue.
- **Validated local download:** a full audio file stored in AUREL private app storage after the download service validates its response and saved-file integrity. Local playback still requires the retained eligible provider/licence evidence.

## Currently approved audio adapters

| Adapter | AUREL role | Conditions |
|---|---|---|
| `internet_archive_service.dart` | Download-eligible audio, conditionally | Exact public audio item; item source page; CC BY, CC BY-SA, CC0, or Public Domain Mark declaration; secure media URL on the approved host. Rights data can be uploader-supplied and is not an ownership guarantee. |
| `wikimedia_commons_service.dart` | Download-eligible audio, conditionally | Exact individual file page; direct HTTPS audio on `upload.wikimedia.org`; accepted CC BY, CC BY-SA, CC0, or Public Domain Mark declaration; retain author and licence attribution. |

Only these two providers currently enter AUREL's playable/downloadable allowlist. The model also requires the stream and download URL to identify the identical media file. Download redirects are manually checked and restricted to the same provider's approved delivery hosts.

## Metadata-only, disabled, or rejected providers

| Provider | Current AUREL role | Decision |
|---|---|---|
| MusicBrainz | Recording/artist/release metadata | Identity only; no audio or download permission. |
| ListenBrainz | Aggregate popularity metadata | Community popularity only; never audio. |
| Last.fm | Artist/track/chart metadata | Optional metadata only after its API and attribution requirements are approved; never audio. |
| Openverse | Search/discovery metadata | Not a playback source. It indexes works and does not guarantee their rights; AUREL does not use its media URLs for playback/download now. |
| Audius | Disabled for audio | Creator/item rights and the current Terms must be reviewed together. Users aged 13–18 require prior parent/legal-guardian permission under Audius Terms; do not activate without that review. |
| Jamendo | Not an audio source in AUREL | Its API terms prohibit apps designed to provide offline access, which conflicts with AUREL's every-playable-track-downloadable rule. |
| SoundCloud | Disabled for audio | Its API terms prohibit persistent storage and offline access under the current API terms; a SoundCloud download toggle is not AUREL's permission. |
| Spotify | Not an audio source | Metadata is not an audio licence; Spotify's developer policy restricts replacement-like core listening products without prior written permission. |
| Apple Music | Metadata only where permitted | Catalogue metadata/previews do not give AUREL rights to full audio or offline copies. |

## Other catalogue candidates

- **ccMixter:** possible future source only after a live official API test confirms the exact media URL, stable upload identity, item-level licence, and attribution fields. The Query API is documented for third-party/mobile apps, but each upload has its own licence and ArtisTech does not guarantee every rights claim. Keep disabled until the integration and intended app use are reviewed.
- **Uncommon Ear:** not enabled. Its free API allowance is small, some records have no original-file URL, previews do not satisfy AUREL's full-download requirement, and the terms restrict bulk copying its catalogue/audio mirror into a competing library.
- **Free To Use:** excluded because its free licence does not permit use in digital products such as mobile apps.
- **Free Music Archive:** not enabled because its official developer information says its API was shut down and direct hotlinking is not permitted.
- **Freesound:** not a baseline music source; its API has non-commercial restrictions and its catalogue is mainly sound effects.

No candidate is enabled simply because it advertises a free API or a download button. It must explicitly support AUREL's full-file in-app playback and offline-download model.

## Search, identity, deduplication, and ranking

1. Query official sources with bounded results, timeouts, per-source failure isolation, and documented pagination.
2. Match exact MusicBrainz Recording MBIDs first, then valid ISRCs; use conservative title, credited artist, and duration matching only as a fallback.
3. Preserve meaningful versions such as live, remix, acoustic, remaster, radio edit, instrumental, and demo recordings.
4. Never merge uncertain recordings to inflate catalogue counts.
5. Group provider copies only when the recording identity is supported. A metadata result may enrich descriptive fields but cannot lend a stream URL, download URL, licence, creator permission, or playback entitlement.
6. Keep download-eligible playable audio above metadata-only results. Within the eligible pool, use popularity evidence and verified source quality without treating unrelated service ranks as equivalent worldwide stream counts.
7. Same-recording fallback is allowed only when the alternative independently passes the exact same download-first checks.

Popularity fields preserve provider, chart, scope, rank, time window, and attribution. ListenBrainz public-community signals are not worldwide commercial stream counts. Metadata popularity never creates audio rights.

## Playback, download, and local storage

- No preview, excerpt, metadata-only row, stream-only source, unknown provider, or rejected licence gets a Play action.
- A full-file download path is required before a track can become playable.
- The stream URL and download URL must identify the same audio file.
- The stream URL, initial download URL, and every redirect must use the allowlisted provider's approved hosts. HTTPS to an unrelated CDN is rejected.
- Accepted licence declarations are CC BY, CC BY-SA, CC0, and Public Domain Mark, with canonical URL and version matching. Non-commercial and no-derivatives claims fail closed.
- Track details retain creator, source page, licence, and required attribution. They clearly explain when a source rights statement is uploader-supplied and not independently certified.
- Downloads are user-initiated and saved only in AUREL private app storage. The download service validates HTTP responses, content type, file signature, redirect hosts, and the final saved file.
- A local path or `isDownloaded` flag alone cannot authorize playback. The saved track must retain its source and licence evidence and its file must pass validation inside AUREL's managed Downloads directory.
- Offline mode never falls back to a network stream. Failed, incomplete, malformed, or ineligible files are removed from the playable library.
- Audio is never uploaded to Firebase, Cloudflare D1, or the metadata index. No bulk catalogue mirroring or silent background downloads.

## Credentials and environment

The two currently enabled providers use their official public catalogues. Do not add a credential simply to bypass source limits. Disabled providers remain disabled unless their intended in-app playback and offline download rights are documented and approved. Never embed private tokens in Dart source, app assets, or Android resources.

## New-provider checklist

1. Confirm a current official API/feed and third-party Android app permission.
2. Review age/contract terms, the precise use case, any approval requirements, and rate limits.
3. Confirm that the provider permits full in-app playback and persistent offline copies for the exact recording.
4. Verify the exact media file, source permalink, creator, licence name/version, and attribution.
5. Confirm stream and download identify the identical audio file; validate all provider redirects.
6. Add a parser and provider-specific rights guard, then regression tests for blocked, malformed, preview-only, mismatched, and redirected items.
7. Add the source to the playable allowlist only after legal and technical verification. Otherwise retain metadata-only or keep it disabled.

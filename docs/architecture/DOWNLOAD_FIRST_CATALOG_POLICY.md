# AUREL Download-First Music Policy

Status: product requirement adopted; provider approvals and item-level rights remain subject to verification.

## Non-negotiable product rule

AUREL must never offer online playback for a recording unless the same recording has an independently verified, permitted offline-download path inside AUREL.

A track is eligible for playback only when all of the following are true:

1. It is a full recording, not a preview, metadata-only result, excerpt, or unverified stream.
2. The selected source explicitly permits the download action used by AUREL.
3. The media URL is HTTPS and resolves to an audio file.
4. The track-level licence or provider permission is recorded and meets this policy.
5. The source page, creator credit, licence name, and licence URL are retained wherever required.
6. The download can be completed and validated before the track is marked as available offline.

A stream-only recording is metadata-only in AUREL. It must not be sent to the player, queue, autoplay, radio, or background playback. A matching metadata record may help identify a song, but it never grants audio rights.

## Provider decisions

| Provider | AUREL use | Download-first decision | Required evidence / limitation |
|---|---|---|---|
| Audius | Metadata discovery only; audio disabled | Do not play or download Audius audio until AUREL's use is cleared under the current API Terms and Open Music License and the exact creator/item permissions support persistent offline copies. | `is_downloadable=true` and an API download endpoint show technical availability, not by themselves a transferable right for AUREL to store and redistribute a local copy. Creator licences and API/OML terms must be reviewed together. Audius Terms require prior parent/legal-guardian permission for users aged 13–18; keep the integration disabled until guardian review and legal clearance. |
| Openverse | Metadata discovery only; audio disabled | Do not use Openverse-returned media URLs for playback or downloads until an independent source-page and host-terms verifier exists. | Openverse explicitly says it does not verify the licensing status of indexed works. Its returned licence field is discovery metadata, not rights clearance. AUREL must independently verify the original item and hosting service, and also satisfy Openverse attribution requirements before any future use. |
| Internet Archive | Discovery of open audio items | Allow only public audio files with a recognized CC BY, CC BY-SA, CC0, or Public Domain Mark licence on the item. | An item being downloadable from Internet Archive is not proof of reuse rights. Check item metadata and the specific file; reject unknown, missing, non-audio, private, or unsupported rights statements. |
| Wikimedia Commons | Open audio files | Allow only direct HTTPS audio files with CC BY, CC BY-SA, CC0, or Public Domain Mark metadata. | Retain creator, file description page, and licence attribution. Recheck the individual media page and licence, not only search-result text. |
| Jamendo | Not an audio source in AUREL's downloadable catalogue | Do not play or download through the Jamendo API. | Its API Terms prohibit applications designed to offer offline access. Keep it out of the playable/downloadable pool. |
| SoundCloud | Disabled for AUREL audio playback and downloads | Do not play, cache, or download SoundCloud API user content. | SoundCloud API Terms prohibit persistent storage and offline access, even if the uploader enabled downloads on SoundCloud itself. Any future integration requires a separate written agreement that changes these constraints. |
| Spotify / Apple Music | Metadata only, where policy permits | Never treat catalogue metadata or short previews as downloadable audio. | Their metadata/preview access does not grant AUREL offline recording rights. Spotify's developer policy also conflicts with building a replacement core listening experience without prior written permission. |
| MusicBrainz / Last.fm / ListenBrainz | Metadata, identity, popularity signals | Never provide audio or download permission. | Metadata and popularity do not confer recording rights. |

## Internal capability model

- `downloadAllowed` is a source-specific signal, not a universal legal conclusion.
- `canDownloadDirectly` must additionally require an approved provider, an HTTPS download URL, and an accepted item-level licence or creator permission.
- `canPlay` must require `canDownloadDirectly` or a verified AUREL-managed local file.
- A track may borrow artwork, album, ISRC, MBID, or popularity metadata from other sources, but may never borrow a stream URL, download URL, licence, or download permission from a different recording.
- Same-recording alternatives are allowed only after verified identity matching. A fallback must preserve the same recording and must itself satisfy the download-first policy.
- Unknown provider IDs and unknown licence types fail closed.
- The player must not start a stream before a download-eligible source has been selected.
- Downloads are user-initiated. Do not silently bulk-download a catalogue or download items in the background without user action.
- Audio bytes stay in AUREL's private app storage. Never upload audio files to Firebase, Cloudflare, or the metadata index.
- A failed, cancelled, incomplete, non-audio, or redirected-to-insecure download must be deleted and must not enter the offline library.
- The app must preserve attribution and licence details alongside the downloaded track.

## Catalogue UX

- Search may return a metadata-only match to explain that AUREL knows the recording but cannot lawfully offer it.
- Metadata-only results must be visually distinct and must not show an enabled Play action.
- The Download action is available only when AUREL has a verified eligible source.
- Once a source is selected, AUREL downloads the full permitted file before enabling local playback.
- Offline mode contains only validated files in AUREL's private downloads directory.
- A missing or corrupt local file never falls back to a network stream while Offline mode is enabled.

## What this policy does not promise

This rule intentionally reduces the playable catalogue. It does not create rights to mainstream commercial recordings and cannot make every Spotify-scale song legally downloadable for free. Commercial tracks can be added only through a licence or written permission that expressly authorizes AUREL's intended download and offline use. Metadata matches, API stream endpoints, a publicly reachable URL, or a provider's own download button are not substitutes for that permission.

## Official terms and documentation to recheck before release

- Audius API docs: https://docs.audius.co/api/
- Audius Terms of Use: https://audius.co/documents/TermsOfUse.pdf
- Audius API/Open Music License update: https://blog.audius.co/posts/audius-terms-of-service-update
- Openverse Terms: https://docs.openverse.org/terms_of_service
- Jamendo API Terms: https://devportal.jamendo.com/api_terms_of_use
- SoundCloud API Terms: https://developers.soundcloud.com/docs/api/terms-of-use
- SoundCloud Public API guidance: https://help.soundcloud.com/hc/en-us/articles/115003446727-SoundCloud-Public-APIs
- Openverse API: https://api.openverse.org/v1/
- Internet Archive rights guidance: https://archivesupport.zendesk.com/hc/en-us/articles/360014759692-Rights
- Wikimedia Commons reuse guidance: https://commons.wikimedia.org/wiki/Commons:Reuse

Review these documents again at release time. Provider terms, rate limits, API schemas, and track permissions can change.

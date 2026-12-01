# AUREL architecture decisions

## Non-negotiable product constraints

1. **Zero billing:** no payment card, paid plan, trial credits, automatic upgrade, or paid fallback. Free-quota exhaustion must degrade the affected cloud feature gracefully.
2. **Download rights before playback:** metadata access is not a playback licence. A recording is playable only when the exact same recording/provider item passes AUREL's downloadable-full-file policy.
3. **No permanent stream-audio storage outside downloads:** transient player buffering and bounded artwork/metadata caches are allowed. AUREL-managed downloads are stored only in private app storage and only for eligible items.
4. **Truthful catalogue metrics:** distinguish provider records, release-track appearances, unique recording identities, popularity-backed recordings, and recordings with downloadable playable audio. Never report the 100-million target as achieved without auditable identity evidence.
5. **No false feature completion:** CI success does not prove deployment, imported data, legal ownership of an uploader's claim, playback rights, or real-device acceptance.
6. **Fail closed:** unknown providers, unrecognized/mismatched licences, non-commercial and no-derivatives terms, insecure URLs, metadata-only items, previews, and stream-only sources cannot play or download.
7. **Rights provenance is explicit:** Internet Archive and Wikimedia item pages may contain uploader-contributed rights statements. AUREL checks the returned source/licence metadata but does not certify that the uploader owns all rights. The UI links the source and discloses this limitation.

## Cloud architecture

- Flutter federates paginated official provider catalogues and uses one in-app player.
- Cloudflare Workers Free hosts lightweight AUREL-owned endpoints and never proxies audio.
- Cloudflare D1 is optional and bounded. Its current schema supports a CC0 MusicBrainz metadata subset and aggregate ListenBrainz popularity, not a 100-million-recording index.
- The D1 migration and read-only Worker endpoints are implemented, but a D1 ingestion pipeline is not. A migration-only deployment creates an empty index.
- Firebase Spark is reserved for authentication and compact personal-library sync. Firebase Cloud Functions and hosted PostgreSQL are excluded from the zero-billing production baseline.

## Download-first runtime

- `Track.canPlay` depends on the same item's `canDownloadDirectly` capability; an alternative recording cannot lend rights to the selected source.
- Online stream and download URLs must point to the exact same media file and the stream host must be on the provider allowlist. Download redirects are restricted to the same provider's approved delivery hosts.
- A local `isDownloaded` flag or file path is not a permission grant; the saved track must retain its eligible provider and item-level licence evidence, and the download service validates the actual file and private storage path.
- `MusicCatalogService` and `AurelController` enforce approved-source selection, queue preparation, and download preparation.
- `PlaybackController` independently guards play, play-next, and queue insertion; it drops ineligible queue entries.
- `DownloadService` validates the source, HTTPS redirects, returned MIME type, audio signature, private storage path, and saved-file integrity.
- Current audio provider allowlist is limited to Internet Archive and Wikimedia Commons, each subject to item-level declared CC BY, CC BY-SA, CC0, or Public Domain Mark metadata and the technical host checks.
- Jamendo is excluded from playback/download because its API Terms prohibit offline access; SoundCloud, Audius, Spotify, Apple Music, Openverse and metadata services are not currently approved for playable/downloadable audio.

## Account deletion and privacy

- Account deletion requires recent re-authentication using a linked sign-in method.
- Before deleting Firestore library/profile data, persist a local pending-deletion marker keyed to the Firebase UID.
- While that marker matches the signed-in user, block cloud restoration and writes so stale sync cannot recreate deleted documents.
- If Firebase Authentication deletion fails after Firestore removal, keep the marker and expose a retry action. Do not allow sign-out to strand a pending delete.
- On successful deletion, clear that account's local favourites, playlists, history and download-reference metadata. Preserve device-owned audio files and their validated download index.
- Publish `docs/legal/PRIVACY_POLICY.md` to a stable public URL and fill in a monitored privacy contact before public release. The repository draft is not a substitute for a published legal notice.

## Verification policy

- CI must format source deterministically and ensure the formatted source is the source being tested and retained in Git.
- Flutter analysis, unit tests, Worker tests, ingestion tests, and API container build are necessary but not sufficient.
- Production deployment requires live endpoint smoke checks. Release requires real Android-device QA.
- Keep feature branches unmerged until their complete verification run and review are successful.

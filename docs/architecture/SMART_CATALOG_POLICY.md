# AUREL Smart Catalogue Policy

This document defines the product-level rules for combining catalogues without exposing a provider directory to the listener.

## Non-negotiable user experience

- Search results represent recordings, not providers. A recording must appear once even if several catalogues describe it.
- Provider names, logos, source badges, provider counts, and provider-specific search tabs must not be presented as AUREL navigation or branding.
- Selecting a playable result opens AUREL's own Now Playing experience. Do not automatically launch a browser or another music app.
- A provider may require legally mandatory attribution or a prescribed playback surface. AUREL must respect those terms; if they conflict with the in-app experience, disable that integration rather than hide required attribution or bypass the provider's rules.
- A metadata-only match is never represented as playable and must never receive an active Play action.

## Internal source preference

The current deterministic online preference in `MusicCatalogService` is:

| Rank | Source | Intended role |
|---:|---|---|
| 1 | Audius | Eligible in-app streams where the specific recording and API terms permit |
| 2 | Jamendo | Independent catalogue streaming where the account/API terms permit |
| 3 | SoundCloud | Disabled by default; enable only after approved API access and a compliant playback method |
| 4 | Internet Archive | Item-by-item rights and file validation required |
| 5 | Wikimedia Commons | Item-by-item licence and attribution validation required |
| 6 | Openverse | Verify the underlying work and licence before playback |
| 7 | Apple Music | Metadata only in this Android build |
| 8 | Spotify | Metadata only; not a free stream |
| 9 | Last.fm | Metadata and popularity only after written approval |
| 10 | ListenBrainz | Community listening-popularity metadata only |
| 11 | MusicBrainz | Recording/artist metadata only |

Permanent audio saving and app-managed offline caches are disabled. Provider download flags may be recorded as rights metadata only; the former Downloads view is Listening History. This is a source preference, not a claim that every item from a provider is playable or has superior audio quality. Track-level eligibility and current rights always override the default rank.

## Deduplication rules

1. Prefer a matching MusicBrainz recording MBID when both entries expose one.
2. Otherwise prefer an exact ISRC match when both entries expose one.
3. If both verified MBIDs conflict and no exact ISRC agrees, keep the entries separate.
4. A provider's identical stable track ID is the same provider record, even when duration metadata is missing.
5. Without a shared verified identifier, require normalized title + normalized credited artist + duration difference of no more than five seconds.
6. Preserve meaningful version qualifiers: Live, Remix, Acoustic, Radio Edit, Remaster, Demo, Instrumental, and similar labels.
7. Do not merge different recordings merely because title and artist match.
8. When duration is absent or unreliable and no exact recording identifier exists, keep separate entries rather than risk a false merge.
9. If both entries have ISRCs and they differ, never merge them through title/duration fallback.
10. Choose the best eligible playable candidate using: current playback eligibility, deterministic online source priority, then metadata completeness within the same source tier.
11. Preserve matched catalogue identifiers internally for diagnostics and future fallback, but do not display provider names as user-facing labels.
12. Metadata-only matches may enrich an existing recording (artist spelling, album, artwork, ISRC or recording MBID) but must not replace a playable candidate.

## Search result presentation

- One row/card per recording identity.
- One canonical title, artist credit, album, artwork, and duration.
- Play is enabled only when a playable canonical copy or a same-recording authorized streaming alternative exists.
- Queue and fallback logic must never change the recording/version identity.
- If no legal in-app stream exists, present the recording as unavailable in AUREL rather than opening a third-party page.
- Distinguish genuine alternate recordings (live/remix/acoustic/etc.) as separate versions.
- Source counts and per-provider errors belong in developer diagnostics, not the consumer UI.

## Engineering safeguards

- Never scrape protected streams, bypass DRM, reuse leaked credentials, defeat paywalls, or remove mandatory attribution.
- Keep API credentials out of source control and client-visible logs.
- Validate the actual playback URL and authorization immediately before playback.
- Permanent audio downloads are disabled. Preserve item-level offline-rights evidence separately for audit, but never create new local audio files or a persistent stream cache.
- Treat catalogue metadata, artwork, audio streams, and download permission as separate capabilities.
- Re-review each provider's current developer terms before release.

## Current implementation note

The catalogue collects multiple providers with per-source failure isolation, groups matches through `lib/data/catalog/catalog_identity.dart`, enriches missing descriptive metadata, selects one authorized playable candidate and places metadata-only results after playable recordings. The ranking rules are centralized in `lib/data/catalog/catalog_ranking.dart`. `lib/data/catalog/local_track_priority.dart` and legacy download services remain only as compatibility code; the controller clears old managed audio and the current product does not save permanent audio. Last.fm is gated on a key and written approval; its artwork is not reused, its data is excluded from the generic catalogue cache, and public use still requires approved attribution and catalogue links. CI validates the model, ranking, identity, provider parsers and services; live provider authorization and physical Android-device QA remain separate release gates.


## Streaming-only library and privacy

AUREL does not keep a local music-file collection, does not request Android audio-library permissions, does not query MediaStore and does not scan phone folders. Audio streams from the authorized provider after the listener presses Play. Short in-memory playback buffers and bounded metadata/artwork caches are allowed; permanent audio files and app-managed offline audio caches are not. The former Downloads view is Listening History. Favourites, playlists, profile data and bounded recent-history metadata may sync through Firebase Spark, within its quotas; they are not the global music catalogue and never contain audio.


## Recording and artist identity safeguards

- When a candidate is added to an existing recording group, it must be compatible with every current member. An identifier-free result cannot bridge two groups whose verified ISRCs or recording MBIDs conflict.
- Two conflicting ISRCs are a hard separation even if another catalogue field happens to match. A shared exact ISRC can reconcile different catalogue MBIDs; otherwise conflicting MBIDs remain separate.
- A stable track ID within the same provider remains authoritative for that provider record.
- Artist pages inspect the artist credits on a recording's retained same-recording alternatives. This prevents a correct artist result being dropped merely because the preferred provider uses a different spelling or a featured-artist credit.
- Featured-artist matching is by complete credited name, not a partial substring, to avoid incorrectly attributing tracks to similarly named artists.
- Artist-page track lists group verified same-recording copies with the same identity policy as global search and preserve the ranked alternatives.

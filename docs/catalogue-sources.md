# AUREL music catalogue: no-cost source policy

This document describes the default provider configuration. A free API does not automatically mean that every recording may be embedded, streamed, or redistributed in a mobile app. AUREL only exposes a playable URL when the provider and the individual recording permit the intended use.

## Enabled in the no-cost baseline

| Source | Role | Access and usage notes |
| --- | --- | --- |
| Audius | Search, trending and playable audio | Public API access works without a key; the optional API key is a rate-limit credential. Use only tracks that the API exposes as streamable. |
| Jamendo | Search, popular tracks and genre discovery | Requires the registered application ID. AUREL combines popular tracks with one fuzzy-tag OR search across lounge, classical, electronic, jazz, pop, hip-hop, relaxation, rock, songwriter, world, metal and soundtrack, then deduplicates the combined results. Jamendo's free API access is for non-commercial apps; AUREL stays ad-free and subscription-free. Its API terms prohibit designing the app for offline access, so AUREL streams Jamendo tracks only and never offers them as downloads. |
| Internet Archive | Open audio search and playback | Uses the public Advanced Search and item metadata APIs. A track is surfaced only when its item has an explicitly supported CC BY, CC BY-SA, CC0 or Public Domain Mark declaration and a public audio file. |
| Openverse | Openly licensed audio search | Uses anonymous API access in the default app configuration. The response's individual license, media type, secure media URL and source page are checked before playback. |
| Wikimedia Commons | Open audio search and playback | Uses the public MediaWiki API. A track is surfaced only when its audio MIME type, secure file URL and individual license metadata pass validation. |
| ListenBrainz | Discovery metadata | Metadata only; it never supplies a fabricated audio stream. |
| MusicBrainz | Recording and artist metadata | Metadata only; it never supplies a fabricated audio stream. |

## Optional providers kept disabled by default

- SoundCloud: requires approved API access and a permitted playback method. A source is not activated merely because a client ID exists.
- Spotify: metadata only. It requires the optional token-broker path, so it is not called in the no-cost baseline.
- Apple Music: metadata only. It requires Apple developer signing credentials and the optional token-broker path, so it is not called in the no-cost baseline.
- Last.fm: metadata only and disabled until the required written approval and API configuration exist.

The optional SoundCloud, Spotify and Apple Music paths are controlled by MusicCatalogService flags. All three default to false.

## Reviewed but not integrated as playable sources

- Free Music Archive: its official developer page says its API was shut down, direct hotlinking is not allowed, and app developers must not forward user searches or scrape returned HTML without explicit approval.
- Free To Use: its free license is restricted to user-generated content and excludes digital products such as mobile apps. App use needs a separate license.
- Freesound: the API is free only for non-commercial use; its terms also prohibit using the API to replicate Freesound. It is primarily a sound-effects library rather than a full music streaming catalogue.
- ccMixter: it offers a public query API for third-party apps, but individual uploads have different Creative Commons terms. AUREL will not guess a stream URL or treat a metadata/search link as audio. Add it only after its current per-upload license and actual media endpoint are validated end-to-end.

## Rules that apply to every provider

1. Never present metadata-only results as playable.
2. Do not download unless the specific recording explicitly permits it.
3. Keep the original source page, license URL/name and creator attribution with every open-licensed track.
4. Do not merge different recordings or meaningful versions just to inflate the result count.
5. Respect provider rate limits; do not scrape websites or bypass access controls.
6. No paid plan, billing enablement or new paid developer account is required by the default configuration.
7. Jamendo audio is stream-only in AUREL; never enable Jamendo offline downloads or persistent copies.

## Official references

- Audius API: https://docs.audius.org/
- Jamendo API: https://developer.jamendo.com/v3.0
- Internet Archive APIs: https://archive.org/developers/
- Openverse API: https://api.openverse.org/v1/
- Wikimedia Commons API: https://www.mediawiki.org/wiki/API:Main_page
- ListenBrainz API: https://listenbrainz.org/api/
- MusicBrainz API: https://musicbrainz.org/doc/MusicBrainz_API
- Free Music Archive app developers: https://freemusicarchive.org/app-developers
- Free To Use license: https://freetouse.com/license
- Freesound API terms: https://freesound.org/docs/api/terms_of_use.html
- ccMixter query API: https://ccmixter.org/query-api
- ccMixter licensing overview: https://ccmixter.org/about

# AUREL — Approved Visual Reference

## Authority

The owner-approved AUREL showcase artwork supplied for this project remains the visual source of truth. It defines the V1 brand and screen language. It is not a mood board.

Do not redesign, reinterpret, recolor or replace the identity with another visual direction. Functional updates must retain the approved composition and premium visual treatment.

## Brand lock

- Product name: AUREL
- Tagline: Feel the Music
- Mark: the approved champagne ribbon-shaped capital A stored at \`assets/branding/aurel_app_icon.jpg\`
- Primary surfaces: near-black and charcoal
- Brand accents: champagne gold, warm silver and restrained warm highlights
- Typography: clean, elegant sans-serif with clear hierarchy and generous spacing
- Shape language: rounded dark surfaces, soft edges, restrained borders and subtle glow
- Do not replace the brand mark with a generic music note or another monogram.
- Do not introduce a new dominant colour palette, theme selector, promotional banners or decorative controls.
- Keep the current single Champagne Noir theme.

## Required screen composition

1. **Splash:** centered approved A mark, AUREL wordmark, “Feel the Music”, dark cinematic background and restrained loading indicator.
2. **Home:** greeting, compact search field, featured music card, “Browse by Category” three-column grid, mini player and five-item bottom navigation.
3. **Search:** one search field, trending search chips, artist discovery and playlist discovery in a vertically organized dark screen.
4. **Now Playing:** large square artwork, track and artist metadata, favourite/action controls, Harmony progress waveform and transport controls, with a lyrics entry point.
5. **Library:** “Your Library”, horizontal tabs for Playlists / Liked Songs / Albums / Artists, compact artwork rows, and a Listening History entry.
6. **Playlist detail:** prominent cover artwork, title, creator/track count, play action and track list.
7. **Listening History:** AUREL's recent listening records, with track title, artist and artwork. This replaces the former Downloads concept; it is not a list of locally saved audio files.
8. **Profile:** account identity, selected username, Music Lover subtitle, concise settings rows and AUREL information. The sample username in reference artwork is placeholder copy.

## Navigation and interaction

- Keep the user inside AUREL for supported search, authorized playback, lyrics, queue, favourites, playlists and listening history.
- Keep one persistent mini player above the bottom navigation when a track is active.
- Bottom navigation order: Home, Search, Library, History, Profile.
- Every visible control must perform a real action. Do not add decorative controls that appear functional but do nothing.
- Do not send the user to another music app or browser to complete an essential AUREL flow. When a provider cannot lawfully provide playback inside AUREL, show the real unavailable state rather than a fake Play button.
- A track is streamed only from a provider that authorizes the exact recording/version and the intended in-app playback method.

## Streaming-only storage boundary

These product decisions supersede earlier visual mockup references to offline downloads:

- AUREL does not permanently download or cache full audio files.
- Browsing, searching, opening an artist/album, favouriting, adding to playlists or viewing history never saves audio.
- Short in-memory playback buffers and bounded metadata/artwork cache are allowed; they are not permanent audio files.
- The Listening History view stores track metadata only.
- AUREL does not scan MediaStore, request phone-wide audio permissions, import unrelated phone files or use another music app's local files.
- Account sync restores username/profile metadata, favourites, playlists and bounded listening-history metadata. Audio bytes are never uploaded or restored from cloud.
- Provider download flags may be recorded as rights evidence for audit; they do not enable a download button or offline playback in the current product.

## Change control

A visual change that materially departs from the supplied reference requires explicit owner approval. Prefer implementation corrections, spacing refinements, responsive layout fixes and functional completion over new design ideas.

## Owner-approved refinements (2026-11-25)

These refinements extend the visual reference without changing its composition:

- The display name is user-selected. The example username in the reference is not hard-coded.
- Google and email/password sign-in are available inside AUREL Settings → Account & Sync.
- Account sync restores listening-history metadata, favourites and playlists after reinstall.
- If cloud credentials are not configured for a build, show an honest setup state; never display fake successful sign-in.
- Do not show a whole-phone storage meter or browse/import device files.

## Owner clarification (2026-11-26)

The app is not a phone-wide music browser or local-file importer. The former Downloads area is now Listening History, and its rows represent played recordings and metadata only.

## Owner-approved visual refinement (2026-11-27)

The updated AUREL screen image extends the existing reference; it does not replace the fixed brand identity.

- Keep the same ribbon-A mark, AUREL wordmark, “Feel the Music” tagline, near-black surfaces and champagne-gold accents.
- Use a restrained glass treatment only on selected high-value surfaces: the Search field and Mini Player. Keep other surfaces crisp and dark with restrained champagne borders.
- Do not blur the whole screen, introduce a new theme selector, add a dominant new colour or apply glass to every card.
- Keep the Profile identity panel, Listening History summary and Now Playing artwork frame in crisp dark styling unless the supplied reference explicitly shows a subtle accent.
- “Harmony” is the single built-in visualizer style, integrated directly into the horizontal seek/progress bar. It is the progress waveform itself, not a separate circle or panel.
- Harmony uses compact champagne-and-warm-silver waveform columns with a gentle harmonic pattern while playback is active. The completed section shows progress, and the playhead remains clearly visible.
- Tapping or dragging the waveform seeks to that position. Pause freezes the animated pattern; playback resumes its motion.
- Do not request microphone permission or scan device audio.

## Lyrics quality requirements (2026-11-27)

- Show only lyrics returned by an authorized/licensed lyrics source. Never fabricate missing lines or silently substitute another recording's lyrics.
- Match exact normalized title and credited artist; prefer the matching album and closest duration.
- Reject a candidate whose known duration differs from the playing recording by more than eight seconds.
- Use synchronized subtitles when the source provides them; plain licensed lyrics may be fallback where the user's API plan permits.
- Synchronized lines follow player position, auto-scroll to the active line and remain tappable to seek.
- Validate subtitle timestamps and discard invalid/out-of-range lines.
- Keep lyrics in memory only; do not persist copyrighted lyric text in the library or cloud backup.
- Keep the provider copyright notice visible whenever it is supplied, and state clearly when lyrics are unavailable, restricted, instrumental or need API configuration.

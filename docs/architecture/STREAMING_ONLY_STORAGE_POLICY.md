# AUREL streaming-only storage policy

## Device behavior

AUREL's catalogue is cloud-first and online-only. The 100-million target is a remote index of
unique recording metadata, not 100 million media files and not a local library
download. The Android app requests a small page when a user searches or browses
and does not preload the complete catalogue.

Audio is requested from an authorized provider only after the user presses
Play. The player may hold short in-memory playback buffers to keep the stream
continuous. AUREL must not write streamed audio to permanent files or maintain
an app-managed offline music cache.

Browsing, searching, favoriting, saving a playlist, opening an artist page or
viewing history must never download audio. The Downloads tab is replaced by
Listening History. Permanent offline audio saving is disabled in the product.

On startup, AUREL removes any legacy files located in its private AUREL
Downloads directory and clears the local download registry. It does not touch
the user's original music folders or other application data.

## What remains on the device

AUREL may store compact user-owned state: account credentials through the
platform's secure auth SDK, favorites, playlist metadata, recently played
recording IDs, and necessary app preferences. Artwork and search responses
must use bounded caches. Audio data must not be persisted by AUREL.

The user's own existing device music, if enabled under the local-library
feature, is not copied, moved or modified by AUREL.

## Remote catalogue

PostgreSQL and the AUREL Catalog API hold recording metadata, identity links,
release appearances, popularity evidence and source provenance. The mobile
client requests only one page at a time through keyset cursors. The API does
not return audio URLs.

A metadata record is not a playable song. AUREL only streams an exact
recording/version when an approved provider separately supplies an authorized
full-length in-app playback route. The selected provider remains responsible
for media delivery, access rules, availability and attribution.

## Counters

Keep separate counts for unique indexed recordings, popularity-backed
recordings, currently playable recordings and currently downloadable
recordings. The last counter is an audit of provider rights only; it does not
enable download UI or local saving in the current AUREL product.

No 100-million import or production catalogue deployment is claimed until a
real database has been populated, deduplicated and queried from the deployed
API. No paid cloud service or billing may be enabled without explicit approval.

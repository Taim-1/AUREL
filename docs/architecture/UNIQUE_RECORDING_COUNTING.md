# AUREL unique recording identity and counting standard

**Reviewed:** 2026-11-29  
**Target:** 100,000,000 distinct sound-recording identities, without duplicate provider copies.

## What counts as one

AUREL counts a distinct **sound recording**, not a track-list row, release appearance, provider response, upload, album, listen or search result.

One canonical recording may have multiple provider records, release appearances, artwork choices and stream routes. Those are attached to one recording identity and count once.

A materially different recording/version remains separate when supported by reliable evidence. Examples include a genuinely different live performance, remix, acoustic recording, instrumental, demo, radio edit or remaster. A mere alternate spelling, duplicate upload or different container/bitrate is not automatically a new recording.

## Evidence hierarchy

1. **MusicBrainz Recording MBID** — primary canonical recording key when verified.
2. **ISRC** — strong cross-provider evidence when syntactically valid and consistent with title, credited artist and recording/version. A conflict is a hard reason not to merge.
3. **Provider-native identity** — authoritative only within that provider; it prevents the same provider record being inserted twice but does not automatically prove cross-provider identity.
4. **Conservative metadata match** — normalized title + credited artist + duration within five seconds, only when there are no conflicting verified identifiers and the version qualifiers agree.
5. **Uncertain record** — remains unmerged and does not contribute to the verified global unique count until resolved.

Never merge solely on title. Do not use a popularity canonicalization map to erase genuine recordings or versions. Preserve original MBIDs and provider identifiers even when a separate canonical grouping is used for popularity calculations.

## Exact counters

AUREL must expose separate internal counters:

- provider records seen: raw records fetched from all sources.
- unique provider records: provider-native records after exact duplicate removal.
- verified unique recordings: canonical recording identities after conservative cross-source matching.
- unresolved recording candidates: records with insufficient evidence for confident deduplication.
- popularity-backed recordings: verified identities with traceable popularity evidence.
- playable unique recordings: verified identities with a currently authorized full-length in-app stream.
- download-eligible recordings: verified identities for which individual terms explicitly allow offline saving (audit only; permanent audio saving is disabled by product policy).

Only verified unique recordings can be compared with the 100-million target. Do not add counters together.

## Required record provenance

Every source record should retain:

- provider name and provider record ID;
- original source URL or provider landing page;
- retrieved-at timestamp and source snapshot/version;
- MusicBrainz Recording MBID and/or validated ISRC where available;
- title, credited artist, duration and explicit version qualifiers;
- license/rights evidence and attribution, when relevant;
- playback capability and current playback validation status, separately from metadata.

The source record must be traceable so that a duplicate merge can be reversed if later evidence shows that two performances are different.

## Audit and deduplication procedure

1. Validate the source response and its pagination.
2. Normalize identifiers and reject malformed ISRCs.
3. Find a candidate by exact MBID, then exact valid ISRC.
4. Reject automatic merging when verified identifiers conflict.
5. For records without shared identifiers, require title, credited artist and duration agreement plus compatible version qualifiers.
6. Keep uncertain candidates separate and exclude them from the verified global count.
7. Attach provider records and allowed stream routes to the canonical recording.
8. Run regression cases for duplicate copies, different remixes, live versions, reissues, medleys, remasters and missing duration.
9. Recompute and store a reproducible count for the exact source snapshot and matching-rules version.

## Current verified status

- The repository previously audited contained **zero bundled audio files** and no populated production catalogue database.
- The project has ingestion code and source adapters; having an importer or API adapter does not mean its catalogue has been ingested.
- MusicBrainz reported 41,174,737 Recording entities, 59,310,516 Track entities and 6,476,626 Recording entities with ISRCs on 2026-11-29. Track entities are release-track appearances, not unique recordings. These are metadata entities, not playable files and not AUREL's imported count.
- MusicBrainz release-track appearances (59,310,516 at the same snapshot) must not be counted as unique recordings.
- AUREL's repository has zero imported production recordings; the global unique total across providers remains unknown because no complete distributed index is deployed.
- Jamendo's official API documentation advertises more than 500,000 tracks, but these provider entries are not globally deduplicated against other sources. Its non-commercial API tier advertises up to 35,000 monthly API requests.
- Openverse limits search to the top 10,000 relevant/recent results per query; this is not an exhaustive export or unique-song count.
- No source-wide verified unique count is established for Audius in the official API reference reviewed.
- AUREL currently has no evidence for 100 million verified unique recordings. The target remains unmet.

## Acceptance test for the 100-million claim

AUREL may state “100 million unique recordings indexed” only when all of the following are true:

- at least 100,000,000 canonical recording identities are queryable from the actual deployed index or from a complete, auditable distributed index;
- all provider copies are mapped to canonical identities or explicitly counted as unresolved and excluded;
- recording versions have not been incorrectly collapsed;
- every imported source's license and data-use terms have been reviewed;
- the count is reproducible from a named source snapshot, import run and matching-rules version;
- the production search path can retrieve records beyond the first API result pages without faking totals;
- the service has passed storage, query, rate-limit and failure testing under the no-billing deployment.

Until then, report the actual measured count, including zero when no production index has been populated. Never use an aspiration, source's total item count, search-hit count or release appearance count as AUREL's actual library size.

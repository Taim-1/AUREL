# AUREL MusicBrainz bulk metadata importer

This tool imports only the CC0 core fields from official MusicBrainz JSONL snapshots.
It is a metadata ingestion tool, not an audio downloader or streaming service.

## Required inputs

The JSON snapshot is published as separate XZ-compressed tar archives for Artist,
Recording and Release entities. The Release archive is essential: the standalone
Recording archive contains only standalone recordings, while most recordings are
embedded in Release entities. The importer consumes all three and deduplicates
recording identities by MusicBrainz Recording MBID.

The importer stores release-track appearances separately from recording identities.
A recording appearing on five editions of an album is one recording and five
release-track appearances. Different Recording MBIDs remain distinct, which
preserves different mixes, edits and live versions.

Only explicitly selected core fields are written. The importer does not store
annotations, genres, ratings or tags because those JSON dump fields have a
separate CC BY-NC-SA 3.0 licence.

## Security and integrity

1. Download the three archives and their adjacent .asc signatures from the same
   official MusicBrainz JSON snapshot directory.
2. Import the official MusicBrainz signing public key using the instructions in
   the JSON Data Dumps documentation.
3. The importer verifies each signature and requires the pinned signing-key
   fingerprint before opening the database.
4. Database writes and the per-file checkpoint are committed in the same
   transaction. Re-running the same snapshot resumes from the last committed
   JSONL line; re-running a completed file is a no-op.

The importer streams the .tar.xz archives and the internal JSONL member. It does
not extract multi-gigabyte JSON files to disk or hold the entire catalogue in
memory.

## Database

Use a PostgreSQL database that you operate and have capacity to store. The tool
does not create cloud resources, start paid billing, download snapshots, or send
records to an AUREL service. Set the database URL in the environment variable
AUREL_CATALOG_DATABASE_URL.

Install the optional PostgreSQL adapter:

    python -m pip install -r tool/catalog_ingestion/requirements.txt

Example:

    export AUREL_CATALOG_DATABASE_URL='postgresql://USER:PASSWORD@HOST:5432/DB'
    python -m tool.catalog_ingestion.musicbrainz_jsonl_importer \
      --snapshot-id 20261128-001001 \
      --artist-dump ./artist.tar.xz \
      --artist-signature ./artist.tar.xz.asc \
      --recording-dump ./recording.tar.xz \
      --recording-signature ./recording.tar.xz.asc \
      --release-dump ./release.tar.xz \
      --release-signature ./release.tar.xz.asc

The password should be managed through an environment variable or local secret
manager, not committed to GitHub. Do not place the database URL in shell history
on a shared computer.

## Important limits

MusicBrainz metadata does not contain music audio and grants no right to play
commercial recordings. An indexed recording remains metadata-only until another
source independently verifies an authorized playable stream for that exact
recording/version.

This importer is a self-hosted ingestion foundation. It does not claim that the
100-million target has been reached, and it does not provision the substantial
storage, indexing, backups or network capacity needed for a production-scale
catalogue.



## ListenBrainz aggregate popularity (optional)

A separate importer adds both all-time and recent public-community popularity
signals by MusicBrainz Recording MBID. It reads the matched MBID and the UTC
listen date from each transient input row, then stores only per-recording
totals and per-recording/per-day counts. It does not persist usernames, user
IDs, precise timestamps, artist text, track titles or raw listen events.

Full dumps establish a new base snapshot. Daily incremental dumps are attached
to that base. A newer full snapshot replaces the active base for the view, so
old increments are no longer included. This matters because incremental dumps
do not carry deleted listens; a full snapshot is required to correct those
counts.


The importer also requires an explicit `--window-end-date YYYY-MM-DD` for
each full or incremental archive. It stores daily recording aggregates only
for the 90-day window ending on that UTC date. The database exposes
`aurel_listenbrainz_current_recording_popularity_30d` and
`aurel_listenbrainz_current_recording_popularity_90d` views. These help
distinguish currently rising recordings from tracks whose community listen
count is mostly historical. The all-time view remains available separately.

Example full import:

    python -m tool.catalog_ingestion.listenbrainz_popularity_importer \\
      --archive ./listenbrainz-listens-dump.tar.zst \\
      --snapshot-id 20261115-full \\
      --kind full \\
      --window-end-date 2026-11-15

Example incremental import:

    python -m tool.catalog_ingestion.listenbrainz_popularity_importer \\
      --archive ./listenbrainz-listens-incremental.tar.zst \\
      --snapshot-id 20261116-incremental \\
      --base-snapshot-id 20261115-full \\
      --kind incremental \\
      --window-end-date 2026-11-16

The 90-day window is anchored to the supplied dump date for reproducibility.
Resuming a partially imported archive with a different anchor date is rejected.
Incrementals must be imported in chronological order and against the currently
active full snapshot. A newer full dump resets the daily base and causes all
incrementals attached to the older base to drop out of the active views.


Install the optional Zstandard reader (it is included in requirements.txt):

    python -m pip install -r tool/catalog_ingestion/requirements.txt

Import a full public-listens snapshot:

    export AUREL_CATALOG_DATABASE_URL='postgresql://USER:PASSWORD@HOST:5432/DB'
    python -m tool.catalog_ingestion.listenbrainz_popularity_importer \
      --archive ./listenbrainz-listens-dump.tar.zst \
      --snapshot-id 20261115-full \
      --kind full

Then import each subsequent daily incremental dump against that active base:

    python -m tool.catalog_ingestion.listenbrainz_popularity_importer \
      --archive ./listenbrainz-listens-incremental.tar.zst \
      --snapshot-id 20261116-incremental \
      --base-snapshot-id 20261115-full \
      --kind incremental

The aggregate view is named
aurel_listenbrainz_current_recording_popularity. This is a popularity signal
from ListenBrainz's public community, not a worldwide stream-count metric and
not a unique-song counter. Unmatched listens are deliberately ignored rather
than fuzzy-matched by title and artist.




## Refreshing indexed popularity rankings

The read-only API uses three pre-ranked PostgreSQL materialized views rather
than re-aggregating and sorting the complete ListenBrainz datasets for every
mobile request:

- all-time public-community listen events;
- rolling 30-day public-community listen events;
- rolling 90-day public-community listen events.

Apply the updated schema.sql once to create the materialized views and their
unique/ranking indexes. The MusicBrainz and ListenBrainz CLI importers refresh the ranking views
automatically after a complete active snapshot has committed. After that,
schedule a daily refresh so the rolling windows advance even on days without
a new dump:

    python -m tool.catalog_ingestion.refresh_popularity_rankings

The command reads AUREL_CATALOG_DATABASE_URL from the environment, uses
REFRESH MATERIALIZED VIEW CONCURRENTLY, and does not print credentials.
It must run with a database role that can refresh the views. Run it after
every completed ListenBrainz full/incremental import and at least once daily
so the 30-day and 90-day windows keep moving forward.

The first schema installation creates populated empty views. Once source
aggregates are imported, run the refresh command before expecting non-empty
popularity results from /v1/catalog/popular. This keeps the API fast while
the active ingest and base views remain the authoritative source data.

## Exporting a bounded D1 catalogue snapshot

The optional exporter bridges an already-imported PostgreSQL snapshot to the
small, read-only Cloudflare D1 metadata cache. It is deliberately not a second
MusicBrainz importer and does not create or populate infrastructure by itself.

Requirements:
- An active, complete MusicBrainz Artist/Recording/Release snapshot in the
  PostgreSQL schema described above.
- The ListenBrainz full/incremental aggregate snapshots imported and the
  all-time, 30-day and 90-day materialized ranking views refreshed.
- A local PostgreSQL database URL supplied through
  `AUREL_CATALOG_DATABASE_URL`. The exporter connects with PostgreSQL
  default-transaction read-only mode.

Example:

    python -m tool.catalog_ingestion.d1_snapshot_exporter \
      --output ./aurel-catalog.d1-snapshot.sql \
      --max-records 10000 \
      --max-estimated-d1-bytes 104857600 \
      --replace-existing

Safety and scope:
- The default is at most 10,000 distinct MusicBrainz Recording MBIDs and a
  100 MiB estimated storage budget. Code-enforced absolute caps are 50,000
  records and 350 MiB estimated storage.
- INSERT statements are batched below 80 KB by default, under D1's 100 KB
  statement-length limit. The generated SQL file is also size-capped.
- Only CC0-1.0 MusicBrainz core metadata is exported. ListenBrainz contributes
  aggregate counts only; user IDs, usernames, raw events and listen timestamps
  are not exported.
- The file contains no stream URLs, download URLs, audio, playback flags or
  provider credentials. Metadata indexing never grants playback permission.
- The SQL is a full replacement of the bounded D1 rows, so the CLI requires
  the explicit `--replace-existing` opt-in. It deletes old popularity rows
  before recordings, then inserts recordings and their popularity rows.
- The exporter writes a local SQL file atomically and refuses to overwrite an
  existing file unless `--overwrite` is passed. It does not call Cloudflare.
- The estimated storage calculation is a planning guard, not a guarantee of
  actual database usage. Check actual D1 size and remaining quota, and test on
  a separate/empty D1 database before replacing an existing index.
- Never commit the generated `*.d1-snapshot.sql` file or a database URL.

The exporter does not download source dumps, provision PostgreSQL, provision
D1, create a Worker binding, deploy the Worker, or claim that the global
100-million target has been reached. See `cloud/worker/DEPLOYMENT.md` for the
manual D1 import and post-import verification steps.

## MusicBrainz canonical recording map (optional)

MetaBrainz also publishes a CC0 canonical dataset twice monthly. Its
canonical_recording_redirect.csv maps each MusicBrainz Recording MBID to a
representative recording MBID and canonical release MBID. The map is useful for
rolling up ListenBrainz community popularity across alternate releases, but it
is not a legal-rights check and it is not a definitive "official version" flag.
The mapping may change between snapshots, and its own documentation says that
it can group singles, EP versions, live recordings and remasters together.

AUREL therefore keeps every original recording MBID. The canonical map is used
only by the optional popularity roll-up view; it must not overwrite track
identity, merge playback candidates or silently remove legitimate versions.

The archive is distributed as a .tar.zst file with an adjacent SHA-256 sidecar.
Verify the sidecar before import. The importer streams the CSV member directly
from the archive and stores each batch with its checkpoint in one PostgreSQL
transaction. It activates the new canonical snapshot only after the complete
CSV has been read.

Example:

    export AUREL_CATALOG_DATABASE_URL='postgresql://USER:PASSWORD@HOST:5432/DB'
    python -m tool.catalog_ingestion.musicbrainz_canonical_importer \
      --archive ./musicbrainz-canonical-dump-20261117-080003.tar.zst \
      --checksum-file ./musicbrainz-canonical-dump-20261117-080003.tar.zst.sha256 \
      --snapshot-id 20261117-080003

The SHA-256 sidecar verifies file integrity against the downloaded checksum. It
does not by itself prove the identity of the publisher; download the archive
and sidecar only from the official MetaBrainz dataset host.

The database view
aurel_listenbrainz_canonical_recording_popularity aggregates ListenBrainz
public-community listen events by canonical representative. It labels the
measure as community listen events, not worldwide streams. The number of
source recording variants remains available so the roll-up never hides how
many distinct recording MBIDs contributed.

MetaBrainz states that the dataset is CC0 and commercial use is allowed, while
also asking commercial users to sign up and financially support the Foundation.
AUREL has not enabled any paid support or cloud billing. Before a public
commercial deployment, the app's use classification and any support obligation
must be reviewed separately.


## Track-level playback-rights registry and honest progress counters

The metadata importers above never create playback permission. An audio
candidate must be matched to a real MusicBrainz Recording MBID and inserted
into `aurel_catalog_playback_candidates` only after a provider adapter has
checked the exact item. Provider-wide permission is held separately in
`aurel_catalog_provider_policies`.

Before the app can call a candidate playable, all of these conditions must
hold:

1. The provider policy is approved and permits playback in a public mobile app;
   the provider policy itself was reviewed within the last 90 days.
2. The candidate's stored provider-terms revision matches the currently
   approved provider policy, and the exact candidate has an allowed track-level
   playback basis and evidence URL reviewed within the last 90 days.
3. The candidate represents a full recording, not a preview or a sample.
4. Availability was verified within the last 24 hours and any supplied
   expiry has not passed.
5. The recording match is tied to a stable MusicBrainz Recording MBID and
   records how the match was made. A title/artist-only coincidence is not an
   exact identifier match.

The registry stores the stable provider track ID, not an expiring media URL or
an access token. The app asks the official provider adapter for a fresh
stream URL at playback time. Download permission is a separate per-track
field and also requires the provider policy to explicitly permit downloads.

For reporting, query:

    SELECT * FROM aurel_catalog_target_progress;

The view reports unique MusicBrainz recording metadata, release-track
appearances, artist records, ListenBrainz popularity-backed recordings,
canonical popularity groups, provider source copies, unique currently
playable recordings and unique currently downloadable recordings as separate
columns. Never sum them or treat a release appearance/provider copy as a new
song. The playable and downloadable counts use freshness windows and approved
provider policies rather than metadata presence alone.

No provider is approved by default by this schema. A provider policy must be
reviewed and explicitly marked approved before its candidates can count as
playable. This prevents a free API key, a preview URL, or a Creative Commons
metadata record from being mistaken for a right to stream a full recording.


## MusicBrainz snapshot activation and crash safety

MusicBrainz JSONL rows are written to snapshot-keyed staging tables. Existing
MBID tables act as identity registries; public catalogue reads use the
\`aurel_mb_*_current\` views, which expose only the active complete snapshot.

A snapshot becomes active only after all three entity dumps (Artist, Recording
and Release) have committed their final checkpoints. The active pointer is
switched in the same PostgreSQL transaction as the final Release batch. If a
download or import process stops midway, staged rows remain invisible and the
previous active snapshot continues to serve the catalogue. A partially imported
newer snapshot cannot replace an older complete one, and an older snapshot
cannot roll the active pointer backwards.

Use the same \`--snapshot-id YYYYMMDD-HHMMSS\` for all three dump archives.


## Read-only catalogue integrity audit

Before exporting a metadata snapshot or reviewing rollout readiness, run the
read-only integrity audit against the PostgreSQL catalogue:

    export AUREL_CATALOG_DATABASE_URL='postgresql://USER:PASSWORD@HOST:5432/DB'
    python -m tool.catalog_ingestion.catalog_integrity_audit

The audit runs in a PostgreSQL session with
`default_transaction_read_only=on`. It reports the active MusicBrainz
snapshot and whether all Artist/Recording/Release imports completed, active
ListenBrainz and canonical-map snapshot state, metadata/artist/ISRC integrity,
popularity coverage, stale rights-candidate references, and current playable
and downloadable counts.

Exit code 2 means the core metadata snapshot is missing or incomplete. Use
`--fail-on-warning` to return exit code 1 when optional popularity snapshots
or metadata integrity checks need attention. This tool reports state only; it
does not activate snapshots, repair rows, grant playback rights, or deploy
infrastructure. A zero playable/downloadable count is a measured result, not
a reason to weaken the provider-rights checks.

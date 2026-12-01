# AUREL Edge Worker deployment

The Worker provides public, read-only catalogue endpoints and a health/policy
manifest. It never proxies audio, stores user data, or makes metadata playable.
The catalogue endpoints require an optional Cloudflare D1 binding named
CATALOG_DB. Without that binding, they return an honest HTTP 503 response.

## Permanent zero-billing boundary

- Use Cloudflare Workers Free and D1 Free only.
- Do not attach a payment method, enable a paid plan, create R2 storage, or add
  automatic billing or a paid fallback.
- Do not use trial credits as a production dependency.
- When a free quota is exhausted, preserve local app functionality and degrade
  the cloud-only feature. Never retry through a paid service.
- D1 is a small bounded metadata index, not a 100-million-record database.
  The free storage allocation is insufficient for a full index with useful
  metadata and indexes.
- The Worker does not fetch provider audio, follow stream URLs, store audio, or
  expose provider tokens.

## Local verification

Requires Node.js 22 or later:

    cd cloud/worker
    npm test

The tests use an in-memory D1-compatible fake and do not require Cloudflare
credentials or a deployed database.

## Create and bind the optional D1 database

These steps create a resource in the Cloudflare account. They are intentionally
manual; AUREL must not enable billing or add a payment method.

1. In the Cloudflare dashboard, create a D1 database on the Free plan named
   aurel-catalog-free, or use the CLI:

       npx --yes wrangler@latest d1 create aurel-catalog-free

2. Copy the returned database ID. Do not add it to the tracked
   wrangler.toml; the deployment helper writes it only to a temporary,
   git-ignored configuration file.

3. Authenticate Wrangler:

       npx --yes wrangler@latest login

4. Deploy through the guarded helper from the repository root. It applies the
   schema and deploys the Worker in one operation. Supply the D1
   database ID returned by Cloudflare; it is an identifier, not an access token:

       AUREL_D1_DATABASE_ID="<DATABASE_ID_FROM_CLOUDFLARE>" \
         bash cloud/worker/scripts/deploy-free.sh

   The helper creates a temporary Wrangler config containing the D1 binding,
   applies the migration, deploys the Worker, and deletes the temporary config.
   It never creates a paid resource, attaches billing, or stores the database
   ID in Git. To run post-deployment smoke checks as part of the same command,
   also set AUREL_WORKER_BASE_URL to the HTTPS workers.dev URL printed by
   Wrangler:

       AUREL_D1_DATABASE_ID="<DATABASE_ID_FROM_CLOUDFLARE>" \
       AUREL_WORKER_BASE_URL="https://<worker>.<account>.workers.dev" \
         bash cloud/worker/scripts/deploy-free.sh

5. Verify the Worker manually if you did not set AUREL_WORKER_BASE_URL:

       curl https://aurel-edge.<your-account-subdomain>.workers.dev/healthz
       curl https://aurel-edge.<your-account-subdomain>.workers.dev/v1/manifest
       curl "https://aurel-edge.<your-account-subdomain>.workers.dev/v1/catalog/search?q=lana"

Do not paste Cloudflare tokens, account credentials or private keys into chat or
GitHub. Wrangler's interactive login stores authentication locally; never commit
local auth/configuration files.

## API

GET /healthz returns a minimal health status.

GET /v1/catalog/stats returns actual counts for the optional bounded D1 index,
its source snapshots and popularity-backed rows. The global 100-million count
remains null because this database is only a partial MusicBrainz metadata subset.

GET /v1/manifest returns provider roles, zero-billing policy and the truthful
catalogue state. The 100-million value is only a target. The verified global
count remains null until a complete, auditable global identity set exists.

GET /v1/catalog/search?q=<query>&limit=<1..50>&cursor=<opaque> searches the
optional D1 FTS5 index. It accepts one to eight words, returns metadata-only
MusicBrainz recording entities and uses an opaque, query-bound keyset cursor.
It never returns audio URLs or playback flags. Only valid MBIDs and ISRCs are
emitted.

GET /v1/catalog/popular?window=<all_time|30d|90d>&limit=<1..50>&cursor=<opaque>
returns recording metadata joined to aggregated ListenBrainz public-community
counts. These are ListenBrainz community listen events, not worldwide streams
and not additional songs. The response is metadata-only.

If CATALOG_DB is not bound, catalogue endpoints return 503 with
catalogue_unavailable. Database failures also return a generic 503 without
exposing internal details. Free-quota exhaustion must be handled as a degraded
cloud feature; the app can continue federated provider search where providers
are reachable.

## Methods and security

- GET, HEAD and OPTIONS are supported; public writes are not exposed.
- Unknown routes return 404 and unsupported methods return 405.
- SQL parameters are bound; dynamic SQL identifiers are selected from a fixed
  allowlist.
- Search cursors are bounded and tied to the normalized query or popularity
  window. They are pagination hints, not authorization tokens.
- Public responses contain no user data, provider secrets, signed media URLs or
  audio bytes.
- Keep required source attribution in the client/source metadata where needed.

## Data ingestion scope and limits

The D1 schema accepts only CC0 MusicBrainz core recording metadata fields. FTS
triggers synchronize the text index with recording rows. Popularity rows store
aggregate counts only; no ListenBrainz usernames, user IDs, raw listens or event
timestamps are imported into D1.

AUREL has not populated a production D1 database or verified a global
unique count. The PostgreSQL MusicBrainz/ListenBrainz importers are still
separate portable tools; the bounded exporter below is a manual bridge from an
already imported active PostgreSQL snapshot into a small D1 metadata subset.
It is not an automatic ingestion service and does not download upstream dumps,
create PostgreSQL resources, upload SQL, or deploy the Worker.

### Generate a bounded popularity-first snapshot

Only run this after an authorized operator already has an active, complete
MusicBrainz CC0 snapshot and the three ListenBrainz aggregate ranking views in a
PostgreSQL database. This local exporter opens PostgreSQL in read-only mode.

From the repository root:

```bash
python -m pip install -r tool/catalog_ingestion/requirements.txt
export AUREL_CATALOG_DATABASE_URL='postgresql://USER:PASSWORD@HOST:5432/DB'
python -m tool.catalog_ingestion.d1_snapshot_exporter \
  --output ./aurel-catalog.d1-snapshot.sql \
  --max-records 10000 \
  --max-estimated-d1-bytes 104857600 \
  --replace-existing
```

The default export is capped at 10,000 distinct MusicBrainz Recording MBIDs
and a 100 MiB planning estimate. Absolute code caps are 50,000 records and
350 MiB estimated D1 storage; each INSERT statement is kept below 80 KB by
default (with a hard code cap below D1's 100 KB SQL-statement limit). The query
orders rows using ListenBrainz all-time, 30-day and 90-day aggregate signals,
then uses the MusicBrainz MBID as a stable tie-breaker.

The exporter accepts only rows marked CC0-1.0. It writes recording identity,
title/artist metadata, valid ISRCs, source snapshot and aggregate popularity.
It never exports audio, stream/download URLs, provider credentials, ListenBrainz
usernames, user IDs or raw listen events. The output is a full-replacement SQL
snapshot: it contains DELETE statements for the two bounded index tables before
the INSERT batches. The `--replace-existing` flag is required because of this
destructive replacement behavior. Generated `*.d1-snapshot.sql` files are
ignored by Git and must not be committed or shared with credentials.

**Important:** estimated storage is a planning guard, not a guarantee of actual
D1 size. Before importing, check the target database's real size and remaining
Free quota with the Cloudflare dashboard or `npx wrangler d1 info aurel-catalog-free`.
Use a new/empty test D1 database first. If replacing an existing index, create
and verify a backup before proceeding; do not rely on the generated SQL as a
backup or on an untested import to preserve the previous data.

### Review and manually import

Inspect the generated SQL locally. Confirm that the target is a Cloudflare
Workers Free / D1 Free database, that it has enough space for rows plus FTS and
indexes, and that the source snapshot is the one intended for this bounded
cache. Apply the Worker migration first using the deployment helper above.
Then, only after those checks, the manual import command is:

```bash
npx wrangler d1 execute aurel-catalog-free --remote --file=./aurel-catalog.d1-snapshot.sql
```

Use the actual D1 database name created in your account if it differs. Do not
attach billing or add a payment method. The exporter does not run this command
for you and does not make a remote request.

After import, verify actual data rather than assuming success:

```bash
npx wrangler d1 execute aurel-catalog-free --remote --command="SELECT COUNT(*) AS indexed FROM recordings"
npx wrangler d1 execute aurel-catalog-free --remote --command="SELECT COUNT(*) AS popularity_backed FROM recording_popularity"
```

Then check the deployed read-only endpoints `/v1/catalog/stats`,
`/v1/catalog/search?q=lana` and `/v1/catalog/popular?window=30d`.
The D1 index remains a bounded CC0 metadata subset; it is not an audio library,
does not grant playback rights, and is not the 100-million global catalogue.
The verified global unique-recording count remains unknown.

The Worker remains undeployed until the account owner creates and binds the
optional D1 database and deploys it. No account credentials are needed in chat.

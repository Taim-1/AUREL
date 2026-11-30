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

2. Copy the returned database ID into the local cloud/worker/wrangler.toml
   by adding:

       [[d1_databases]]
       binding = "CATALOG_DB"
       database_name = "aurel-catalog-free"
       database_id = "<DATABASE_ID_FROM_CLOUDFLARE>"

   Do not commit credentials. A D1 database ID is an identifier, not a secret,
   but avoid publishing account-specific configuration unnecessarily.

3. Apply the schema:

       npx --yes wrangler@latest d1 execute aurel-catalog-free --remote --file=migrations/0001_catalog.sql

4. Authenticate Wrangler:

       npx --yes wrangler@latest login

5. Deploy through the guarded helper from the repository root. Supply the D1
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

6. Verify the Worker manually if you did not set AUREL_WORKER_BASE_URL:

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

AUREL has not populated this D1 database, imported a production snapshot or
verified a global unique count. The existing PostgreSQL bulk importers remain
portable engineering tools and are not an automatic D1 ingestion pipeline.
Do not attempt to import a huge dump through ad hoc SQL batches and do not
describe this small D1 cache as the 100-million index.

The Worker remains undeployed until the account owner creates and binds the
optional D1 database and deploys it. No account credentials are needed in chat.

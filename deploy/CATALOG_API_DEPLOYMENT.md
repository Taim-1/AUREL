# Deploying the AUREL read-only catalogue API

This container serves recording metadata and ListenBrainz community-popularity
rankings. It does not host audio, download music, or grant playback rights.

## Prerequisites

- PostgreSQL with `tool/catalog_ingestion/schema.sql` applied.
- A completed MusicBrainz core snapshot before metadata search is useful.
- ListenBrainz aggregate imports and refreshed ranking views before popularity
  results are non-empty.
- A database role with SELECT-only permissions on the API's required objects.
- HTTPS ingress and network-level rate limiting in front of the container.

No cloud provider or paid plan is selected by this repository. Review costs
and have the account owner/guardian approve paid infrastructure before
provisioning it.

## Build and run locally

Run from the repository root:

```sh
docker build -f deploy/catalog-api.Dockerfile -t aurel-catalog-api .
docker run --rm -p 8080:8080 --env AUREL_CATALOG_DATABASE_URL aurel-catalog-api
```

The environment variable must already be injected by a local secret manager.
Never put credentials in the Docker image, source files, command history, or
GitHub. Verify `GET /healthz` before connecting the mobile app.

## Production gates

1. Deploy only behind HTTPS; the API has no audio endpoints.
2. Apply network-level rate limits and redact query text in access logs.
3. Restrict PostgreSQL ingress to API/importer hosts.
4. Keep API read-only credentials separate from importer credentials.
5. Configure backups, restore tests, monitoring, connection limits and
   snapshot-import capacity before loading large dumps.
6. Set Flutter's `AUREL_CATALOG_API_BASE_URL` to the HTTPS URL at build time.
7. Do not advertise a catalogue count until import counters are verified.

## Endpoints

- `GET /healthz` — database connectivity.
- `GET /v1/catalog/search?q=...` — cursor-paginated recording metadata.
- `GET /v1/catalog/popular?window=all_time|30d|90d` — ListenBrainz public
  community popularity, not worldwide streaming counts.
- `GET /v1/catalog/progress` — imported index and rights counters.

Metadata responses never prove that a recording is playable. AUREL must
resolve an exact recording match against an approved provider when Play is
pressed.

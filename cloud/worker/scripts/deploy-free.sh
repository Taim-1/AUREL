#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
DB_NAME="${AUREL_D1_DATABASE_NAME:-aurel-catalog-free}"
DB_ID="${AUREL_D1_DATABASE_ID:-}"
BASE_URL="${AUREL_WORKER_BASE_URL:-}"

if [[ ! "$DB_NAME" =~ ^[A-Za-z0-9_-]{1,63}$ ]]; then
  echo "AUREL_D1_DATABASE_NAME must contain 1-63 letters, digits, underscores or hyphens." >&2
  exit 2
fi

if [[ -z "$DB_ID" ]]; then
  cat >&2 <<'EOF'
Missing AUREL_D1_DATABASE_ID.
Create a D1 database on the Cloudflare Free plan, then pass its database ID.
No API token or account password is required by this script.
EOF
  exit 2
fi

if [[ ! "$DB_ID" =~ ^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$ ]]; then
  echo "AUREL_D1_DATABASE_ID must be a UUID returned by Cloudflare." >&2
  exit 2
fi

if [[ -n "$BASE_URL" && ! "$BASE_URL" =~ ^https://[^/]+/?$ ]]; then
  echo "AUREL_WORKER_BASE_URL must be an HTTPS origin without a path." >&2
  exit 2
fi

command -v npx >/dev/null 2>&1 || {
  echo "Node.js and npm/npx are required." >&2
  exit 2
}

if [[ -n "$BASE_URL" ]]; then
  command -v curl >/dev/null 2>&1 || {
    echo "curl is required for post-deployment smoke checks." >&2
    exit 2
  }
fi

WORKER_DIR="$(cd -- "$SCRIPT_DIR/.." && pwd)"
cd "$WORKER_DIR"
TMP_CONFIG="$(mktemp "$WORKER_DIR/.wrangler.deploy.XXXXXX.toml")"
cleanup() {
  rm -f "$TMP_CONFIG"
}
trap cleanup EXIT

cp wrangler.toml "$TMP_CONFIG"
cat >> "$TMP_CONFIG" <<EOF

[[d1_databases]]
binding = "CATALOG_DB"
database_name = "$DB_NAME"
database_id = "$DB_ID"
EOF

echo "Checking Cloudflare authentication..."
npx --yes wrangler@latest whoami >/dev/null

echo "Applying the AUREL bounded CC0 metadata schema to D1..."
npx --yes wrangler@latest --config "$TMP_CONFIG" d1 execute "$DB_NAME" \
  --remote --file migrations/0001_catalog.sql

echo "Deploying AUREL Edge on the currently authenticated Cloudflare account..."
npx --yes wrangler@latest --config "$TMP_CONFIG" deploy

if [[ -n "$BASE_URL" ]]; then
  BASE_URL="${BASE_URL%/}"
  echo "Running HTTPS smoke checks..."
  curl --fail --silent --show-error "$BASE_URL/healthz" >/dev/null
  curl --fail --silent --show-error "$BASE_URL/v1/manifest" >/dev/null
  curl --fail --silent --show-error "$BASE_URL/v1/catalog/stats" >/dev/null
  curl --fail --silent --show-error \
    "$BASE_URL/v1/catalog/search?q=lana&limit=5" >/dev/null
  echo "AUREL Edge deployment and D1 smoke checks passed."
else
  cat <<'EOF'
Deployment command completed. Run these checks with your workers.dev URL:
  curl "https://<worker>.<account>.workers.dev/healthz"
  curl "https://<worker>.<account>.workers.dev/v1/catalog/stats"
  curl "https://<worker>.<account>.workers.dev/v1/catalog/search?q=lana"
EOF
fi

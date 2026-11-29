# AUREL Edge Worker deployment

This Worker is a stateless, read-only edge service. It exposes a health endpoint and a cacheable product/provider policy manifest. It does not store user data, catalogue records, credentials or audio.

## Free-only deployment boundary

- Use the Cloudflare Workers Free plan only.
- Do not add a paid plan, paid add-ons, R2 buckets, D1 databases or paid fallback.
- Do not attach a payment method or enable automatic billing.
- The Worker contains no secrets and requires no environment variables.
- If the free Workers quota is exhausted, the quota response is accepted; AUREL must not move traffic to a paid host automatically.
- This Worker is not a database and does not make the 100-million-record target true. It explicitly returns verified_global_unique_recordings as null while no complete audited index is deployed.

## Local verification

Requires Node.js 22 or later:

    cd cloud/worker
    npm test

No package install is needed for the tests; Node's built-in test runner is used.

## Deploy

1. Create or use a Cloudflare account and verify that the account can deploy a Worker on the Free plan.
2. Install Node.js 22 or later.
3. Authenticate Wrangler:

       npx --yes wrangler@latest login

4. From this directory, deploy the Worker:

       npx --yes wrangler@latest deploy

5. Keep the workers.dev endpoint enabled. The configuration intentionally defines no custom domain or paid add-on.
6. Verify:

       curl https://aurel-edge.<your-account-subdomain>.workers.dev/healthz
       curl https://aurel-edge.<your-account-subdomain>.workers.dev/v1/manifest

Do not paste Cloudflare API tokens into chat or repository files. Wrangler's interactive login stores authentication locally; never commit its local configuration or credentials.

## API

### GET /healthz

Returns a minimal service status. The response is no-store.

### GET /v1/manifest

Returns the public AUREL product policy, provider roles, deployment constraints and catalogue count status. The response has an ETag and may be cached briefly.

verified_global_unique_recordings is deliberately null until a complete, reproducible index is deployed. target_unique_recordings is a goal, not a measured count.

### HEAD and OPTIONS

Supported for health/manifest discovery and browser preflight. All POST/PUT/PATCH/DELETE methods are rejected.

Unknown routes return 404. This Worker does not implement catalogue search, audio proxying, token exchange or database writes. Search and audio continue to use provider adapters directly, subject to each provider's current terms and per-recording playback rights.

## Architecture and limits

- Stateless Worker: no KV, D1, R2, queue, durable object or database binding.
- No user sessions, account records, device identifiers or personal data.
- No audio proxy, signed URL forwarding, DRM handling or external provider token storage.
- CORS is open only because both endpoints are public and contain no private information.
- Security headers reject content embedding and disable referrer sharing.
- The Worker is a small control-plane endpoint, not the music data plane.

The current Cloudflare Free quotas are finite and can change. Review Cloudflare's official limits before deployment:

- https://developers.cloudflare.com/workers/platform/limits/
- https://developers.cloudflare.com/workers/platform/pricing/

## Deployment status

The Worker source and Node tests are committed to GitHub and tested in CI. The Worker is not deployed until the account owner deploys it from a Free-plan Cloudflare account. No credentials are required from the user in chat.

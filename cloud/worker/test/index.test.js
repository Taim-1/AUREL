import test from "node:test";
import assert from "node:assert/strict";

import worker, { MANIFEST } from "../src/index.js";

const origin = "https://aurel-edge.example.workers.dev";

function request(path, init = {}) {
  return new Request(new URL(path, origin), init);
}

test("health endpoint returns a minimal non-sensitive status", async () => {
  const response = await worker.fetch(request("/healthz"));

  assert.equal(response.status, 200);
  assert.equal(response.headers.get("cache-control"), "no-store");
  assert.equal(response.headers.get("x-content-type-options"), "nosniff");

  const body = await response.json();
  assert.deepEqual(body, {
    status: "ok",
    service: "aurel-edge",
    release: "v1",
  });
});

test("manifest clearly separates the 100-million target from verified count", async () => {
  const response = await worker.fetch(request("/v1/manifest"));

  assert.equal(response.status, 200);
  assert.equal(response.headers.get("etag"), 'W/"aurel-edge-manifest-v1"');
  assert.match(response.headers.get("cache-control"), /s-maxage=300/);

  const body = await response.json();
  assert.equal(body.catalogue.target_unique_recordings, 100_000_000);
  assert.equal(body.catalogue.verified_global_unique_recordings, null);
  assert.equal(body.catalogue.verified_global_count_available, false);
  assert.equal(body.catalogue.current_index_status, "not_deployed");
});

test("manifest never advertises audio hosting or paid fallback", async () => {
  const response = await worker.fetch(request("/v1/manifest"));
  const body = await response.json();

  assert.equal(body.service.stores_user_data, false);
  assert.equal(body.service.proxies_audio, false);
  assert.equal(body.product_policy.permanent_offline_audio, false);
  assert.equal(body.product_policy.automatic_paid_fallback, false);
  assert.equal(body.cloud.billing_policy, "zero_billing_only");
  assert.equal(body.cloud.firebase_cloud_functions, false);
});

test("manifest provider roles distinguish metadata from playable sources", () => {
  const providers = new Map(
    MANIFEST.providers.map((provider) => [provider.id, provider]),
  );

  assert.equal(providers.get("musicbrainz").playback, "not_provided");
  assert.equal(providers.get("listenbrainz").playback, "not_provided");
  assert.equal(providers.get("spotify").status, "disabled_in_zero_billing_baseline");
  assert.equal(providers.get("apple_music").status, "disabled_in_zero_billing_baseline");
});

test("manifest supports conditional requests", async () => {
  const response = await worker.fetch(request("/v1/manifest", {
    headers: { "if-none-match": 'W/"aurel-edge-manifest-v1"' },
  }));

  assert.equal(response.status, 304);
  assert.equal(await response.text(), "");
});

test("manifest HEAD response has no body", async () => {
  const response = await worker.fetch(request("/v1/manifest", {
    method: "HEAD",
  }));

  assert.equal(response.status, 200);
  assert.equal(await response.text(), "");
});

test("CORS preflight is handled without accessing user data", async () => {
  const response = await worker.fetch(request("/v1/manifest", {
    method: "OPTIONS",
    headers: { origin: "https://example.com" },
  }));

  assert.equal(response.status, 204);
  assert.equal(response.headers.get("access-control-allow-origin"), "*");
  assert.match(response.headers.get("access-control-allow-methods"), /GET/);
});

test("unsupported methods are rejected", async () => {
  const response = await worker.fetch(request("/v1/manifest", {
    method: "POST",
    body: "{}",
  }));

  assert.equal(response.status, 405);
  assert.equal(response.headers.get("allow"), "GET, HEAD, OPTIONS");
});

test("unknown routes do not invent catalogue results", async () => {
  const response = await worker.fetch(request("/v1/catalog/search?q=lana"));

  assert.equal(response.status, 404);
  const body = await response.json();
  assert.equal(body.error.code, "not_found");
});

test("no route exposes token, secret or audio proxy endpoints", async () => {
  for (const path of [
    "/v1/token",
    "/v1/audio",
    "/v1/catalog/import",
    "/admin",
  ]) {
    const response = await worker.fetch(request(path));
    assert.equal(response.status, 404, path);
  }
});

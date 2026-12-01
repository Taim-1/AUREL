import test from "node:test";
import assert from "node:assert/strict";

import worker, { MANIFEST } from "../src/index.js";

const origin = "https://aurel-edge.example.workers.dev";
const MBID_A = "12345678-1234-4234-8234-123456789abc";
const MBID_B = "22345678-1234-4234-8234-123456789abc";
const MBID_C = "32345678-1234-4234-8234-123456789abc";

function request(path, init = {}) {
  return new Request(new URL(path, origin), init);
}

function fakeDatabase({ searchPages = [], popularPages = [], statsPages = [] } = {}) {
  const calls = [];
  return {
    calls,
    prepare(sql) {
      return {
        bindings: [],
        bind(...values) { this.bindings = values; return this; },
        async all() {
          calls.push({ sql, bindings: this.bindings });
          const pages = sql.includes("AS indexed_musicbrainz_recordings")
            ? statsPages
            : sql.includes("recording_fts MATCH") ? searchPages : popularPages;
          return { results: pages.shift() ?? [] };
        },
      };
    },
  };
}

function row(mbid, title, titleKey = title.toLowerCase()) {
  return {
    mbid, title, title_key: titleKey,
    artist_credit: "AUREL Test Artist",
    length_ms: 180000,
    isrcs_json: JSON.stringify(["USABC2600001", "invalid-isrc"]),
    first_release_date: "2020-01-01",
  };
}

function popularRow(mbid, title, count) {
  return { ...row(mbid, title), popularity_listen_count: count, source_variant_count: 2 };
}

test("health and manifest expose only non-sensitive status", async () => {
  const health = await worker.fetch(request("/healthz"));
  assert.equal(health.status, 200);
  assert.equal((await health.json()).release, "v3");

  const response = await worker.fetch(request("/v1/manifest"));
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("etag"), 'W/"aurel-edge-manifest-v3"');
  const body = await response.json();
  assert.equal(body.catalogue.target_unique_recordings, 100000000);
  assert.equal(body.catalogue.verified_global_unique_recordings, null);
  assert.equal(body.catalogue.current_index_status, "not_deployed");
  assert.equal(body.catalogue.d1_index_scope, "bounded_cc0_metadata_subset_only");
  assert.equal(body.cloud.d1_binding_optional, true);
  assert.equal(body.product_policy.download_first, true);
  assert.equal(body.product_policy.streaming_only, false);
  assert.equal(body.product_policy.user_selected_offline_downloads, true);
  assert.equal(body.product_policy.private_device_storage_only, true);
  assert.equal(body.product_policy.cloud_audio_storage, false);
  assert.equal(body.product_policy.full_catalogue_bulk_download, false);
  assert.equal(body.product_policy.automatic_paid_fallback, false);
  assert.equal(body.service.proxies_audio, false);

  const providers = Object.fromEntries(body.providers.map((provider) => [provider.id, provider]));
  assert.equal(providers.internet_archive.status, "conditionally_enabled_for_rights_verified_items");
  assert.equal(providers.wikimedia_commons.status, "conditionally_enabled_for_rights_verified_items");
  assert.equal(providers.openverse.status, "metadata_only");
  assert.equal(providers.audius.status, "removed_from_active_app");
  assert.equal(providers.jamendo.status, "removed_from_active_app");
  assert.equal(providers.soundcloud.status, "disabled_for_audio");
  assert.equal(providers.spotify.status, "removed_from_active_app");
  assert.equal(providers.apple_music.status, "removed_from_active_app");
  assert.deepEqual(providers.audius.role, []);
  assert.deepEqual(providers.jamendo.role, []);
  assert.equal(MANIFEST.schema_version, 3);
});

test("manifest supports ETag and HEAD requests", async () => {
  const cached = await worker.fetch(request("/v1/manifest", {
    headers: { "if-none-match": 'W/"aurel-edge-manifest-v3"' },
  }));
  assert.equal(cached.status, 304);
  const head = await worker.fetch(request("/v1/manifest", { method: "HEAD" }));
  assert.equal(head.status, 200);
  assert.equal(await head.text(), "");
});

test("manifest distinguishes a configured D1 binding without claiming an imported index", async () => {
  const db = fakeDatabase();
  const response = await worker.fetch(request("/v1/manifest"), { CATALOG_DB: db });
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("etag"), 'W/"aurel-edge-manifest-v3-d1-configured"');
  const body = await response.json();
  assert.equal(body.catalogue.current_index_status, "configured_unverified");
  assert.equal(body.catalogue.verified_global_unique_recordings, null);
  assert.equal(body.catalogue.verified_global_count_available, false);

  const cached = await worker.fetch(request("/v1/manifest", {
    headers: { "if-none-match": 'W/"aurel-edge-manifest-v3-d1-configured"' },
  }), { CATALOG_DB: db });
  assert.equal(cached.status, 304);
});

test("CORS preflight is handled without touching D1", async () => {
  const response = await worker.fetch(request("/v1/catalog/search?q=lana", {
    method: "OPTIONS",
  }));
  assert.equal(response.status, 204);
  assert.equal(response.headers.get("access-control-allow-origin"), "*");
});

test("unsupported methods are rejected", async () => {
  const response = await worker.fetch(request("/v1/catalog/search?q=lana", {
    method: "POST", body: "{}",
  }));
  assert.equal(response.status, 405);
  assert.equal(response.headers.get("allow"), "GET, HEAD, OPTIONS");
  assert.equal((await response.json()).error.code, "method_not_allowed");
});

test("catalogue endpoints fail closed when no D1 database is bound", async () => {
  const search = await worker.fetch(request("/v1/catalog/search?q=lana"));
  const popular = await worker.fetch(request("/v1/catalog/popular"));
  const stats = await worker.fetch(request("/v1/catalog/stats"));
  assert.equal(search.status, 503);
  assert.equal((await search.json()).error.code, "catalogue_unavailable");
  assert.equal(popular.status, 503);
  assert.equal(stats.status, 503);
  assert.equal((await stats.json()).error.code, "catalogue_unavailable");
});

test("stats reports actual bounded-index counts without claiming a global count", async () => {
  const db = fakeDatabase({
    statsPages: [[{
      indexed_musicbrainz_recordings: 1250,
      popularity_backed_recordings: 640,
      source_snapshot_count: 2,
      latest_source_snapshot: "mbdump-2026-11-29",
    }]],
  });
  const response = await worker.fetch(request("/v1/catalog/stats"), { CATALOG_DB: db });
  assert.equal(response.status, 200);
  const body = await response.json();
  assert.equal(body.index_scope, "bounded_musicbrainz_cc0_metadata_subset");
  assert.equal(body.indexed_musicbrainz_recordings, 1250);
  assert.equal(body.popularity_backed_recordings, 640);
  assert.equal(body.source_snapshot_count, 2);
  assert.equal(body.latest_source_snapshot, "mbdump-2026-11-29");
  assert.equal(body.target_unique_recordings, 100000000);
  assert.equal(body.verified_global_unique_recordings, null);
  assert.equal(body.global_count_verified, false);
  assert.equal(body.current_index_status, "partial_bounded_index");
});

test("stats sanitizes negative and malformed D1 counters", async () => {
  const db = fakeDatabase({
    statsPages: [[{
      indexed_musicbrainz_recordings: -5,
      popularity_backed_recordings: -1,
      source_snapshot_count: -2,
      latest_source_snapshot: 20261129,
    }]],
  });
  const response = await worker.fetch(request("/v1/catalog/stats"), { CATALOG_DB: db });
  assert.equal(response.status, 200);
  assert.equal(response.headers.get("cache-control"),
    "public, max-age=30, s-maxage=60, stale-while-revalidate=30");
  const body = await response.json();
  assert.equal(body.indexed_musicbrainz_recordings, 0);
  assert.equal(body.popularity_backed_recordings, 0);
  assert.equal(body.source_snapshot_count, 0);
  assert.equal(body.latest_source_snapshot, null);
  assert.equal(body.current_index_status, "empty");
  assert.equal(body.global_count_verified, false);
  assert.equal(db.calls.length, 1);
});

test("stats rejects an empty D1 response without inventing counts", async () => {
  const db = fakeDatabase({ statsPages: [[]] });
  const response = await worker.fetch(request("/v1/catalog/stats"), { CATALOG_DB: db });
  assert.equal(response.status, 503);
  assert.equal((await response.json()).error.code, "catalogue_stats_unavailable");
  assert.equal(db.calls.length, 1);
});

test("stats database failures are generic and do not leak internals", async () => {
  const db = {
    prepare() {
      return {
        async all() {
          throw new Error("private D1 connection detail");
        },
      };
    },
  };
  const response = await worker.fetch(request("/v1/catalog/stats"), { CATALOG_DB: db });
  assert.equal(response.status, 503);
  const body = await response.json();
  assert.equal(body.error.code, "catalogue_stats_failed");
  assert.equal(JSON.stringify(body).includes("private D1"), false);
});

test("search validates query and page size before touching D1", async () => {
  const db = fakeDatabase();
  const invalidQuery = await worker.fetch(
    request("/v1/catalog/search?q=" + "x".repeat(121)), { CATALOG_DB: db },
  );
  const invalidLimit = await worker.fetch(
    request("/v1/catalog/search?q=lana&limit=51"), { CATALOG_DB: db },
  );
  assert.equal(invalidQuery.status, 400);
  assert.equal(invalidLimit.status, 400);
  assert.equal(db.calls.length, 0);
});

test("search returns metadata-only rows with a query-bound keyset cursor", async () => {
  const db = fakeDatabase({
    searchPages: [
      [row(MBID_A, "Blue Hour", "blue hour"), row(MBID_B, "Blue Skies", "blue skies"), row(MBID_C, "Blue World", "blue world")],
      [row(MBID_C, "Blue World", "blue world")],
    ],
  });
  const first = await worker.fetch(
    request("/v1/catalog/search?q=Blue%20Hour&limit=2"), { CATALOG_DB: db },
  );
  assert.equal(first.status, 200);
  const body = await first.json();
  assert.equal(body.items.length, 2);
  assert.equal(body.items[0].mbid, MBID_A);
  assert.deepEqual(body.items[0].isrcs, ["USABC2600001"]);
  assert.equal(body.result_type, "metadata_only");
  assert.equal(body.count_unit, "distinct_sound_recording");
  assert.equal("stream_url" in body.items[0], false);
  assert.equal(typeof body.next_cursor, "string");

  const second = await worker.fetch(
    request("/v1/catalog/search?q=blue%20hour&limit=2&cursor=" + encodeURIComponent(body.next_cursor)),
    { CATALOG_DB: db },
  );
  assert.equal(second.status, 200);
  assert.equal((await second.json()).items.length, 1);
  assert.equal(db.calls.length, 2);
  assert.equal(db.calls[0].bindings[0], '"blue" "hour"');
  assert.equal(db.calls[0].bindings[5], 3);
  assert.equal(db.calls[1].bindings[4], MBID_B);
});

test("search cursor cannot be reused for a different query", async () => {
  const db = fakeDatabase({
    searchPages: [[row(MBID_A, "Blue Hour"), row(MBID_B, "Blue Skies")]],
  });
  const first = await worker.fetch(
    request("/v1/catalog/search?q=blue&limit=1"), { CATALOG_DB: db },
  );
  const body = await first.json();
  const replay = await worker.fetch(
    request("/v1/catalog/search?q=other&cursor=" + encodeURIComponent(body.next_cursor)),
    { CATALOG_DB: db },
  );
  assert.equal(replay.status, 400);
  assert.equal((await replay.json()).error.code, "invalid_cursor");
  assert.equal(db.calls.length, 1);
});

test("popular endpoint supports ListenBrainz windows and cursor pagination", async () => {
  const db = fakeDatabase({
    popularPages: [
      [popularRow(MBID_A, "Popular A", 1000), popularRow(MBID_B, "Popular B", 900)],
      [popularRow(MBID_C, "Popular C", 800)],
    ],
  });
  const first = await worker.fetch(
    request("/v1/catalog/popular?window=30d&limit=1"), { CATALOG_DB: db },
  );
  assert.equal(first.status, 200);
  const body = await first.json();
  assert.equal(body.items.length, 1);
  assert.equal(body.items[0].popularity_listen_count, 1000);
  assert.equal(body.items[0].popularity_window, "30d");
  assert.equal(body.items[0].popularity_source, "listenbrainz");
  assert.equal(body.items[0].popularity_scope, "ListenBrainz public community");
  assert.equal(body.items[0].source_variant_count, 2);
  assert.equal("stream_url" in body.items[0], false);
  assert.equal(typeof body.next_cursor, "string");

  const second = await worker.fetch(
    request("/v1/catalog/popular?window=30d&limit=1&cursor=" + encodeURIComponent(body.next_cursor)),
    { CATALOG_DB: db },
  );
  assert.equal(second.status, 200);
  assert.equal((await second.json()).items[0].mbid, MBID_C);
  assert.match(db.calls[0].sql, /p\.days_30_count/);
  assert.equal(db.calls[0].bindings[0], null);
  assert.equal(db.calls[1].bindings[0], 1000);
  assert.equal(db.calls[1].bindings[3], MBID_A);
});

test("popular endpoint rejects unsupported windows", async () => {
  const db = fakeDatabase();
  const response = await worker.fetch(
    request("/v1/catalog/popular?window=forever"), { CATALOG_DB: db },
  );
  assert.equal(response.status, 400);
  assert.equal(db.calls.length, 0);
});

test("database failures return a generic error without leaking internals", async () => {
  const db = {
    prepare() {
      return { bind() { return this; }, async all() {
        throw new Error("private database connection detail");
      } };
    },
  };
  const response = await worker.fetch(
    request("/v1/catalog/search?q=lana"), { CATALOG_DB: db },
  );
  assert.equal(response.status, 503);
  const body = await response.json();
  assert.equal(body.error.code, "catalogue_query_failed");
  assert.equal(JSON.stringify(body).includes("private database"), false);
});

test("unknown routes and private operations stay unavailable", async () => {
  for (const path of ["/v1/catalog/unknown", "/v1/token", "/v1/audio", "/admin"]) {
    const response = await worker.fetch(request(path));
    assert.equal(response.status, 404, path);
  }
});

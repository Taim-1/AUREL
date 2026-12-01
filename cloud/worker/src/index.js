const MANIFEST_ETAG = 'W/"aurel-edge-manifest-v2"';

const SECURITY_HEADERS = {
  "x-content-type-options": "nosniff",
  "referrer-policy": "no-referrer",
  "x-frame-options": "DENY",
  "content-security-policy": "default-src 'none'; frame-ancestors 'none'",
  "cross-origin-resource-policy": "cross-origin",
};

const CORS_HEADERS = {
  "access-control-allow-origin": "*",
  "access-control-allow-methods": "GET, HEAD, OPTIONS",
  "access-control-allow-headers": "Accept, If-None-Match",
  "access-control-max-age": "86400",
};

const MBID_PATTERN = /^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$/i;
const ISRC_PATTERN = /^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$/;
const POPULARITY_WINDOWS = Object.freeze({
  all_time: "all_time_count",
  "30d": "days_30_count",
  "90d": "days_90_count",
});

const MANIFEST = {
  schema_version: 2,
  service: {
    name: "AUREL Edge",
    product: "AUREL",
    release: "v2",
    mode: "stateless_edge_with_optional_d1_index",
    stores_user_data: false,
    proxies_audio: false,
  },
  product_policy: {
    streaming_only: true,
    permanent_offline_audio: false,
    provider_authorization_required_per_recording: true,
    provider_attribution_required_when_terms_require: true,
    automatic_paid_fallback: false,
  },
  catalogue: {
    mode: "federated_provider_catalogue_with_optional_d1_metadata_index",
    count_unit: "distinct_sound_recording",
    target_unique_recordings: 100000000,
    verified_global_unique_recordings: null,
    verified_global_count_available: false,
    current_index_status: "not_deployed",
    d1_index_scope: "bounded_cc0_metadata_subset_only",
  },
  cloud: {
    billing_policy: "zero_billing_only",
    firebase_plan: "spark",
    firebase_cloud_functions: false,
    global_audio_storage: false,
    full_catalogue_storage: false,
    d1_binding_optional: true,
  },
  providers: [
    { id: "audius", status: "available_when_api_reachable", role: ["catalogue", "popularity"], playback: "per_recording_api_capability_and_terms_check" },
    { id: "jamendo", status: "requires_application_client_id", role: ["catalogue", "popularity"], playback: "per_recording_rights_and_application_terms_check" },
    { id: "internet_archive", status: "available_for_reviewed_items", role: ["open_audio_discovery"], playback: "explicit_item_level_rights_check" },
    { id: "openverse", status: "available_for_reviewed_items", role: ["open_audio_discovery"], playback: "verify_underlying_source_and_item_level_license" },
    { id: "wikimedia_commons", status: "available_for_reviewed_items", role: ["open_audio_discovery"], playback: "explicit_item_level_license_and_attribution_check" },
    { id: "musicbrainz", status: "metadata_only", role: ["recording_identity", "artist_release_metadata", "isrc"], playback: "not_provided" },
    { id: "listenbrainz", status: "metadata_only", role: ["community_popularity"], playback: "not_provided" },
    { id: "lastfm", status: "disabled_pending_approval", role: ["metadata_only"], playback: "not_provided" },
    { id: "soundcloud", status: "disabled_pending_approved_access", role: ["optional_catalogue"], playback: "not_enabled" },
    { id: "spotify", status: "disabled_in_zero_billing_baseline", role: ["optional_metadata"], playback: "not_provided" },
    { id: "apple_music", status: "disabled_in_zero_billing_baseline", role: ["optional_metadata"], playback: "not_provided" },
  ],
};

function responseHeaders(extra = {}) {
  return new Headers({ ...SECURITY_HEADERS, ...CORS_HEADERS, ...extra });
}

function jsonResponse(request, payload, status = 200, extraHeaders = {}) {
  const headers = responseHeaders({
    "content-type": "application/json; charset=utf-8",
    "cache-control": "no-store",
    ...extraHeaders,
  });
  return request.method === "HEAD"
    ? new Response(null, { status, headers })
    : new Response(JSON.stringify(payload), { status, headers });
}

function errorResponse(request, code, message, status) {
  return jsonResponse(request, { error: { code, message } }, status);
}

function normalizeQuery(value) {
  return value.normalize("NFKC").toLowerCase()
    .replace(/[\u0300-\u036f]/g, "")
    .replace(/[^\p{L}\p{N}]+/gu, " ")
    .replace(/\s+/g, " ").trim();
}

function toFtsExpression(normalizedQuery) {
  return normalizedQuery.split(" ").filter(Boolean)
    .map((token) => '"' + token + '"').join(" ");
}

function encodeCursor(value) {
  const bytes = new TextEncoder().encode(JSON.stringify(value));
  let binary = "";
  for (const byte of bytes) binary += String.fromCharCode(byte);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/g, "");
}

function decodeCursor(value) {
  if (
    typeof value !== "string" || value.length === 0 || value.length > 1024 ||
    !/^[A-Za-z0-9_-]+$/.test(value)
  ) throw new TypeError("Invalid catalogue cursor.");

  const base64 = value.replace(/-/g, "+").replace(/_/g, "/");
  const padded = base64 + "=".repeat((4 - base64.length % 4) % 4);
  const bytes = Uint8Array.from(atob(padded), (character) => character.charCodeAt(0));
  const parsed = JSON.parse(new TextDecoder().decode(bytes));
  if (!parsed || typeof parsed !== "object" || Array.isArray(parsed)) {
    throw new TypeError("Invalid catalogue cursor.");
  }
  return parsed;
}

function parseLimit(url) {
  const raw = url.searchParams.get("limit");
  if (raw === null) return 25;
  if (!/^\d+$/.test(raw)) return null;
  const value = Number(raw);
  return Number.isSafeInteger(value) && value >= 1 && value <= 50 ? value : null;
}

function isValidMbid(value) {
  return typeof value === "string" && MBID_PATTERN.test(value);
}

function safeIsrcs(value) {
  let parsed = value;
  if (typeof value === "string") {
    try { parsed = JSON.parse(value); } catch { return []; }
  }
  if (!Array.isArray(parsed)) return [];
  return [...new Set(parsed
    .map((item) => String(item).trim().toUpperCase().replace(/[^A-Z0-9]/g, ""))
    .filter((item) => ISRC_PATTERN.test(item)))];
}

function mapRecording(row) {
  if (!isValidMbid(row?.mbid) || typeof row.title !== "string" || !row.title.trim()) {
    return null;
  }
  return {
    mbid: row.mbid.toLowerCase(),
    title: row.title,
    artist_credit: typeof row.artist_credit === "string" ? row.artist_credit : "",
    length_ms: Number.isSafeInteger(row.length_ms) && row.length_ms > 0 ? row.length_ms : null,
    isrcs: safeIsrcs(row.isrcs_json ?? row.isrcs),
    first_release_date: typeof row.first_release_date === "string" ? row.first_release_date : "",
  };
}

function manifestResponse(request, env) {
  const manifestEtag = env.CATALOG_DB
    ? 'W/"aurel-edge-manifest-v2-d1-configured"'
    : MANIFEST_ETAG;
  const payload = {
    ...MANIFEST,
    catalogue: {
      ...MANIFEST.catalogue,
      current_index_status: env.CATALOG_DB
        ? "configured_unverified"
        : "not_deployed",
    },
  };
  const headers = responseHeaders({
    "content-type": "application/json; charset=utf-8",
    "cache-control": "public, max-age=60, s-maxage=300, stale-while-revalidate=60",
    etag: manifestEtag,
  });
  const supplied = request.headers.get("if-none-match") ?? "";
  if (supplied.split(",").map((tag) => tag.trim()).includes(manifestEtag)) {
    return new Response(null, { status: 304, headers });
  }
  return request.method === "HEAD"
    ? new Response(null, { status: 200, headers })
    : new Response(JSON.stringify(payload), { status: 200, headers });
}


async function catalogueStats(request, env) {
  if (!env.CATALOG_DB) {
    return errorResponse(request, "catalogue_unavailable",
      "The optional AUREL metadata index is not configured.", 503);
  }

  const sql = [
    "SELECT",
    "(SELECT COUNT(*) FROM recordings) AS indexed_musicbrainz_recordings,",
    "(SELECT COUNT(*) FROM recording_popularity) AS popularity_backed_recordings,",
    "(SELECT COUNT(DISTINCT source_snapshot) FROM recordings) AS source_snapshot_count,",
    "(SELECT MAX(source_snapshot) FROM recordings) AS latest_source_snapshot",
  ].join(" ");

  try {
    const result = await env.CATALOG_DB.prepare(sql).all();
    const row = Array.isArray(result?.results) ? result.results[0] : null;
    if (!row) {
      return errorResponse(request, "catalogue_stats_unavailable",
        "The AUREL metadata index has not returned its statistics.", 503);
    }

    const indexedCount = Number.isSafeInteger(row.indexed_musicbrainz_recordings)
      ? row.indexed_musicbrainz_recordings : 0;
    const popularityCount = Number.isSafeInteger(row.popularity_backed_recordings)
      ? row.popularity_backed_recordings : 0;
    const snapshotCount = Number.isSafeInteger(row.source_snapshot_count)
      ? row.source_snapshot_count : 0;

    return jsonResponse(request, {
      index_scope: "bounded_musicbrainz_cc0_metadata_subset",
      indexed_musicbrainz_recordings: indexedCount,
      popularity_backed_recordings: popularityCount,
      source_snapshot_count: snapshotCount,
      latest_source_snapshot: typeof row.latest_source_snapshot === "string"
        ? row.latest_source_snapshot : null,
      target_unique_recordings: 100000000,
      verified_global_unique_recordings: null,
      global_count_verified: false,
      current_index_status: indexedCount > 0 ? "partial_bounded_index" : "empty",
    }, 200, {
      "cache-control": "public, max-age=30, s-maxage=60, stale-while-revalidate=30",
    });
  } catch {
    return errorResponse(request, "catalogue_stats_failed",
      "The AUREL metadata index could not read its statistics.", 503);
  }
}

async function searchCatalogue(request, url, env) {
  if (!env.CATALOG_DB) {
    return errorResponse(request, "catalogue_unavailable",
      "The optional AUREL metadata index is not configured.", 503);
  }

  const rawQuery = url.searchParams.get("q") ?? "";
  const normalizedQuery = normalizeQuery(rawQuery);
  const tokens = normalizedQuery.split(" ").filter(Boolean);
  if (rawQuery.length > 120 || tokens.length === 0 || tokens.length > 8) {
    return errorResponse(request, "invalid_query",
      "Provide a search query containing between 1 and 8 words.", 400);
  }

  const limit = parseLimit(url);
  if (limit === null) {
    return errorResponse(request, "invalid_limit",
      "The page limit must be an integer between 1 and 50.", 400);
  }

  let cursor = null;
  const rawCursor = url.searchParams.get("cursor");
  if (rawCursor !== null) {
    try { cursor = decodeCursor(rawCursor); } catch {
      return errorResponse(request, "invalid_cursor", "The page cursor is invalid.", 400);
    }
    if (
      cursor.v !== 1 || cursor.q !== normalizedQuery ||
      typeof cursor.last_title_key !== "string" ||
      cursor.last_title_key.length > 512 || !isValidMbid(cursor.last_mbid)
    ) {
      return errorResponse(request, "invalid_cursor",
        "The page cursor does not belong to this search.", 400);
    }
  }

  const lastTitleKey = cursor?.last_title_key ?? "";
  const lastMbid = cursor?.last_mbid ?? "";
  const sql = [
    "SELECT r.mbid, r.title, r.artist_credit, r.length_ms, r.isrcs_json,",
    "r.first_release_date, r.title_key FROM recording_fts",
    "INNER JOIN recordings AS r ON r.mbid = recording_fts.mbid",
    "WHERE recording_fts MATCH ? AND (? = '' OR r.title_key > ?",
    "OR (r.title_key = ? AND r.mbid > ?))",
    "ORDER BY r.title_key COLLATE NOCASE ASC, r.mbid ASC LIMIT ?",
  ].join(" ");
  try {
    const result = await env.CATALOG_DB.prepare(sql).bind(
      toFtsExpression(normalizedQuery),
      lastTitleKey, lastTitleKey, lastTitleKey, lastMbid, limit + 1,
    ).all();
    const rows = Array.isArray(result?.results) ? result.results : [];
    const hasMore = rows.length > limit;
    const pageRows = rows.slice(0, limit);
    const items = pageRows.map(mapRecording).filter(Boolean);
    const lastRow = pageRows.at(-1);
    const nextCursor = hasMore && lastRow && isValidMbid(lastRow.mbid)
      ? encodeCursor({
          v: 1, q: normalizedQuery,
          last_title_key: String(lastRow.title_key ?? ""),
          last_mbid: lastRow.mbid.toLowerCase(),
        })
      : null;

    return jsonResponse(request, {
      items, next_cursor: nextCursor,
      result_type: "metadata_only",
      count_unit: "distinct_sound_recording",
    }, 200, {
      "cache-control": "public, max-age=30, s-maxage=60, stale-while-revalidate=30",
    });
  } catch {
    return errorResponse(request, "catalogue_query_failed",
      "The AUREL metadata index could not complete this search.", 503);
  }
}

async function popularCatalogue(request, url, env) {
  if (!env.CATALOG_DB) {
    return errorResponse(request, "catalogue_unavailable",
      "The optional AUREL metadata index is not configured.", 503);
  }

  const window = url.searchParams.get("window") ?? "all_time";
  const countColumn = POPULARITY_WINDOWS[window];
  if (!countColumn) {
    return errorResponse(request, "invalid_window",
      "Supported popularity windows are all_time, 30d and 90d.", 400);
  }

  const limit = parseLimit(url);
  if (limit === null) {
    return errorResponse(request, "invalid_limit",
      "The page limit must be an integer between 1 and 50.", 400);
  }

  let cursor = null;
  const rawCursor = url.searchParams.get("cursor");
  if (rawCursor !== null) {
    try { cursor = decodeCursor(rawCursor); } catch {
      return errorResponse(request, "invalid_cursor", "The page cursor is invalid.", 400);
    }
    if (
      cursor.v !== 1 || cursor.window !== window ||
      !Number.isSafeInteger(cursor.last_count) || cursor.last_count < 0 ||
      !isValidMbid(cursor.last_mbid)
    ) {
      return errorResponse(request, "invalid_cursor",
        "The page cursor does not belong to this popularity window.", 400);
    }
  }

  const lastCount = cursor?.last_count ?? null;
  const lastMbid = cursor?.last_mbid ?? "";
  const sql = [
    "SELECT r.mbid, r.title, r.artist_credit, r.length_ms, r.isrcs_json,",
    "r.first_release_date, p." + countColumn + " AS popularity_listen_count,",
    "p.source_variant_count FROM recording_popularity AS p",
    "INNER JOIN recordings AS r ON r.mbid = p.recording_mbid",
    "WHERE p." + countColumn + " > 0 AND (? IS NULL OR p." + countColumn + " < ?",
    "OR (p." + countColumn + " = ? AND p.recording_mbid > ?))",
    "ORDER BY p." + countColumn + " DESC, p.recording_mbid ASC LIMIT ?",
  ].join(" ");
  try {
    const result = await env.CATALOG_DB.prepare(sql).bind(
      lastCount, lastCount, lastCount, lastMbid, limit + 1,
    ).all();
    const rows = Array.isArray(result?.results) ? result.results : [];
    const hasMore = rows.length > limit;
    const pageRows = rows.slice(0, limit);
    const items = pageRows.map((row) => {
      const recording = mapRecording(row);
      if (!recording) return null;
      return {
        ...recording,
        popularity_listen_count: Number.isSafeInteger(row.popularity_listen_count)
          ? row.popularity_listen_count : 0,
        popularity_window: window,
        popularity_source: "listenbrainz",
        popularity_scope: "ListenBrainz public community",
        source_variant_count: Number.isSafeInteger(row.source_variant_count)
          ? row.source_variant_count : 1,
      };
    }).filter(Boolean);
    const lastRow = pageRows.at(-1);
    const nextCursor = hasMore && lastRow && isValidMbid(lastRow.mbid)
      ? encodeCursor({
          v: 1, window,
          last_count: Number(lastRow.popularity_listen_count),
          last_mbid: lastRow.mbid.toLowerCase(),
        })
      : null;

    return jsonResponse(request, {
      items, next_cursor: nextCursor,
      result_type: "metadata_only",
      count_unit: "distinct_sound_recording",
    }, 200, {
      "cache-control": "public, max-age=60, s-maxage=300, stale-while-revalidate=60",
    });
  } catch {
    return errorResponse(request, "catalogue_query_failed",
      "The AUREL popularity index could not complete this request.", 503);
  }
}

export default {
  async fetch(request, env = {}) {
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";

    if (request.method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: responseHeaders({ "cache-control": "public, max-age=86400" }),
      });
    }
    if (!["GET", "HEAD"].includes(request.method)) {
      return jsonResponse(request, {
        error: {
          code: "method_not_allowed",
          message: "AUREL Edge accepts GET, HEAD and OPTIONS requests only.",
        },
      }, 405, { allow: "GET, HEAD, OPTIONS" });
    }

    if (path === "/healthz") {
      return jsonResponse(request, {
        status: "ok", service: "aurel-edge", release: "v2",
      }, 200, { "cache-control": "no-store" });
    }
    if (path === "/v1/manifest") return manifestResponse(request, env);
    if (path === "/v1/catalog/stats") return catalogueStats(request, env);
    if (path === "/v1/catalog/search") return searchCatalogue(request, url, env);
    if (path === "/v1/catalog/popular") return popularCatalogue(request, url, env);
    return errorResponse(request, "not_found",
      "The requested AUREL Edge endpoint does not exist.", 404);
  },
};

export { MANIFEST, normalizeQuery, toFtsExpression, encodeCursor, decodeCursor };

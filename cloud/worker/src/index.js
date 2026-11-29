const MANIFEST_ETAG = 'W/"aurel-edge-manifest-v1"';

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

const MANIFEST = {
  schema_version: 1,
  service: {
    name: "AUREL Edge",
    product: "AUREL",
    release: "v1",
    mode: "stateless",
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
    mode: "federated_provider_catalogue",
    count_unit: "distinct_sound_recording",
    target_unique_recordings: 100000000,
    verified_global_unique_recordings: null,
    verified_global_count_available: false,
    current_index_status: "not_deployed",
  },
  cloud: {
    billing_policy: "zero_billing_only",
    firebase_plan: "spark",
    firebase_cloud_functions: false,
    global_audio_storage: false,
    full_catalogue_storage: false,
  },
  providers: [
    {
      id: "audius",
      status: "available_when_api_reachable",
      role: ["catalogue", "popularity"],
      playback: "per_recording_api_capability_and_terms_check",
    },
    {
      id: "jamendo",
      status: "requires_application_client_id",
      role: ["catalogue", "popularity"],
      playback: "per_recording_rights_and_application_terms_check",
    },
    {
      id: "internet_archive",
      status: "available_for_reviewed_items",
      role: ["open_audio_discovery"],
      playback: "explicit_item_level_rights_check",
    },
    {
      id: "openverse",
      status: "available_for_reviewed_items",
      role: ["open_audio_discovery"],
      playback: "verify_underlying_source_and_item_level_license",
    },
    {
      id: "wikimedia_commons",
      status: "available_for_reviewed_items",
      role: ["open_audio_discovery"],
      playback: "explicit_item_level_license_and_attribution_check",
    },
    {
      id: "musicbrainz",
      status: "metadata_only",
      role: ["recording_identity", "artist_release_metadata", "isrc"],
      playback: "not_provided",
    },
    {
      id: "listenbrainz",
      status: "metadata_only",
      role: ["community_popularity"],
      playback: "not_provided",
    },
    {
      id: "lastfm",
      status: "disabled_pending_approval",
      role: ["metadata_only"],
      playback: "not_provided",
    },
    {
      id: "soundcloud",
      status: "disabled_pending_approved_access",
      role: ["optional_catalogue"],
      playback: "not_enabled",
    },
    {
      id: "spotify",
      status: "disabled_in_zero_billing_baseline",
      role: ["optional_metadata"],
      playback: "not_provided",
    },
    {
      id: "apple_music",
      status: "disabled_in_zero_billing_baseline",
      role: ["optional_metadata"],
      playback: "not_provided",
    },
  ],
};

function responseHeaders(extra = {}) {
  return new Headers({
    ...SECURITY_HEADERS,
    ...CORS_HEADERS,
    ...extra,
  });
}

function jsonResponse(request, payload, status = 200, extraHeaders = {}) {
  const headers = responseHeaders({
    "content-type": "application/json; charset=utf-8",
    "cache-control": "no-store",
    ...extraHeaders,
  });

  if (request.method === "HEAD") {
    return new Response(null, { status, headers });
  }

  return new Response(JSON.stringify(payload), { status, headers });
}

function notFound(request) {
  return jsonResponse(request, {
    error: {
      code: "not_found",
      message: "The requested AUREL Edge endpoint does not exist.",
    },
  }, 404);
}

function methodNotAllowed(request) {
  return jsonResponse(request, {
    error: {
      code: "method_not_allowed",
      message: "AUREL Edge accepts GET, HEAD and OPTIONS requests only.",
    },
  }, 405, { allow: "GET, HEAD, OPTIONS" });
}

function manifestResponse(request) {
  const headers = responseHeaders({
    "content-type": "application/json; charset=utf-8",
    "cache-control": "public, max-age=60, s-maxage=300, stale-while-revalidate=60",
    etag: MANIFEST_ETAG,
  });

  const suppliedTags = request.headers.get("if-none-match") ?? "";
  if (suppliedTags.split(",").map((tag) => tag.trim()).includes(MANIFEST_ETAG)) {
    return new Response(null, { status: 304, headers });
  }

  if (request.method === "HEAD") {
    return new Response(null, { status: 200, headers });
  }

  return new Response(JSON.stringify(MANIFEST), { status: 200, headers });
}

export default {
  async fetch(request) {
    const url = new URL(request.url);
    const path = url.pathname.replace(/\/+$/, "") || "/";

    if (request.method === "OPTIONS") {
      return new Response(null, {
        status: 204,
        headers: responseHeaders({
          "cache-control": "public, max-age=86400",
        }),
      });
    }

    if (!["GET", "HEAD"].includes(request.method)) {
      return methodNotAllowed(request);
    }

    if (path === "/healthz") {
      return jsonResponse(request, {
        status: "ok",
        service: "aurel-edge",
        release: "v1",
      }, 200, { "cache-control": "no-store" });
    }

    if (path === "/v1/manifest") {
      return manifestResponse(request);
    }

    return notFound(request);
  },
};

export { MANIFEST };

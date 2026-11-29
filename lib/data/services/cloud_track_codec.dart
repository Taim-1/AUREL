import 'dart:convert';

import '../models/track.dart';

/// Sanitizes personal-library tracks before they leave the device.
///
/// Audio bytes, local file paths, offline download locations and credentialed
/// playback URLs are installation/provider state, not cloud-library data.
class CloudTrackCodec {
  const CloudTrackCodec._();

  static const int maxRecentTracks = 100;
  static const int maxHistoryDocumentBytes = 700 * 1024;

  static const Set<String> _stablePublicPlaybackProviders = {
    'audius',
    'jamendo',
    'openverse',
    'internet_archive',
    'wikimedia_commons',
  };

  static const Set<String> _sensitiveQueryKeys = {
    'access_token',
    'auth',
    'authorization',
    'bearer',
    'credential',
    'expires',
    'expiry',
    'jwt',
    'oauth_token',
    'signature',
    'sig',
    'token',
    'x-amz-credential',
    'x-amz-date',
    'x-amz-expires',
    'x-amz-security-token',
    'x-amz-signature',
    'x-amz-algorithm',
    'x-amz-signedheaders',
    'x-goog-algorithm',
    'x-goog-credential',
    'x-goog-date',
    'x-goog-expires',
    'x-goog-signature',
    'googleaccessid',
    'key-pair-id',
    'policy',
  };

  /// Returns a compact, safe representation for a cloud favourite or playlist.
  ///
  /// Only a public HTTPS playback URL from a known provider can be retained,
  /// and only when it has no credential/expiry parameters and the source
  /// record is currently playable. SoundCloud is excluded because its
  /// authorization headers are ephemeral and are intentionally never stored.
  static Map<String, dynamic> toCloudJson(Track track) {
    final json = track.toJson();
    final persistPlaybackUrl = _mayPersistPlaybackUrl(track);

    json['streamUrl'] = persistPlaybackUrl ? track.streamUrl : '';
    json['artworkUrl'] = _safePublicUrl(track.artworkUrl);
    json['sourceUrl'] = _safePublicUrl(track.sourceUrl);
    json['downloadUrl'] = '';
    json['downloadAllowed'] = false;
    json['isDownloaded'] = false;
    json['localPath'] = null;
    json['isPlayable'] = persistPlaybackUrl;
    json['alternatives'] = const <Map<String, dynamic>>[];

    // Track.toJson intentionally omits playbackHeaders. Remove any legacy
    // field if an older cached object or malformed source record supplied one.
    json.remove('playbackHeaders');
    return json;
  }

  /// Restores legacy/local/cloud JSON through the same streaming-only
  /// policy. Old offline flags, local paths, signed URLs and credential headers
  /// cannot re-enter the player after reinstall or account migration.
  static Track fromCloudJson(Map<String, dynamic> source) {
    // Track.fromJson deliberately discards legacy offline flags and local
    // paths. Detect the legacy download marker before parsing so an old
    // downloaded file cannot be mistaken for a fresh online stream source.
    final legacyOfflineRecord = source['isDownloaded'] == true;
    final sanitizedSource = <String, dynamic>{
      ...source,
      if (legacyOfflineRecord) 'streamUrl': '',
      if (legacyOfflineRecord) 'isPlayable': false,
    };
    final restored = Track.fromJson(sanitizedSource);
    return Track.fromJson(toCloudJson(restored));
  }

  /// Encodes newest-first listening history while keeping below Firestore's
  /// 1 MiB single-document limit with room for document/index overhead.
  static List<Map<String, dynamic>> encodeRecentHistory(
    Iterable<Track> tracks,
  ) {
    final encoded = <Map<String, dynamic>>[];
    for (final track in tracks.take(maxRecentTracks)) {
      final candidate = [...encoded, toCloudJson(track)];
      final bytes = utf8.encode(jsonEncode(candidate)).length;
      if (bytes > maxHistoryDocumentBytes) break;
      encoded.add(candidate.last);
    }
    return List<Map<String, dynamic>>.unmodifiable(encoded);
  }

  static bool _mayPersistPlaybackUrl(Track track) {
    if (!track.canPlay || track.isDownloaded || track.isMetadataOnly) {
      return false;
    }
    if (!_stablePublicPlaybackProviders.contains(track.providerId)) {
      return false;
    }

    return _safePublicUrl(track.streamUrl).isNotEmpty;
  }

  static String _safePublicUrl(String value) {
    final normalized = value.trim();
    if (normalized.isEmpty) return '';
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      return '';
    }

    final queryKeys = uri.queryParameters.keys
        .map((key) => key.toLowerCase())
        .toSet();
    if (queryKeys.any(
      (key) =>
          _sensitiveQueryKeys.contains(key) ||
          key.startsWith('x-amz-') ||
          key.startsWith('x-goog-'),
    )) {
      return '';
    }

    return uri.toString();
  }
}

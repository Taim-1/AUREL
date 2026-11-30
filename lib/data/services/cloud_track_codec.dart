import 'dart:convert';

import '../models/track.dart';

/// Sanitizes personal-library metadata before it leaves the device.
///
/// Audio bytes and local paths never leave the device. Stable, public
/// download metadata may be synced so a user can revalidate and download the
/// same recording again after reinstalling AUREL.
class CloudTrackCodec {
  const CloudTrackCodec._();

  static const int maxRecentTracks = 100;
  static const int maxHistoryDocumentBytes = 700 * 1024;

  static const Set<String> _approvedDownloadProviders = {
    'audius',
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

  /// Encodes one recording using a source that is actually eligible for
  /// AUREL's download-first policy. Metadata can be preserved when no source
  /// qualifies, but no stream or download URL is invented.
  static Map<String, dynamic> toCloudJson(Track track) {
    final candidates = <Track>[track, ...track.alternatives];
    final source = candidates.cast<Track?>().firstWhere(
      (candidate) =>
          candidate != null &&
          _approvedDownloadProviders.contains(candidate.providerId) &&
          candidate.canDownloadDirectly,
      orElse: () => null,
    );
    final selectedSource = source;
    final canPersistDownload = selectedSource != null &&
        _approvedDownloadProviders.contains(selectedSource.providerId) &&
        selectedSource.canDownloadDirectly;
    final canPersistPlayback = canPersistDownload &&
        selectedSource!.canPlay &&
        _safePublicUrl(selectedSource!.streamUrl).isNotEmpty &&
        _safePublicUrl(selectedSource.downloadUrl).isNotEmpty;
    final base = (selectedSource ?? track).toJson();

    // Preserve the best presentation metadata without mixing rights or URLs
    // between different source records.
    base['id'] = track.id;
    base['title'] = track.title;
    base['artist'] = track.artist;
    base['album'] = track.album;
    base['durationMs'] = track.durationMs;
    base['artworkUrl'] = _safePublicUrl(
      track.artworkUrl.isNotEmpty
          ? track.artworkUrl
          : (selectedSource?.artworkUrl ?? ''),
    );
    base['streamUrl'] = canPersistPlayback
        ? _safePublicUrl(selectedSource!.streamUrl)
        : '';
    base['downloadUrl'] = canPersistDownload
        ? _safePublicUrl(selectedSource!.downloadUrl)
        : '';
    base['downloadAllowed'] = canPersistDownload &&
        _safePublicUrl(selectedSource!.downloadUrl).isNotEmpty;
    base['licenseUrl'] = canPersistDownload
        ? _safeLicenseUrl(selectedSource!.licenseUrl)
        : '';
    base['licenseName'] =
        canPersistDownload ? selectedSource!.licenseName : '';
    base['attribution'] =
        canPersistDownload ? selectedSource!.attribution : '';
    base['sourceUrl'] = canPersistDownload
        ? _safePublicUrl(selectedSource!.sourceUrl)
        : '';
    base['recordingId'] = track.recordingId.isNotEmpty
        ? track.recordingId
        : (selectedSource?.recordingId ?? '');
    base['recordingIsrcs'] = track.recordingIsrcs.isNotEmpty
        ? track.recordingIsrcs
        : (selectedSource?.recordingIsrcs ?? const <String>[]);
    base['recordingMbid'] = track.recordingMbid.isNotEmpty
        ? track.recordingMbid
        : (selectedSource?.recordingMbid ?? '');
    base['isDownloaded'] = false;
    base['localPath'] = null;
    base['isPlayable'] = canPersistPlayback;
    base['isPreviewOnly'] = false;
    base['isMetadataOnly'] = !canPersistDownload;
    base['alternatives'] = const <Map<String, dynamic>>[];

    // Never persist short-lived authorization headers or request tokens.
    base.remove('playbackHeaders');
    return base;
  }

  /// Restores cloud metadata through the same fail-closed capability checks.
  static Track fromCloudJson(Map<String, dynamic> source) {
    final restored = Track.fromLibraryJson(source);
    return Track.fromJson(toCloudJson(restored));
  }

  /// Encodes newest-first listening/download history below Firestore's
  /// single-document size limit. No audio bytes or local file paths are added.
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

  static String _safeLicenseUrl(String value) {
    final normalized = value.trim();
    final uri = Uri.tryParse(normalized);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.toLowerCase() != 'creativecommons.org' ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment) {
      return '';
    }
    return uri.toString();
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

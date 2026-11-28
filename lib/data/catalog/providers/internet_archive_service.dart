import 'package:dio/dio.dart';

import '../../models/track.dart';

class InternetArchiveService {
  InternetArchiveService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 25),
                sendTimeout: const Duration(seconds: 12),
                responseType: ResponseType.json,
                headers: const {'Accept': 'application/json'},
              ),
            );

  final Dio _dio;

  Future<List<Track>> search(
    String query, {
    int page = 0,
    int pageSize = 12,
    CancelToken? cancelToken,
  }) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return const [];

    // Search title, creator and subject. The previous title-only query missed
    // artist searches and many archive records whose artist is indexed as creator.
    var safeQuery = normalized;
    for (final marker in const [
      '"', ':', '/', '+', '-', '!', '(', ')', '{', '}', '[', ']',
      '^', '~', '*', '?',
    ]) {
      safeQuery = safeQuery.replaceAll(marker, ' ');
    }
    safeQuery = safeQuery
        .replaceAll(String.fromCharCode(92), ' ')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (safeQuery.isEmpty) return const [];

    try {
      final response = await _dio.get<Map<String, dynamic>>(
        'https://archive.org/advancedsearch.php',
        queryParameters: {
          'q': 'mediatype:audio AND (title:"$safeQuery" OR creator:"$safeQuery" OR subject:"$safeQuery")',
          'fl[]': [
            'identifier',
            'title',
            'creator',
            'year',
            'licenseurl',
            'mediatype',
          ],
          'rows': pageSize.clamp(1, 20),
          'page': (page + 1).clamp(1, 500),
          'output': 'json',
        },
        cancelToken: cancelToken,
      );
      final docs = response.data?['response'];
      final rawItems = docs is Map ? docs['docs'] : null;
      if (rawItems is! List) {
        throw const InternetArchiveException(
          'The open audio catalogue returned an unreadable search result.',
        );
      }

      final identifiers = rawItems
          .whereType<Map>()
          .map((item) => (item['identifier'] ?? '').toString())
          .where((id) => id.isNotEmpty)
          .toList(growable: false);

      final resolved = <Track>[];
      for (var start = 0; start < identifiers.length; start += 3) {
        final chunk = identifiers.skip(start).take(3);
        final batch = await Future.wait(
          chunk.map(
            (identifier) => _resolveItem(
              identifier,
              cancelToken: cancelToken,
            ),
          ),
        );
        resolved.addAll(batch.whereType<Track>());
      }
      return resolved;
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) rethrow;
      final status = error.response?.statusCode;
      throw InternetArchiveException(
        status == 429
            ? 'The open audio catalogue is busy. Try again shortly.'
            : 'The open audio catalogue could not be reached. Check your connection.',
      );
    }
  }

  Future<Track?> _resolveItem(
    String identifier, {
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        'https://archive.org/metadata/$identifier',
        cancelToken: cancelToken,
      );
      final body = response.data;
      if (body == null) return null;

      final metadata = body['metadata'];
      if (metadata is! Map) return null;
      final licenseUrl = _canonicalLicenseUrl(
        _firstString(metadata['licenseurl']),
      );
      final licenseName = _licenseName(licenseUrl);
      if (licenseName == null) return null;

      final rawFiles = body['files'];
      if (rawFiles is! List) return null;
      final candidates = rawFiles
          .whereType<Map>()
          .where(_isPublicAudioFile)
          .toList(growable: false)
        ..sort((a, b) => _fileRank(_fileName(a)).compareTo(_fileRank(_fileName(b))));
      if (candidates.isEmpty) return null;

      final fileName = _fileName(candidates.first);
      if (fileName.isEmpty) return null;

      final title = _firstString(metadata['title']);
      final artist = _firstString(metadata['creator']);
      final album = _firstString(metadata['album']);
      final runtime = _firstString(metadata['runtime']);
      final seconds = double.tryParse(runtime) ?? 0;
      final mediaUrl =
          'https://archive.org/download/${Uri.encodeComponent(identifier)}/${Uri.encodeComponent(fileName)}';
      if (!_isSecureArchiveUrl(mediaUrl)) return null;
      final sourceUrl =
          'https://archive.org/details/${Uri.encodeComponent(identifier)}';
      final attribution =
          '"${title.isEmpty ? 'Untitled audio' : title}" by '
          '${artist.isEmpty ? 'Internet Archive contributor' : artist}. '
          'Source: $sourceUrl. License: $licenseName ($licenseUrl).';

      return Track.fromInternetArchive(
        identifier: identifier,
        title: title,
        artist: artist,
        album: album,
        artworkUrl:
            'https://archive.org/services/img/${Uri.encodeComponent(identifier)}',
        mediaUrl: mediaUrl,
        sourceUrl: sourceUrl,
        licenseUrl: licenseUrl,
        licenseName: licenseName,
        attribution: attribution,
        durationMs: (seconds * 1000).round(),
      );
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) rethrow;
      return null;
    } on FormatException {
      return null;
    }
  }

  bool _isPublicAudioFile(Map file) {
    final name = _fileName(file).toLowerCase();
    final isPrivate = (file['private'] ?? false).toString().toLowerCase() == 'true';
    final source = (file['source'] ?? '').toString().toLowerCase();
    if (isPrivate || source == 'metadata') return false;
    return const [
      '.mp3',
      '.m4a',
      '.aac',
      '.ogg',
      '.opus',
      '.flac',
      '.wav',
    ].any(name.endsWith);
  }

  String _fileName(Map file) => (file['name'] ?? '').toString();

  int _fileRank(String name) {
    final value = name.toLowerCase();
    if (value.endsWith('.mp3')) return 0;
    if (value.endsWith('.m4a')) return 1;
    if (value.endsWith('.aac')) return 2;
    if (value.endsWith('.ogg')) return 3;
    if (value.endsWith('.opus')) return 4;
    if (value.endsWith('.flac')) return 5;
    return 6;
  }

  String _firstString(dynamic value) {
    if (value is List) {
      return value
          .map((item) => item.toString().trim())
          .where((item) => item.isNotEmpty)
          .join(', ');
    }
    return value?.toString() ?? '';
  }

  String _canonicalLicenseUrl(String rawUrl) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null ||
        (uri.scheme != 'http' && uri.scheme != 'https') ||
        uri.host.toLowerCase() != 'creativecommons.org' ||
        uri.userInfo.isNotEmpty ||
        (uri.hasPort && uri.port != 80 && uri.port != 443)) {
      return '';
    }
    return uri.replace(scheme: 'https', port: null).toString();
  }

  String? _licenseName(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.toLowerCase() != 'creativecommons.org') {
      return null;
    }
    final path = uri.path.toLowerCase();
    final bySa = RegExp(r'/licenses/by-sa/([0-9.]+)/?
}

class InternetArchiveException implements Exception {
  const InternetArchiveException(this.message);

  final String message;

  @override
  String toString() => message;
}
).firstMatch(path);
    if (bySa != null) return 'CC BY-SA ${bySa.group(1)}';
    final by = RegExp(r'/licenses/by/([0-9.]+)/?
}

class InternetArchiveException implements Exception {
  const InternetArchiveException(this.message);

  final String message;

  @override
  String toString() => message;
}
).firstMatch(path);
    if (by != null) return 'CC BY ${by.group(1)}';
    if (RegExp(r'/publicdomain/zero/([0-9.]+)/?
}

class InternetArchiveException implements Exception {
  const InternetArchiveException(this.message);

  final String message;

  @override
  String toString() => message;
}
).hasMatch(path)) {
      return 'CC0';
    }
    if (RegExp(r'/publicdomain/mark/([0-9.]+)/?
}

class InternetArchiveException implements Exception {
  const InternetArchiveException(this.message);

  final String message;

  @override
  String toString() => message;
}
).hasMatch(path)) {
      return 'Public Domain Mark';
    }
    return null;
  }

  bool _isSecureArchiveUrl(String value) {
    final uri = Uri.tryParse(value.trim());
    return uri != null &&
        uri.scheme == 'https' &&
        (uri.host.toLowerCase() == 'archive.org' ||
            uri.host.toLowerCase() == 'www.archive.org');
  }
}

class InternetArchiveException implements Exception {
  const InternetArchiveException(this.message);

  final String message;

  @override
  String toString() => message;
}

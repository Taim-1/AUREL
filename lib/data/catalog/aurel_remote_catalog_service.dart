import 'package:dio/dio.dart';

import '../models/track.dart';

/// Queries AUREL's remote metadata index without copying the catalogue to the
/// phone. The index never supplies audio URLs; playback must come from an
/// independently authorized provider adapter.
class AurelRemoteCatalogService {
  AurelRemoteCatalogService({Dio? dio, String? baseUrl})
    : _baseUrl =
          (baseUrl ??
                  const String.fromEnvironment('AUREL_CATALOG_API_BASE_URL'))
              .trim(),
      _dio =
          dio ??
          Dio(
            BaseOptions(
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 20),
              sendTimeout: const Duration(seconds: 12),
              responseType: ResponseType.json,
            ),
          );

  final String _baseUrl;
  final Dio _dio;
  final Map<String, Map<int, String?>> _pageCursors = {};
  final Map<String, Set<int>> _pagesWithMore = {};

  bool get isConfigured {
    final uri = Uri.tryParse(_baseUrl);
    if (uri == null || !uri.hasAuthority || uri.host.isEmpty) return false;
    if (uri.scheme == 'https') return true;
    return uri.scheme == 'http' &&
        const {'localhost', '127.0.0.1', '10.0.2.2'}.contains(uri.host);
  }

  /// Reads the real bounded-index counts. These numbers describe only the
  /// configured AUREL metadata subset, never the global music catalogue.
  Future<AurelCatalogStats> stats({CancelToken? cancelToken}) async {
    if (!isConfigured) {
      throw const AurelCatalogIndexException(
        'The remote AUREL catalogue is not configured in this build.',
      );
    }

    try {
      final endpoint = Uri.parse(
        _baseUrl,
      ).resolve('/v1/catalog/stats').toString();
      final response = await _dio.get<Map<String, dynamic>>(
        endpoint,
        cancelToken: cancelToken,
      );
      final body = response.data;
      if (body == null) {
        throw const AurelCatalogIndexException(
          'The AUREL catalogue statistics response was empty.',
        );
      }
      try {
        return AurelCatalogStats.fromJson(body);
      } on FormatException {
        throw const AurelCatalogIndexException(
          'The AUREL catalogue returned invalid statistics.',
        );
      }
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) rethrow;
      throw const AurelCatalogIndexException(
        'The remote AUREL catalogue statistics are temporarily unavailable.',
      );
    }
  }

  /// Page numbers are translated into server-issued keyset cursors. The app
  /// requests only the visible page; it never downloads the entire index.
  Future<List<Track>> search(
    String query, {
    int page = 0,
    int limit = 50,
    CancelToken? cancelToken,
  }) async {
    final normalized = query.trim();
    if (!isConfigured || normalized.isEmpty || page < 0) {
      return const [];
    }

    final pageSize = limit.clamp(1, 50);
    final key = 'search:${normalized.toLowerCase()}:$pageSize';
    if (page == 0) {
      _pageCursors.remove(key);
      _pagesWithMore.remove(key);
    }
    final cursors = _pageCursors.putIfAbsent(key, () => {0: null});
    if (!cursors.containsKey(page)) return const [];
    _trimPaginationState();

    try {
      final endpoint = Uri.parse(
        _baseUrl,
      ).resolve('/v1/catalog/search').toString();
      final response = await _dio.get<Map<String, dynamic>>(
        endpoint,
        queryParameters: {
          'q': normalized,
          'limit': pageSize,
          if (cursors[page] != null) 'cursor': cursors[page],
        },
        cancelToken: cancelToken,
      );
      final body = response.data;
      if (body == null || body['items'] is! List) {
        throw const AurelCatalogIndexException(
          'The AUREL catalogue returned an unreadable response.',
        );
      }

      final items = (body['items'] as List)
          .whereType<Map>()
          .map(
            (item) =>
                Track.fromAurelCatalogIndex(Map<String, dynamic>.from(item)),
          )
          .where((track) => track.recordingMbid.isNotEmpty)
          .toList(growable: false);

      final rawCursor = body['next_cursor'];
      if (rawCursor is String && rawCursor.isNotEmpty) {
        cursors[page + 1] = rawCursor;
        _pagesWithMore.putIfAbsent(key, () => <int>{}).add(page);
      } else {
        cursors.remove(page + 1);
        _pagesWithMore[key]?.remove(page);
      }
      return items;
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) rethrow;
      throw const AurelCatalogIndexException(
        'The remote AUREL catalogue is temporarily unavailable.',
      );
    }
  }

  /// Fetches metadata ranked by ListenBrainz public-community activity.
  /// The response remains metadata-only until another provider authorizes
  /// playback of the same recording.
  Future<List<Track>> popular({
    String window = 'all_time',
    int page = 0,
    int limit = 50,
    CancelToken? cancelToken,
  }) async {
    const supportedWindows = {'all_time', '30d', '90d'};
    if (!isConfigured || !supportedWindows.contains(window) || page < 0) {
      return const [];
    }

    final pageSize = limit.clamp(1, 50);
    final key = 'popular:$window:$pageSize';
    if (page == 0) {
      _pageCursors.remove(key);
      _pagesWithMore.remove(key);
    }
    final cursors = _pageCursors.putIfAbsent(key, () => {0: null});
    if (!cursors.containsKey(page)) return const [];
    _trimPaginationState();

    try {
      final endpoint = Uri.parse(
        _baseUrl,
      ).resolve('/v1/catalog/popular').toString();
      final response = await _dio.get<Map<String, dynamic>>(
        endpoint,
        queryParameters: {
          'window': window,
          'limit': pageSize,
          if (cursors[page] != null) 'cursor': cursors[page],
        },
        cancelToken: cancelToken,
      );
      final body = response.data;
      if (body == null || body['items'] is! List) {
        throw const AurelCatalogIndexException(
          'The AUREL popularity index returned an unreadable response.',
        );
      }

      final items = (body['items'] as List).whereType<Map>().toList(
        growable: false,
      );
      final tracks = <Track>[];
      for (var index = 0; index < items.length; index++) {
        tracks.add(
          Track.fromAurelCatalogIndex(
            Map<String, dynamic>.from(items[index]),
            popularityRank: page * pageSize + index + 1,
          ),
        );
      }

      final rawCursor = body['next_cursor'];
      if (rawCursor is String && rawCursor.isNotEmpty) {
        cursors[page + 1] = rawCursor;
        _pagesWithMore.putIfAbsent(key, () => <int>{}).add(page);
      } else {
        cursors.remove(page + 1);
        _pagesWithMore[key]?.remove(page);
      }
      return tracks
          .where((track) => track.recordingMbid.isNotEmpty)
          .toList(growable: false);
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) rethrow;
      throw const AurelCatalogIndexException(
        'The AUREL popularity index is temporarily unavailable.',
      );
    }
  }

  bool hasMoreAfterPopularPage(String window, int page, {int limit = 50}) {
    final pageSize = limit.clamp(1, 50);
    return _pagesWithMore['popular:$window:$pageSize']?.contains(page) ?? false;
  }

  bool hasMoreAfterPage(String query, int page, {int limit = 50}) {
    final pageSize = limit.clamp(1, 50);
    final key = 'search:${query.trim().toLowerCase()}:$pageSize';
    return _pagesWithMore[key]?.contains(page) ?? false;
  }

  void _trimPaginationState() {
    while (_pageCursors.length > 80) {
      final oldestKey = _pageCursors.keys.first;
      _pageCursors.remove(oldestKey);
      _pagesWithMore.remove(oldestKey);
    }
  }

  void clearCursors() {
    _pageCursors.clear();
    _pagesWithMore.clear();
  }
}

/// Statistics for the bounded AUREL metadata index.
///
/// [targetUniqueRecordings] is a project target, not a measured total.
/// [verifiedGlobalUniqueRecordings] stays null unless a global count is
/// independently verified and returned by the service.
class AurelCatalogStats {
  const AurelCatalogStats({
    required this.indexScope,
    required this.indexedMusicBrainzRecordings,
    required this.popularityBackedRecordings,
    required this.sourceSnapshotCount,
    required this.latestSourceSnapshot,
    required this.targetUniqueRecordings,
    required this.verifiedGlobalUniqueRecordings,
    required this.globalCountVerified,
    required this.currentIndexStatus,
  });

  final String indexScope;
  final int indexedMusicBrainzRecordings;
  final int popularityBackedRecordings;
  final int sourceSnapshotCount;
  final String? latestSourceSnapshot;
  final int targetUniqueRecordings;
  final int? verifiedGlobalUniqueRecordings;
  final bool globalCountVerified;
  final String currentIndexStatus;

  factory AurelCatalogStats.fromJson(Map<String, dynamic> json) {
    final verifiedCount = _optionalNonNegativeCount(
      json['verified_global_unique_recordings'],
      'verified_global_unique_recordings',
    );
    final globalCountVerified = json['global_count_verified'] == true;
    if (globalCountVerified && verifiedCount == null) {
      throw const FormatException('A verified global count is missing.');
    }

    final indexScope = json['index_scope'];
    final latestSnapshot = json['latest_source_snapshot'];
    final status = json['current_index_status'];
    if (indexScope is! String ||
        indexScope.isEmpty ||
        status is! String ||
        status.isEmpty ||
        (latestSnapshot != null && latestSnapshot is! String)) {
      throw const FormatException('Invalid AUREL catalogue statistics.');
    }

    return AurelCatalogStats(
      indexScope: indexScope,
      indexedMusicBrainzRecordings: _requiredNonNegativeCount(
        json['indexed_musicbrainz_recordings'],
        'indexed_musicbrainz_recordings',
      ),
      popularityBackedRecordings: _requiredNonNegativeCount(
        json['popularity_backed_recordings'],
        'popularity_backed_recordings',
      ),
      sourceSnapshotCount: _requiredNonNegativeCount(
        json['source_snapshot_count'],
        'source_snapshot_count',
      ),
      latestSourceSnapshot: latestSnapshot as String?,
      targetUniqueRecordings: _requiredNonNegativeCount(
        json['target_unique_recordings'],
        'target_unique_recordings',
      ),
      verifiedGlobalUniqueRecordings: verifiedCount,
      globalCountVerified: globalCountVerified,
      currentIndexStatus: status,
    );
  }
}

int _requiredNonNegativeCount(Object? value, String field) {
  final parsed = _optionalNonNegativeCount(value, field);
  if (parsed == null) {
    throw FormatException('Invalid non-negative integer: $field');
  }
  return parsed;
}

int? _optionalNonNegativeCount(Object? value, String field) {
  if (value == null) return null;
  if (value is int && value >= 0 && value <= 9007199254740991) {
    return value;
  }
  if (value is num &&
      value.isFinite &&
      value >= 0 &&
      value <= 9007199254740991 &&
      value == value.roundToDouble()) {
    return value.toInt();
  }
  throw FormatException('Invalid non-negative integer: $field');
}

class AurelCatalogIndexException implements Exception {
  const AurelCatalogIndexException(this.message);

  final String message;

  @override
  String toString() => message;
}

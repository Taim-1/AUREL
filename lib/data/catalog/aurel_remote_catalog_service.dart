import 'package:dio/dio.dart';

import '../models/track.dart';

/// Queries AUREL's remote metadata index without copying the catalogue to the
/// phone. The index never supplies audio URLs; playback must come from an
/// independently authorized provider adapter.
class AurelRemoteCatalogService {
  AurelRemoteCatalogService({
    Dio? dio,
    String? baseUrl,
  }) : _baseUrl = (baseUrl ??
            const String.fromEnvironment('AUREL_CATALOG_API_BASE_URL'))
          .trim(),
       _dio = dio ??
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

    final key = normalized.toLowerCase();
    if (page == 0) {
      _pageCursors.remove(key);
      _pagesWithMore.remove(key);
    }
    final cursors = _pageCursors.putIfAbsent(key, () => {0: null});
    if (!cursors.containsKey(page)) return const [];

    while (_pageCursors.length > 80) {
      _pageCursors.remove(_pageCursors.keys.first);
    }

    try {
      final endpoint =
          '${_baseUrl.replaceFirst(RegExp(r'/+
      final response = await _dio.get<Map<String, dynamic>>(
        endpoint,
        queryParameters: {
          'q': normalized,
          'limit': limit.clamp(1, 50),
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
            (item) => Track.fromAurelCatalogIndex(
              Map<String, dynamic>.from(item),
            ),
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

  bool hasMoreAfterPage(String query, int page) =>
      _pagesWithMore[query.trim().toLowerCase()]?.contains(page) ?? false;

  void clearCursors() {
    _pageCursors.clear();
    _pagesWithMore.clear();
  }
}

class AurelCatalogIndexException implements Exception {
  const AurelCatalogIndexException(this.message);

  final String message;

  @override
  String toString() => message;
}
), '')}/v1/catalog/search';
      final response = await _dio.get<Map<String, dynamic>>(
        endpoint,
        queryParameters: {
          'q': normalized,
          'limit': limit.clamp(1, 50),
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
            (item) => Track.fromAurelCatalogIndex(
              Map<String, dynamic>.from(item),
            ),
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

  bool hasMoreAfterPage(String query, int page) =>
      _pagesWithMore[query.trim().toLowerCase()]?.contains(page) ?? false;

  void clearCursors() {
    _pageCursors.clear();
    _pagesWithMore.clear();
  }
}

class AurelCatalogIndexException implements Exception {
  const AurelCatalogIndexException(this.message);

  final String message;

  @override
  String toString() => message;
}

import 'package:dio/dio.dart';

import '../../models/track.dart';

class AudiusService {
  AudiusService({Dio? dio, String? apiKey})
    : _apiKey = apiKey ?? const String.fromEnvironment('AUDIUS_API_KEY'),
      _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: 'https://api.audius.co/v1/',
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 20),
              sendTimeout: const Duration(seconds: 12),
              responseType: ResponseType.json,
              headers: const {'Accept': 'application/json'},
            ),
          );

  final Dio _dio;
  final String _apiKey;

  Map<String, String> get _headers =>
      _apiKey.isEmpty ? const {} : {'x-api-key': _apiKey};

  Future<List<Track>> search(
    String query, {
    int limit = 25,
    int offset = 0,
    CancelToken? cancelToken,
  }) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return const [];

    final body = await _get('tracks/search', {
      'query': normalized,
      'sort_method': 'popular',
      'app_name': 'AUREL',
      'limit': _safeLimit(limit),
      'offset': _safeOffset(offset),
    }, cancelToken: cancelToken);
    return _rankByPosition(
      _parseTracks(body),
      tier: 1,
      chart: 'popular search',
      scope: 'Audius search',
      rankOffset: offset,
    );
  }

  Future<List<Track>> trending({
    int limit = 25,
    int offset = 0,
    String time = 'allTime',
    CancelToken? cancelToken,
  }) async {
    final body = await _get('tracks/trending', {
      'time': time,
      'app_name': 'AUREL',
      'limit': _safeLimit(limit),
      'offset': _safeOffset(offset),
    }, cancelToken: cancelToken);
    return _rankByPosition(
      _parseTracks(body),
      tier: 2,
      chart: 'trending',
      scope: 'Audius',
      rankOffset: offset,
    );
  }

  List<Track> _rankByPosition(
    List<Track> tracks, {
    required int tier,
    required String chart,
    required String scope,
    int rankOffset = 0,
  }) => List<Track>.generate(tracks.length, (index) {
    return tracks[index].copyWith(
      popularityTier: tier,
      popularityRank: rankOffset + index + 1,
      popularitySource: 'audius',
      popularityChart: chart,
      popularityScope: scope,
    );
  }, growable: false);

  Future<Map<String, dynamic>> _get(
    String path,
    Map<String, Object> parameters, {
    CancelToken? cancelToken,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        path,
        queryParameters: parameters,
        cancelToken: cancelToken,
        options: Options(headers: _headers),
      );
      final body = response.data;
      if (body == null) {
        throw const AudiusException(
          'The music catalogue returned an empty response.',
        );
      }
      if (response.statusCode == 429) {
        throw const AudiusException('Music search is busy. Try again shortly.');
      }
      return body;
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) rethrow;
      final status = error.response?.statusCode;
      throw AudiusException(
        status == 429
            ? 'Music search is busy. Try again shortly.'
            : status == 401 || status == 403
            ? 'Music catalogue access is unavailable.'
            : 'A music collection could not be reached. Check your connection.',
      );
    }
  }

  List<Track> _parseTracks(Map<String, dynamic> body) {
    final raw = body['data'];
    if (raw is! List) {
      throw const AudiusException(
        'The music catalogue returned an unreadable track list.',
      );
    }
    // API flags indicate endpoint availability, not AUREL's rights to
    // retain an offline copy. Preserve search metadata without audio URLs.
    return raw
        .whereType<Map>()
        .map((item) => Track.fromAudius(Map<String, dynamic>.from(item)))
        .where((track) => track.id != 'audius-')
        .toList(growable: false);
  }

  /// Adds the configured public API key only for the source request.
  /// Audius is enabled in production only after the required guardian review.
  Future<Track> prepareForPlayback(Track track) async {
    if (track.providerId != 'audius' || !track.canPlay) {
      throw const AudiusException(
        'This Audius recording is not approved for AUREL playback.',
      );
    }
    return track.copyWith(playbackHeaders: _headers);
  }

  /// Prepares the official download endpoint with the same API configuration
  /// used for catalog requests. The downloader still revalidates the URL.
  Future<Track> prepareForDownload(Track track) async {
    if (track.providerId != 'audius' || !track.canDownloadDirectly) {
      throw const AudiusException(
        'This Audius recording is not approved for offline download.',
      );
    }
    return track.copyWith(playbackHeaders: _headers);
  }

  String _safeLimit(int value) => value.clamp(1, 100).toString();
  String _safeOffset(int value) => value.clamp(0, 1000000).toString();
}

class AudiusException implements Exception {
  const AudiusException(this.message);

  final String message;

  @override
  String toString() => message;
}

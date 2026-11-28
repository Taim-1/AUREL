import 'package:dio/dio.dart';

import '../../models/track.dart';

/// Last.fm adds broad discovery metadata and artist/album context.
/// It is deliberately metadata-only: Last.fm does not provide AUREL with
/// an authorized full-track audio stream.
class LastFmCatalogService {
  LastFmCatalogService({Dio? dio, String? apiKey, bool? termsApproved})
    : _apiKey = apiKey ?? const String.fromEnvironment('LASTFM_API_KEY'),
      _termsApproved =
          termsApproved ?? const bool.fromEnvironment('LASTFM_API_APPROVED'),
      _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: 'https://ws.audioscrobbler.com/2.0/',
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 18),
              responseType: ResponseType.json,
              headers: const {
                'Accept': 'application/json',
                'User-Agent': 'AUREL/1.0.0 (https://github.com/Taim-1/AUREL)',
              },
            ),
          );

  final Dio _dio;
  final String _apiKey;
  final bool _termsApproved;

  /// Last.fm public-app data is intentionally opt-in. A key alone does not
  /// establish written approval for public display and its required branding.
  bool get isConfigured => _apiKey.trim().isNotEmpty && _termsApproved;

  Future<List<Track>> topTracks({
    int limit = 30,
    int page = 1,
    CancelToken? cancelToken,
  }) async {
    if (!isConfigured) {
      throw const LastFmCatalogException(
        'Last.fm discovery is not configured for this build.',
      );
    }
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '',
        queryParameters: {
          'method': 'chart.gettoptracks',
          'api_key': _apiKey,
          'format': 'json',
          'limit': limit.clamp(1, 100),
          'page': page.clamp(1, 100000),
        },
        cancelToken: cancelToken,
      );
      _throwForApiError(response.data);
      final chart = response.data?['tracks'];
      final rawTracks = chart is Map ? chart['track'] : null;
      return _rankByPosition(
        _parseTracks(rawTracks),
        tier: 5,
        chart: 'top tracks',
        scope: 'Last.fm global chart',
        rankOffset: (page - 1) * limit.clamp(1, 100),
      );
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) rethrow;
      throw const LastFmCatalogException(
        'Last.fm charts are temporarily unavailable.',
      );
    }
  }

  /// Returns an artist's most-played recordings from Last.fm's global
  /// listening data. Results remain metadata-only until a playback provider
  /// independently supplies an authorized stream.
  Future<List<Track>> artistTopTracks(
    String artist, {
    int limit = 30,
    int page = 1,
    CancelToken? cancelToken,
  }) async {
    final normalized = artist.trim();
    if (normalized.isEmpty) return const [];
    if (!isConfigured) {
      throw const LastFmCatalogException(
        'Last.fm discovery is not configured for this build.',
      );
    }

    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '',
        queryParameters: {
          'method': 'artist.gettoptracks',
          'artist': normalized,
          'api_key': _apiKey,
          'format': 'json',
          'limit': limit.clamp(1, 100),
          'page': page.clamp(1, 100000),
        },
        cancelToken: cancelToken,
      );
      _throwForApiError(response.data);
      final topTracks = response.data?['toptracks'];
      final rawTracks = topTracks is Map ? topTracks['track'] : null;
      return _rankByPosition(
        _parseTracks(rawTracks),
        tier: 3,
        chart: 'artist top tracks',
        scope: 'Last.fm artist',
        rankOffset: (page - 1) * limit.clamp(1, 100),
      );
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) rethrow;
      final status = error.response?.statusCode;
      throw LastFmCatalogException(
        status == 429
            ? 'Last.fm artist discovery is busy. Try again shortly.'
            : status == 403
            ? 'Last.fm API access is unavailable for this key.'
            : 'Artist recordings could not be reached.',
      );
    }
  }

  /// Resolves an artist name through Last.fm before requesting that
  /// artist's top tracks. This avoids treating every song-title search as an
  /// artist lookup and creating false source failures for ordinary searches.
  Future<List<Track>> searchArtistTopTracks(
    String query, {
    int limit = 30,
    int page = 1,
    CancelToken? cancelToken,
  }) async {
    final normalized = query.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (normalized.isEmpty) return const [];
    if (!isConfigured) {
      throw const LastFmCatalogException(
        'Last.fm discovery is not configured for this build.',
      );
    }

    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '',
        queryParameters: {
          'method': 'artist.search',
          'artist': normalized,
          'api_key': _apiKey,
          'format': 'json',
          'limit': 10,
        },
        cancelToken: cancelToken,
      );
      _throwForApiError(response.data);
      final results = response.data?['results'];
      final matches = results is Map ? results['artistmatches'] : null;
      final artists = _asMaps(matches is Map ? matches['artist'] : null);

      String? exactArtist;
      final target = normalized.toLowerCase();
      for (final item in artists) {
        final name = (item['name'] ?? '').toString().trim();
        final normalizedName = name.toLowerCase().replaceAll(
          RegExp(r'\s+'),
          ' ',
        );
        if (name.isNotEmpty && normalizedName == target) {
          exactArtist = name;
          break;
        }
      }
      if (exactArtist == null) return const [];

      return await artistTopTracks(
        exactArtist,
        limit: limit,
        page: page,
        cancelToken: cancelToken,
      );
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) rethrow;
      final status = error.response?.statusCode;
      throw LastFmCatalogException(
        status == 429
            ? 'Last.fm artist discovery is busy. Try again shortly.'
            : status == 403
            ? 'Last.fm API access is unavailable for this key.'
            : 'Artist search could not be reached.',
      );
    }
  }

  Future<List<Track>> search(
    String query, {
    int limit = 30,
    int page = 1,
    CancelToken? cancelToken,
  }) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return const [];
    if (!isConfigured) {
      throw const LastFmCatalogException(
        'Last.fm discovery is not configured for this build.',
      );
    }

    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '',
        queryParameters: {
          'method': 'track.search',
          'track': normalized,
          'api_key': _apiKey,
          'format': 'json',
          'limit': limit.clamp(1, 100),
          'page': page.clamp(1, 100000),
        },
        cancelToken: cancelToken,
      );

      _throwForApiError(response.data);
      final results = response.data?['results'];
      final matches = results is Map ? results['trackmatches'] : null;
      final rawTracks = matches is Map ? matches['track'] : null;
      return _rankByPosition(
        _parseTracks(rawTracks),
        tier: 1,
        chart: 'search results',
        scope: 'Last.fm search',
        rankOffset: (page - 1) * limit.clamp(1, 100),
      );
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) rethrow;
      final status = error.response?.statusCode;
      throw LastFmCatalogException(
        status == 429
            ? 'Last.fm discovery is busy. Try again shortly.'
            : status == 403
            ? 'Last.fm API access is unavailable for this key.'
            : 'Last.fm discovery could not be reached.',
      );
    }
  }

  /// Last.fm charts/search are discovery metadata only. Their response
  /// order is carried forward as a relative signal, never as playback rights.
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
      popularitySource: 'lastfm',
      popularityChart: chart,
      popularityScope: scope,
    );
  }, growable: false);

  void _throwForApiError(Map<String, dynamic>? payload) {
    final rawCode = payload?['error'];
    if (rawCode == null) return;
    final code = rawCode is num
        ? rawCode.toInt()
        : int.tryParse(rawCode.toString());
    final message = switch (code) {
      4 => 'Last.fm access is not authorized for this API key.',
      6 || 7 => 'Last.fm rejected the discovery request parameters.',
      10 => 'Last.fm API key is invalid. Check the key in the app build.',
      11 || 16 => 'Last.fm is temporarily unavailable. Try again shortly.',
      29 => 'Last.fm rate limit reached. Try again in a moment.',
      _ => 'Last.fm could not complete the discovery request.',
    };
    throw LastFmCatalogException(message);
  }

  List<Map<String, dynamic>> _asMaps(dynamic value) {
    if (value is Map) {
      return [Map<String, dynamic>.from(value)];
    }
    if (value is List) {
      return value
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(growable: false);
    }
    return const [];
  }

  List<Track> _parseTracks(dynamic rawTracks) => _asMaps(rawTracks)
      .map(Track.fromLastFm)
      .where((track) => track.id.isNotEmpty)
      .toList(growable: false);
}

class LastFmCatalogException implements Exception {
  const LastFmCatalogException(this.message);

  final String message;

  @override
  String toString() => message;
}
Formatted 1 file (1 changed) in 0.01 seconds.

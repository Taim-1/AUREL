import 'package:dio/dio.dart';

import '../../models/track.dart';
import '../../repositories/library_repository.dart';

class JamendoService {
  JamendoService(this._repository, {Dio? dio})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: 'https://api.jamendo.com/v3.0/',
              connectTimeout: const Duration(seconds: 12),
              receiveTimeout: const Duration(seconds: 20),
              sendTimeout: const Duration(seconds: 12),
              responseType: ResponseType.json,
              headers: const {'Accept': 'application/json'},
            ),
          );

  final LibraryRepository _repository;
  final Dio _dio;

  // A production application ID must be configured through the build.
  // The public example ID is for testing only and is intentionally not used.
  String _clientId = const String.fromEnvironment('JAMENDO_CLIENT_ID');
  String get clientId => _clientId;

  Future<void> initialize() async {
    final saved = await _repository.loadClientId();
    if (saved != null && saved.trim().isNotEmpty) {
      _clientId = saved.trim();
    }
  }

  Future<void> setClientId(String value) async {
    final normalized = value.trim();
    if (normalized.isEmpty) {
      throw ArgumentError('Enter the AUREL catalogue access ID.');
    }
    _clientId = normalized;
    await _repository.saveClientId(normalized);
  }

  Future<List<Track>> popular({
    int limit = 30,
    int offset = 0,
    CancelToken? cancelToken,
  }) async {
    final tracks = await _requestTracks({
      'order': 'popularity_total',
      'limit': _safeLimit(limit),
      'offset': _safeOffset(offset),
    }, cancelToken: cancelToken);
    return _rankByPosition(
      tracks,
      tier: 2,
      chart: 'popular',
      scope: 'Jamendo',
      rankOffset: offset,
    );
  }

  Future<List<Track>> search(
    String query, {
    int limit = 30,
    int offset = 0,
    CancelToken? cancelToken,
  }) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return const [];
    final tracks = await _requestTracks({
      'search': normalized,
      // Jamendo documents boost as the way to blend popularity into
      // relevance-preserving search without replacing the relevance order.
      'boost': 'popularity_total',
      'limit': _safeLimit(limit),
      'offset': _safeOffset(offset),
    }, cancelToken: cancelToken);
    return _rankByPosition(
      tracks,
      tier: 1,
      chart: 'popular search',
      scope: 'Jamendo search',
      rankOffset: offset,
    );
  }

  Future<List<Track>> byTag(
    String tag, {
    int limit = 30,
    int offset = 0,
    CancelToken? cancelToken,
  }) async {
    final normalized = tag.trim();
    if (normalized.isEmpty) return const [];
    final tracks = await _requestTracks({
      'tags': normalized,
      'boost': 'popularity_total',
      'limit': _safeLimit(limit),
      'offset': _safeOffset(offset),
    }, cancelToken: cancelToken);
    return _rankByPosition(
      tracks,
      tier: 2,
      chart: 'popular tag results',
      scope: 'Jamendo',
      rankOffset: offset,
    );
  }

  /// Searches a union of genre, instrument and theme tags in one request.
  /// Jamendo's fuzzytags parameter treats the supplied tags as OR, unlike
  /// tags, which requires every tag to match.
  Future<List<Track>> byFuzzyTags(
    List<String> tags, {
    int limit = 50,
    int offset = 0,
    CancelToken? cancelToken,
  }) async {
    final normalizedTags = tags
        .map((tag) => tag.trim().toLowerCase())
        .where((tag) => tag.isNotEmpty)
        .toSet()
        .toList(growable: false);
    if (normalizedTags.isEmpty) return const <Track>[];

    final tracks = await _requestTracks({
      'fuzzytags': normalizedTags.join(' '),
      'boost': 'popularity_month',
      'limit': _safeLimit(limit),
      'offset': _safeOffset(offset),
    }, cancelToken: cancelToken);
    return _rankByPosition(
      tracks,
      tier: 2,
      chart: 'monthly popular genre results',
      scope: 'Jamendo genres',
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
      popularitySource: 'jamendo',
      popularityChart: chart,
      popularityScope: scope,
    );
  }, growable: false);

  String _safeLimit(int value) => value.clamp(1, 200).toString();
  String _safeOffset(int value) => value.clamp(0, 1000000).toString();

  Future<List<Track>> _requestTracks(
    Map<String, String> extra, {
    CancelToken? cancelToken,
  }) async {
    if (_clientId.isEmpty) {
      throw const JamendoException(
        'A music collection is not configured for this build yet.',
      );
    }
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        'tracks/',
        queryParameters: {
          'client_id': _clientId,
          'format': 'json',
          'audioformat': 'mp32',
          'audiodlformat': 'mp32',
          'imagesize': '300',
          'include': 'musicinfo',
          ...extra,
        },
        cancelToken: cancelToken,
      );
      final body = response.data;
      if (body == null) {
        throw const FormatException('Empty music response.');
      }

      final headers = body['headers'];
      if (headers is Map && headers['status'] == 'error') {
        final message = headers['error_message']?.toString();
        throw JamendoException(
          message == null || message.isEmpty
              ? 'The music catalogue could not complete this request.'
              : message,
        );
      }

      final results = body['results'];
      if (results is! List) {
        throw const FormatException('Unexpected music response.');
      }

      return results
          .whereType<Map<String, dynamic>>()
          .map(Track.fromJamendo)
          .where((track) => track.id.isNotEmpty && track.streamUrl.isNotEmpty)
          .toList(growable: false);
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) rethrow;
      final status = error.response?.statusCode;
      final detail = status == 401 || status == 403
          ? 'The music catalogue access settings need to be checked.'
          : status == 429
          ? 'Music search is temporarily busy. Try again in a moment.'
          : 'Could not reach the music catalogue. Check your connection and try again.';
      throw JamendoException(detail);
    } on FormatException {
      throw const JamendoException(
        'The music service returned an unreadable response.',
      );
    }
  }
}

class JamendoException implements Exception {
  const JamendoException(this.message);
  final String message;

  @override
  String toString() => message;
}

import 'package:dio/dio.dart';

import '../../models/track.dart';
import '../../services/catalog_token_service.dart';

class OpenverseService {
  OpenverseService({Dio? dio, this.tokens})
      : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: 'https://api.openverse.org/v1/',
                connectTimeout: const Duration(seconds: 12),
                receiveTimeout: const Duration(seconds: 25),
                sendTimeout: const Duration(seconds: 12),
                responseType: ResponseType.json,
                headers: const {'Accept': 'application/json'},
              ),
            );

  final Dio _dio;
  final CatalogTokenService? tokens;

  static const _permittedLicenses = 'by,by-sa,cc0,pdm';

  Future<List<Track>> search(
    String query, {
    int page = 1,
    int pageSize = 15,
    CancelToken? cancelToken,
  }) async {
    final normalized = query.trim();
    if (normalized.isEmpty) return const [];

    String? accessToken;
    final tokenService = tokens;
    if (tokenService != null) {
      try {
        accessToken = await tokenService.tokenFor('openverse');
      } on CatalogTokenException {
        // Anonymous API access remains available when optional credentials or
        // account sign-in have not been configured.
        accessToken = null;
      }
    }

    try {
      final response = await _dio.get<Map<String, dynamic>>(
        'audio/',
        queryParameters: {
          'q': normalized,
          'category': 'music',
          'license': _permittedLicenses,
          'extension': 'mp3,ogg,wav,m4a,flac',
          'mature': false,
          'filter_dead': true,
          'page': page.clamp(1, 500),
          'page_size': pageSize.clamp(1, 20),
        },
        cancelToken: cancelToken,
        options: accessToken == null
            ? null
            : Options(headers: {'Authorization': 'Bearer $accessToken'}),
      );
      final body = response.data;
      final raw = body?['results'];
      if (raw is! List) {
        throw const OpenverseException(
          'The open music catalogue returned an unreadable result.',
        );
      }
      // Openverse does not verify the underlying source's licence.
      // Keep results for identification only; the app model never exposes
      // their media URLs as playable or downloadable.
      return raw
          .whereType<Map>()
          .map(
            (item) => Track.fromOpenverse(
              Map<String, dynamic>.from(item),
            ),
          )
          .toList(growable: false);
    } on DioException catch (error) {
      if (error.type == DioExceptionType.cancel) rethrow;
      final status = error.response?.statusCode;
      throw OpenverseException(
        status == 429
            ? 'Open music search is busy. Try again shortly.'
            : status == 401 || status == 403
                ? 'Open music access is not configured for this request.'
                : 'The open music catalogue could not be reached. Check your connection.',
      );
    }
  }
}

class OpenverseException implements Exception {
  const OpenverseException(this.message);

  final String message;

  @override
  String toString() => message;
}

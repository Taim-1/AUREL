import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurel/data/catalog/aurel_remote_catalog_service.dart';
import 'package:aurel/data/models/track.dart';

void main() {
  group('AUREL remote catalogue configuration', () {
    test('stays disabled until a server URL is configured', () {
      expect(AurelRemoteCatalogService(baseUrl: '').isConfigured, isFalse);
      expect(
        AurelRemoteCatalogService(baseUrl: 'not-a-url').isConfigured,
        isFalse,
      );
    });

    test('accepts HTTPS production endpoints', () {
      expect(
        AurelRemoteCatalogService(
          baseUrl: 'https://catalog.example.com',
        ).isConfigured,
        isTrue,
      );
    });

    test('allows HTTP only for local development hosts', () {
      expect(
        AurelRemoteCatalogService(
          baseUrl: 'http://localhost:8000',
        ).isConfigured,
        isTrue,
      );
      expect(
        AurelRemoteCatalogService(
          baseUrl: 'http://catalog.example.com',
        ).isConfigured,
        isFalse,
      );
    });
  });

  test('uses server cursors to fetch only the requested search page', () async {
    final receivedCursors = <String?>[];
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final cursor = options.queryParameters['cursor'] as String?;
          receivedCursors.add(cursor);
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'items': [
                  {
                    'mbid': cursor == null
                        ? '12345678-1234-4234-8234-123456789abc'
                        : '22345678-1234-4234-8234-123456789abc',
                    'title': 'Recording',
                    'artist_credit': 'AUREL Test Artist',
                    'length_ms': 180000,
                    'isrcs': <String>[],
                  },
                ],
                'next_cursor': cursor == null ? 'server-cursor-1' : null,
              },
            ),
          );
        },
      ),
    );

    final service = AurelRemoteCatalogService(
      dio: dio,
      baseUrl: 'https://catalog.example.com',
    );

    final firstPage = await service.search('AUREL');
    expect(firstPage, hasLength(1));
    expect(service.hasMoreAfterPage('AUREL', 0), isTrue);

    final secondPage = await service.search('AUREL', page: 1);
    expect(secondPage, hasLength(1));
    expect(receivedCursors, [null, 'server-cursor-1']);
    expect(service.hasMoreAfterPage('AUREL', 1), isFalse);
  });

  test(
    'uses separate ListenBrainz popularity cursors and preserves provenance',
    () async {
      final receivedCursors = <String?>[];
      final receivedWindows = <String?>[];
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            receivedCursors.add(options.queryParameters['cursor'] as String?);
            receivedWindows.add(options.queryParameters['window'] as String?);
            final cursor = options.queryParameters['cursor'] as String?;
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'items': [
                    {
                      'mbid': cursor == null
                          ? '32345678-1234-4234-8234-123456789abc'
                          : '42345678-1234-4234-8234-123456789abc',
                      'title': 'Popular recording',
                      'artist_credit': 'AUREL Test Artist',
                      'length_ms': 210000,
                      'isrcs': ['USABC2600001'],
                      'popularity_listen_count': 12345,
                      'popularity_window': '30d',
                      'popularity_source': 'listenbrainz',
                      'popularity_scope': 'ListenBrainz public community',
                    },
                  ],
                  'next_cursor': cursor == null
                      ? 'listenbrainz-30d-cursor'
                      : null,
                },
              ),
            );
          },
        ),
      );

      final service = AurelRemoteCatalogService(
        dio: dio,
        baseUrl: 'https://catalog.example.com',
      );

      final firstPage = await service.popular(window: '30d');
      expect(firstPage, hasLength(1));
      expect(firstPage.single.popularityTier, 5);
      expect(firstPage.single.popularityRank, 1);
      expect(firstPage.single.popularitySource, 'listenbrainz');
      expect(
        firstPage.single.popularityChart,
        'ListenBrainz 30d public listens',
      );
      expect(firstPage.single.popularityScope, 'ListenBrainz public community');
      expect(firstPage.single.canPlay, isFalse);
      expect(service.hasMoreAfterPopularPage('30d', 0), isTrue);
      expect(service.hasMoreAfterPopularPage('90d', 0), isFalse);

      final secondPage = await service.popular(window: '30d', page: 1);
      expect(secondPage, hasLength(1));
      expect(secondPage.single.popularityRank, 51);
      expect(receivedCursors, [null, 'listenbrainz-30d-cursor']);
      expect(receivedWindows, ['30d', '30d']);
      expect(service.hasMoreAfterPopularPage('30d', 1), isFalse);
    },
  );

  test(
    'ignores popularity records without a valid MusicBrainz recording ID',
    () async {
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'items': [
                    {
                      'mbid': 'not-a-valid-mbid',
                      'title': 'Unverified popular item',
                      'artist_credit': 'Unknown Artist',
                      'popularity_listen_count': 1000,
                    },
                    {
                      'mbid': '52345678-1234-4234-8234-123456789abc',
                      'title': 'Verified popular item',
                      'artist_credit': 'AUREL Artist',
                      'popularity_listen_count': 900,
                    },
                  ],
                  'next_cursor': null,
                },
              ),
            );
          },
        ),
      );

      final service = AurelRemoteCatalogService(
        dio: dio,
        baseUrl: 'https://catalog.example.com',
      );
      final results = await service.popular();

      expect(results, hasLength(1));
      expect(results.single.title, 'Verified popular item');
      expect(
        results.single.recordingMbid,
        '52345678-1234-4234-8234-123456789abc',
      );
    },
  );

  test('keeps search pagination cursors isolated by page size', () async {
    final received = <({int limit, String? cursor})>[];
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final limit = options.queryParameters['limit'] as int;
          final cursor = options.queryParameters['cursor'] as String?;
          received.add((limit: limit, cursor: cursor));
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'items': [
                  {
                    'mbid': '12345678-1234-4234-8234-123456789abc',
                    'title': 'Recording',
                    'artist_credit': 'AUREL Test Artist',
                    'length_ms': 180000,
                    'isrcs': <String>[],
                  },
                ],
                'next_cursor': 'cursor-$limit',
              },
            ),
          );
        },
      ),
    );

    final service = AurelRemoteCatalogService(
      dio: dio,
      baseUrl: 'https://catalog.example.com',
    );

    await service.search('AUREL', limit: 2);
    expect(service.hasMoreAfterPage('AUREL', 0, limit: 2), isTrue);
    expect(service.hasMoreAfterPage('AUREL', 0, limit: 3), isFalse);

    // Page 1 for a new page size cannot accidentally reuse the old cursor.
    expect(await service.search('AUREL', page: 1, limit: 3), isEmpty);
    await service.search('AUREL', limit: 3);
    await service.search('AUREL', page: 1, limit: 2);

    expect(received, [
      (limit: 2, cursor: null),
      (limit: 3, cursor: null),
      (limit: 2, cursor: 'cursor-2'),
    ]);
  });

  test('uses the requested page size when ranking popular results', () async {
    final receivedCursors = <String?>[];
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          final cursor = options.queryParameters['cursor'] as String?;
          receivedCursors.add(cursor);
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'items': [
                  {
                    'mbid': '32345678-1234-4234-8234-123456789abc',
                    'title': 'Popular recording',
                    'artist_credit': 'AUREL Test Artist',
                    'length_ms': 210000,
                    'isrcs': <String>[],
                    'popularity_listen_count': 12345,
                    'popularity_window': '30d',
                    'popularity_source': 'listenbrainz',
                    'popularity_scope': 'ListenBrainz public community',
                  },
                ],
                'next_cursor': cursor == null ? 'small-page-cursor' : null,
              },
            ),
          );
        },
      ),
    );

    final service = AurelRemoteCatalogService(
      dio: dio,
      baseUrl: 'https://catalog.example.com',
    );
    final first = await service.popular(window: '30d', limit: 1);
    final second = await service.popular(window: '30d', page: 1, limit: 1);

    expect(first.single.popularityRank, 1);
    expect(second.single.popularityRank, 2);
    expect(receivedCursors, [null, 'small-page-cursor']);
    expect(service.hasMoreAfterPopularPage('30d', 0, limit: 1), isTrue);
    expect(service.hasMoreAfterPopularPage('30d', 0), isFalse);
  });

  test(
    'reads real bounded-index statistics without claiming a global count',
    () async {
      final requestedPaths = <String>[];
      final dio = Dio();
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requestedPaths.add(Uri.parse(options.path).path);
            handler.resolve(
              Response<Map<String, dynamic>>(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'index_scope': 'bounded_musicbrainz_cc0_metadata_subset',
                  'indexed_musicbrainz_recordings': 12500,
                  'popularity_backed_recordings': 8200,
                  'source_snapshot_count': 3,
                  'latest_source_snapshot': 'mbdump-2026-11-29',
                  'target_unique_recordings': 100000000,
                  'verified_global_unique_recordings': null,
                  'global_count_verified': false,
                  'current_index_status': 'partial_bounded_index',
                },
              ),
            );
          },
        ),
      );

      final service = AurelRemoteCatalogService(
        dio: dio,
        baseUrl: 'https://catalog.example.com',
      );
      final stats = await service.stats();

      expect(requestedPaths, ['/v1/catalog/stats']);
      expect(stats.indexedMusicBrainzRecordings, 12500);
      expect(stats.popularityBackedRecordings, 8200);
      expect(stats.sourceSnapshotCount, 3);
      expect(stats.latestSourceSnapshot, 'mbdump-2026-11-29');
      expect(stats.targetUniqueRecordings, 100000000);
      expect(stats.verifiedGlobalUniqueRecordings, isNull);
      expect(stats.globalCountVerified, isFalse);
      expect(stats.currentIndexStatus, 'partial_bounded_index');
    },
  );

  test('rejects malformed catalogue statistics', () async {
    final dio = Dio();
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          handler.resolve(
            Response<Map<String, dynamic>>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'index_scope': 'bounded_musicbrainz_cc0_metadata_subset',
                'indexed_musicbrainz_recordings': -1,
                'popularity_backed_recordings': 0,
                'source_snapshot_count': 0,
                'latest_source_snapshot': null,
                'target_unique_recordings': 100000000,
                'verified_global_unique_recordings': null,
                'global_count_verified': false,
                'current_index_status': 'empty',
              },
            ),
          );
        },
      ),
    );

    final service = AurelRemoteCatalogService(
      dio: dio,
      baseUrl: 'https://catalog.example.com',
    );
    await expectLater(
      service.stats(),
      throwsA(isA<AurelCatalogIndexException>()),
    );
  });

  test('remote index results are metadata-only and never playable', () {
    final track = Track.fromAurelCatalogIndex({
      'mbid': '12345678-1234-4234-8234-123456789abc',
      'title': 'Video Games',
      'artist_credit': 'Lana Del Rey',
      'length_ms': 281000,
      'isrcs': ['GBUM71111621', 'GBUM71111622'],
      'first_release_date': '2011-10-07',
    });

    expect(track.title, 'Video Games');
    expect(track.artist, 'Lana Del Rey');
    expect(track.recordingMbid, '12345678-1234-4234-8234-123456789abc');
    expect(track.recordingId, 'GBUM71111621');
    expect(track.recordingIsrcs, ['GBUM71111621', 'GBUM71111622']);
    expect(track.canPlay, isFalse);
    expect(track.isMetadataOnly, isTrue);
    expect(track.streamUrl, isEmpty);
    expect(track.downloadUrl, isEmpty);
  });
}

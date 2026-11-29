import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurel/data/catalog/aurel_remote_catalog_service.dart';
import 'package:aurel/data/models/track.dart';

void main() {
  group('AUREL remote catalogue configuration', () {
    test('stays disabled until a server URL is configured', () {
      expect(AurelRemoteCatalogService(baseUrl: '').isConfigured, isFalse);
      expect(AurelRemoteCatalogService(baseUrl: 'not-a-url').isConfigured, isFalse);
    });

    test('accepts HTTPS production endpoints', () {
      expect(
        AurelRemoteCatalogService(baseUrl: 'https://catalog.example.com')
            .isConfigured,
        isTrue,
      );
    });

    test('allows HTTP only for local development hosts', () {
      expect(
        AurelRemoteCatalogService(baseUrl: 'http://localhost:8000')
            .isConfigured,
        isTrue,
      );
      expect(
        AurelRemoteCatalogService(baseUrl: 'http://catalog.example.com')
            .isConfigured,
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

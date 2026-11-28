import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurel/data/catalog/providers/internet_archive_service.dart';

Dio archiveDio({
  required Map<String, dynamic> item,
  required String identifier,
  void Function(String query)? onSearchQuery,
}) {
  final dio = Dio(
    BaseOptions(
      responseType: ResponseType.json,
      headers: const {'Accept': 'application/json'},
    ),
  );

  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        if (options.uri.path.endsWith('/advancedsearch.php')) {
          onSearchQuery?.call(options.queryParameters['q']?.toString() ?? '');
          handler.resolve(
            Response<dynamic>(
              requestOptions: options,
              statusCode: 200,
              data: {
                'response': {
                  'docs': [
                    {'identifier': identifier},
                  ],
                },
              },
            ),
          );
          return;
        }

        handler.resolve(
          Response<dynamic>(
            requestOptions: options,
            statusCode: 200,
            data: item,
          ),
        );
      },
    ),
  );

  return dio;
}

void main() {
  group('InternetArchiveService', () {
    test('searches titles, creators and subjects and preserves attribution',
        () async {
      String? expression;
      final service = InternetArchiveService(
        dio: archiveDio(
          identifier: 'aurel-test-recording',
          onSearchQuery: (value) => expression = value,
          item: {
            'metadata': {
              'mediatype': 'audio',
              'title': 'Midnight Drive',
              'creator': ['Aurel Artist', 'Guest Musician'],
              'album': 'Night Sessions',
              'runtime': '181.5',
              'licenseurl': 'http://creativecommons.org/licenses/by/4.0/',
            },
            'files': [
              {'name': 'private-copy.mp3', 'private': 'true'},
              {'name': 'midnight-drive.mp3', 'source': 'original'},
              {'name': 'metadata.xml', 'source': 'original'},
            ],
          },
        ),
      );

      final tracks = await service.search('Aurel Artist', pageSize: 5);

      expect(expression, contains('title:"Aurel Artist"'));
      expect(expression, contains('creator:"Aurel Artist"'));
      expect(expression, contains('subject:"Aurel Artist"'));
      expect(tracks, hasLength(1));

      final track = tracks.single;
      expect(track.title, 'Midnight Drive');
      expect(track.artist, 'Aurel Artist, Guest Musician');
      expect(
        track.streamUrl,
        'https://archive.org/download/aurel-test-recording/midnight-drive.mp3',
      );
      expect(track.licenseName, 'CC BY 4.0');
      expect(
        track.licenseUrl,
        'https://creativecommons.org/licenses/by/4.0/',
      );
      expect(track.downloadAllowed, isTrue);
      expect(track.durationMs, 181500);
      expect(
        track.sourceUrl,
        'https://archive.org/details/aurel-test-recording',
      );
      expect(track.attribution, contains(track.sourceUrl));
      expect(track.attribution, contains('CC BY 4.0'));
    });

    test('does not expose recordings with non-commercial licenses', () async {
      final service = InternetArchiveService(
        dio: archiveDio(
          identifier: 'aurel-noncommercial-recording',
          item: {
            'metadata': {
              'mediatype': 'audio',
              'title': 'Non-commercial Recording',
              'creator': 'Aurel Artist',
              'licenseurl':
                  'https://creativecommons.org/licenses/by-nc/4.0/',
            },
            'files': [
              {'name': 'recording.mp3'},
            ],
          },
        ),
      );

      final tracks = await service.search('Non-commercial Recording');

      expect(tracks, isEmpty);
    });

    test('does not use private or non-audio files', () async {
      final service = InternetArchiveService(
        dio: archiveDio(
          identifier: 'aurel-private-recording',
          item: {
            'metadata': {
              'mediatype': 'audio',
              'title': 'Private Recording',
              'creator': 'Aurel Artist',
              'licenseurl':
                  'https://creativecommons.org/licenses/by/4.0/',
            },
            'files': [
              {'name': 'private.mp3', 'private': true},
              {'name': 'notes.txt'},
            ],
          },
        ),
      );

      final tracks = await service.search('Private Recording');

      expect(tracks, isEmpty);
    });
  });
}

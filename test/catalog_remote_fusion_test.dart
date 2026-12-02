import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:aurel/data/catalog/aurel_remote_catalog_service.dart';
import 'package:aurel/data/catalog/music_catalog_service.dart';
import 'package:aurel/data/catalog/providers/internet_archive_service.dart';
import 'package:aurel/data/catalog/providers/lastfm_catalog_service.dart';
import 'package:aurel/data/catalog/providers/listenbrainz_catalog_service.dart';
import 'package:aurel/data/catalog/providers/music_brainz_service.dart';
import 'package:aurel/data/catalog/providers/openverse_service.dart';
import 'package:aurel/data/catalog/providers/wikimedia_commons_service.dart';

const recordingMbid = '12345678-1234-4234-8234-123456789abc';
const mediaUrl =
    'https://upload.wikimedia.org/wikipedia/commons/a/a0/Video_Games.ogg';
const sourceUrl =
    'https://commons.wikimedia.org/wiki/File:Video_Games.ogg';
const licenseUrl = 'https://creativecommons.org/licenses/by/4.0/';

Dio dioReturning(Map<String, dynamic> body) {
  final dio = Dio();
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) {
        handler.resolve(
          Response<Map<String, dynamic>>(
            requestOptions: options,
            statusCode: 200,
            data: body,
          ),
        );
      },
    ),
  );
  return dio;
}

Map<String, dynamic> remoteRecording() => {
  'items': [
    {
      'mbid': recordingMbid,
      'title': 'Video Games',
      'artist_credit': 'Lana Del Rey',
      'length_ms': 281000,
      'isrcs': <String>['GBUM71111621'],
      'first_release_date': '2011-10-07',
    },
  ],
  'next_cursor': null,
};

Map<String, dynamic> commonsResponse({required bool includeRecording}) => {
  'query': {
    'pages': includeRecording
        ? [
            {
              'pageid': 42,
              'title': 'File:Video_Games.ogg',
              'imageinfo': [
                {
                  'url': mediaUrl,
                  'descriptionurl': sourceUrl,
                  'mime': 'audio/ogg',
                  'extmetadata': {
                    'LicenseUrl': {'value': licenseUrl},
                    'Artist': {'value': 'Lana Del Rey'},
                    'Length': {'value': '4:41'},
                  },
                },
              ],
            },
          ]
        : <Object>[],
  },
};

MusicCatalogService createCatalog({required bool includeLicensedCopy}) {
  return MusicCatalogService(
    openverse: OpenverseService(dio: dioReturning({'results': <Object>[]})),
    internetArchive: InternetArchiveService(
      dio: dioReturning({'response': {'docs': <Object>[]}}),
    ),
    wikimediaCommons: WikimediaCommonsService(
      dio: dioReturning(
        commonsResponse(includeRecording: includeLicensedCopy),
      ),
    ),
    musicBrainz: MusicBrainzService(
      dio: dioReturning({'recordings': <Object>[]}),
    ),
    lastFm: LastFmCatalogService(apiKey: '', termsApproved: false),
    listenBrainz: ListenBrainzCatalogService(
      dio: dioReturning({'payload': {'recordings': <Object>[]}}),
    ),
    remoteCatalog: AurelRemoteCatalogService(
      dio: dioReturning(remoteRecording()),
      baseUrl: 'https://catalog.example.com',
    ),
  );
}

void main() {
  group('remote catalogue and licensed provider fusion', () {
    test(
      'merges remote metadata with the exact Commons recording without losing rights evidence',
      () async {
        final catalog = createCatalog(includeLicensedCopy: true);

        final page = await catalog.search('Video Games');

        expect(page.tracks, hasLength(1));
        final recording = page.tracks.single;
        expect(recording.providerId, 'wikimedia_commons');
        expect(recording.recordingMbid, recordingMbid);
        expect(recording.recordingId, 'GBUM71111621');
        expect(recording.title, 'Video Games');
        expect(recording.artist, 'Lana Del Rey');
        expect(recording.canPlay, isTrue);
        expect(recording.canDownloadDirectly, isTrue);
        expect(catalog.hasPlayableSource(recording), isTrue);
        expect(catalog.hasDownloadableSource(recording), isTrue);
        expect(recording.streamUrl, mediaUrl);
        expect(recording.downloadUrl, mediaUrl);
        expect(recording.licenseName, 'CC BY 4.0');
        expect(recording.licenseUrl, licenseUrl);
        expect(recording.alternatives, hasLength(1));
        expect(
          recording.alternatives.single.providerId,
          'aurel_catalog_index',
        );
        expect(recording.alternatives.single.isMetadataOnly, isTrue);
        expect(recording.alternatives.single.canPlay, isFalse);
        expect(recording.matchedSources, contains('AUREL Catalogue Index'));
        expect(recording.matchedSources, contains('Open audio collection'));
      },
    );

    test(
      'keeps the remote recording visible as metadata but refuses play and download without a licensed copy',
      () async {
        final catalog = createCatalog(includeLicensedCopy: false);

        final page = await catalog.search('Video Games');

        expect(page.tracks, hasLength(1));
        final recording = page.tracks.single;
        expect(recording.providerId, 'aurel_catalog_index');
        expect(recording.recordingMbid, recordingMbid);
        expect(recording.isMetadataOnly, isTrue);
        expect(recording.canPlay, isFalse);
        expect(recording.canDownloadDirectly, isFalse);
        expect(recording.streamUrl, isEmpty);
        expect(recording.downloadUrl, isEmpty);
        expect(catalog.hasPlayableSource(recording), isFalse);
        expect(catalog.hasDownloadableSource(recording), isFalse);
        await expectLater(
          catalog.prepareTrackForDownload(recording),
          throwsA(isA<CatalogPlaybackException>()),
        );
      },
    );
  });
}

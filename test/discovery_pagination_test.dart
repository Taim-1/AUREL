import 'package:aurel/data/catalog/discovery_pagination.dart';
import 'package:aurel/data/models/track.dart';
import 'package:flutter_test/flutter_test.dart';

Track track({
  required String id,
  String mbid = '',
  bool playable = true,
  bool metadataOnly = false,
  int popularityTier = 2,
}) {
  return Track(
    id: id,
    title: 'Track $id',
    artist: 'AUREL Test Artist',
    providerId: 'internet_archive',
    providerName: 'Internet Archive',
    recordingMbid: mbid,
    streamUrl: playable
        ? 'https://archive.org/download/aurel-test/$id.mp3'
        : '',
    downloadUrl: playable
        ? 'https://archive.org/download/aurel-test/$id.mp3'
        : '',
    sourceUrl: 'https://archive.org/details/aurel-test',
    licenseName: 'CC BY 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
    downloadAllowed: playable,
    isPlayable: playable,
    isMetadataOnly: metadataOnly,
    popularityTier: popularityTier,
  );
}

void main() {
  group('DiscoveryPagination', () {
    late DiscoveryPagination pagination;

    setUp(() {
      pagination = DiscoveryPagination(
        pageSize: 2,
        playableSources: const {'Internet Archive'},
      );
    });

    test('continues across full pages with new recording identities', () {
      expect(
        pagination.hasMore({
          'Internet Archive': [track(id: 'a1'), track(id: 'a2')],
        }, page: 0),
        isTrue,
      );
      expect(
        pagination.hasMore({
          'Internet Archive': [track(id: 'a3'), track(id: 'a4')],
        }, page: 1),
        isTrue,
      );
      expect(
        pagination.hasMore({'Internet Archive': const []}, page: 2),
        isFalse,
      );
    });

    test('stops when the provider repeats an earlier full page', () {
      final firstPage = [track(id: 'a1'), track(id: 'a2')];

      expect(
        pagination.hasMore({'Internet Archive': firstPage}, page: 0),
        isTrue,
      );
      expect(
        pagination.hasMore({'Internet Archive': firstPage}, page: 1),
        isFalse,
      );
      expect(
        pagination.hasMore({'Internet Archive': firstPage}, page: 2),
        isFalse,
      );
    });

    test('does not count the same MBID as a new recording', () {
      expect(
        pagination.hasMore({
          'Internet Archive': [
            track(
              id: 'provider-1',
              mbid: '00000001-0000-4000-8000-000000000001',
            ),
            track(
              id: 'provider-2',
              mbid: '00000002-0000-4000-8000-000000000002',
            ),
          ],
        }, page: 0),
        isTrue,
      );
      expect(
        pagination.hasMore({
          'Internet Archive': [
            track(
              id: 'new-provider-id-1',
              mbid: '00000001-0000-4000-8000-000000000001',
            ),
            track(
              id: 'new-provider-id-2',
              mbid: '00000002-0000-4000-8000-000000000002',
            ),
          ],
        }, page: 1),
        isFalse,
      );
    });

    test('metadata-only, unplayable and unranked entries do not continue', () {
      expect(
        pagination.hasMore({
          'Internet Archive': [
            track(id: 'metadata', playable: false, metadataOnly: true),
            track(id: 'unplayable', playable: false),
          ],
        }, page: 0),
        isFalse,
      );
      expect(
        pagination.hasMore({
          'Internet Archive': [
            track(id: 'unranked-1', popularityTier: 0),
            track(id: 'unranked-2', popularityTier: 0),
          ],
        }, page: 1),
        isFalse,
      );
    });

    test('an underfilled final page ends pagination', () {
      expect(
        pagination.hasMore({
          'Internet Archive': [track(id: 'only-one')],
        }, page: 0),
        isFalse,
      );
    });

    test(
      'metadata providers outside the playable set cannot keep it alive',
      () {
        expect(
          pagination.hasMore({
            'ListenBrainz': [track(id: 'metadata-1'), track(id: 'metadata-2')],
          }, page: 0),
          isFalse,
        );
      },
    );

    test('re-fetching a page does not consume its progress twice', () {
      final firstPage = [track(id: 'a1'), track(id: 'a2')];

      expect(
        pagination.hasMore({'Internet Archive': firstPage}, page: 0),
        isTrue,
      );
      expect(
        pagination.hasMore({'Internet Archive': firstPage}, page: 0),
        isTrue,
      );
      expect(
        pagination.hasMore({
          'Internet Archive': [track(id: 'a3'), track(id: 'a4')],
        }, page: 1),
        isTrue,
      );
    });

    test('reset starts a clean discovery session', () {
      final firstPage = [track(id: 'a1'), track(id: 'a2')];

      expect(
        pagination.hasMore({'Internet Archive': firstPage}, page: 0),
        isTrue,
      );
      expect(
        pagination.hasMore({'Internet Archive': firstPage}, page: 1),
        isFalse,
      );

      pagination.reset();

      expect(
        pagination.hasMore({'Internet Archive': firstPage}, page: 0),
        isTrue,
      );
    });
  });
}

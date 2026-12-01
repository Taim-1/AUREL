import 'package:aurel/data/catalog/catalog_ranking.dart';
import 'package:aurel/data/models/track.dart';
import 'package:flutter_test/flutter_test.dart';

Track track({
  String id = 'track',
  String provider = 'internet_archive',
  bool playable = true,
  bool local = false,
  String stream = 'https://audio.example/track.mp3',
  String isrc = '',
  String artwork = '',
  String album = '',
  int duration = 180000,
  double popularityScore = 0,
  int popularityTier = 0,
  int popularityRank = 0,
  String popularitySource = '',
  String popularityChart = '',
  String popularityScope = '',
}) {
  final eligibleDownloadSource =
      provider == 'internet_archive' || provider == 'wikimedia_commons';
  final audioUrl = stream.isEmpty
      ? ''
      : provider == 'wikimedia_commons'
      ? 'https://upload.wikimedia.org/wikipedia/commons/aurel/$id.ogg'
      : provider == 'internet_archive'
      ? 'https://archive.org/download/aurel-test/$id.mp3'
      : stream;
  final sourceUrl = provider == 'wikimedia_commons'
      ? 'https://commons.wikimedia.org/wiki/File:$id.ogg'
      : provider == 'internet_archive'
      ? 'https://archive.org/details/aurel-test'
      : '';

  return Track(
    id: id,
    title: 'A Song',
    artist: 'An Artist',
    providerId: provider,
    providerName: provider,
    streamUrl: audioUrl,
    downloadUrl: eligibleDownloadSource ? audioUrl : '',
    sourceUrl: sourceUrl,
    licenseName: 'CC BY 4.0',
    licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
    downloadAllowed: eligibleDownloadSource && audioUrl.isNotEmpty,
    isPlayable: playable,
    isDownloaded: local,
    localPath: local
        ? '/data/user/0/com.aurel.aurel/files/AUREL Downloads/$id.mp3'
        : null,
    recordingId: isrc,
    artworkUrl: artwork,
    album: album,
    durationMs: duration,
    popularityScore: popularityScore,
    popularityTier: popularityTier,
    popularityRank: popularityRank,
    popularitySource: popularitySource,
    popularityChart: popularityChart,
    popularityScope: popularityScope,
    isMetadataOnly: !playable,
  );
}

void main() {
  group('CatalogRanking', () {
    test('keeps the agreed playable provider priority order', () {
      const ordered = [
        'internet_archive',
        'wikimedia_commons',
      ];

      for (var index = 0; index < ordered.length - 1; index++) {
        expect(
          CatalogRanking.compare(
            track(provider: ordered[index]),
            track(provider: ordered[index + 1]),
          ),
          lessThan(0),
          reason: '${ordered[index]} must outrank ${ordered[index + 1]}',
        );
      }
    });

    test('AUREL-managed downloads outrank every online playable source', () {
      expect(
        CatalogRanking.compare(
          track(provider: 'internet_archive', local: true),
          track(provider: 'wikimedia_commons'),
        ),
        lessThan(0),
      );
    });

    test('playable audio always outranks metadata-only results', () {
      expect(
        CatalogRanking.compare(
          track(provider: 'internet_archive', playable: true),
          track(provider: 'openverse', playable: false, stream: ''),
        ),
        lessThan(0),
      );
    });

    test('source priority wins before metadata completeness', () {
      final preferred = track(
        provider: 'internet_archive',
        isrc: '',
        artwork: '',
        album: '',
        duration: 0,
      );
      final lowerPriorityButRicher = track(
        provider: 'wikimedia_commons',
        isrc: 'USABC2600001',
        artwork: 'https://img.example/art.jpg',
        album: 'Album',
      );

      expect(
        CatalogRanking.compare(preferred, lowerPriorityButRicher),
        lessThan(0),
      );
    });

    test('quality breaks ties inside the same source priority', () {
      final rich = track(
        provider: 'internet_archive',
        isrc: 'USABC2600001',
        artwork: 'https://img.example/art.jpg',
        album: 'Album',
      );
      final sparse = track(id: 'sparse', provider: 'internet_archive', duration: 0);

      expect(CatalogRanking.compare(rich, sparse), lessThan(0));
    });

    test('metadata-only sources follow their explicit fallback order', () {
      const ordered = [
        'openverse',
        'lastfm',
        'listenbrainz',
        'musicbrainz',
      ];

      for (var index = 0; index < ordered.length - 1; index++) {
        expect(
          CatalogRanking.compare(
            track(provider: ordered[index], playable: false, stream: ''),
            track(provider: ordered[index + 1], playable: false, stream: ''),
          ),
          lessThan(0),
        );
      }
    });

    test(
      'popular chart-matched playable tracks outrank unscored long-tail tracks',
      () {
        final knownHit = track(
          provider: 'wikimedia_commons',
          popularityTier: 2,
          popularityRank: 1,
        );
        final unscoredTrack = track(id: 'long-tail', provider: 'internet_archive');

        expect(
          CatalogRanking.compareForDisplay(knownHit, unscoredTrack),
          lessThan(0),
        );
      },
    );

    test('global chart evidence outranks provider-local popularity', () {
      final globalChart = track(
        provider: 'internet_archive',
        popularityTier: 5,
        popularityRank: 700,
      );
      final providerChart = track(
        provider: 'wikimedia_commons',
        popularityTier: 2,
        popularityRank: 1,
      );
      expect(
        CatalogRanking.compareForDisplay(globalChart, providerChart),
        lessThan(0),
      );
    });

    test('better rank wins inside the same evidence tier', () {
      final rankFive = track(
        provider: 'internet_archive',
        popularityTier: 2,
        popularityRank: 5,
        popularitySource: 'listenbrainz',
        popularityChart: 'popular',
        popularityScope: 'monthly',
      );
      final rankTwenty = track(
        provider: 'internet_archive',
        popularityTier: 2,
        popularityRank: 20,
        popularitySource: 'listenbrainz',
        popularityChart: 'popular',
        popularityScope: 'monthly',
      );
      expect(
        CatalogRanking.compareForDisplay(rankFive, rankTwenty),
        lessThan(0),
      );
    });

    test('playable audio stays ahead of a popular metadata-only match', () {
      final playable = track(provider: 'internet_archive', popularityScore: 0);
      final metadataHit = track(
        provider: 'listenbrainz',
        playable: false,
        stream: '',
        popularityScore: 400,
        popularityTier: 5,
        popularityRank: 1,
      );

      expect(
        CatalogRanking.compareForDisplay(playable, metadataHit),
        lessThan(0),
      );
    });

    test('different charts do not compare their numeric ranks', () {
      final firstOnLastFm = track(
        provider: 'internet_archive',
        popularityTier: 2,
        popularityRank: 1,
        popularitySource: 'lastfm',
        popularityChart: 'trending',
        popularityScope: 'global',
      );
      final secondOnListenBrainz = track(
        provider: 'wikimedia_commons',
        popularityTier: 2,
        popularityRank: 2,
        popularitySource: 'listenbrainz',
        popularityChart: 'popular',
        popularityScope: 'monthly',
      );

      expect(
        CatalogRanking.comparePopularityEvidence(
          firstOnLastFm,
          secondOnListenBrainz,
        ),
        0,
      );
      expect(
        CatalogRanking.compareForDisplay(firstOnLastFm, secondOnListenBrainz),
        lessThan(0),
      );
    });

    test('missing chart provenance never makes ranks comparable', () {
      final unscopedFirst = track(
        provider: 'internet_archive',
        popularityTier: 2,
        popularityRank: 1,
      );
      final unscopedSecond = track(
        provider: 'listenbrainz',
        playable: false,
        stream: '',
        popularityTier: 2,
        popularityRank: 20,
      );

      expect(
        CatalogRanking.comparePopularityEvidence(unscopedFirst, unscopedSecond),
        0,
      );
    });

    test(
      'source priority remains the tie-breaker when popularity is equal',
      () {
        final preferredSource = track(
          provider: 'internet_archive',
          popularityTier: 2,
          popularityRank: 5,
          popularitySource: 'shared',
          popularityChart: 'same-chart',
          popularityScope: 'global',
        );
        final lowerPrioritySource = track(
          provider: 'wikimedia_commons',
          popularityTier: 2,
          popularityRank: 5,
          popularitySource: 'shared',
          popularityChart: 'same-chart',
          popularityScope: 'global',
        );

        expect(
          CatalogRanking.compareForDisplay(
            preferredSource,
            lowerPrioritySource,
          ),
          lessThan(0),
        );
      },
    );
  });
}

import 'package:aurel/data/catalog/local_track_priority.dart';
import 'package:aurel/data/models/track.dart';
import 'package:flutter_test/flutter_test.dart';

Track recording({
  required String id,
  required String providerId,
  required String providerName,
  required String title,
  required String artist,
  String streamUrl = '',
  String downloadUrl = '',
  bool downloadAllowed = false,
  String sourceUrl = '',
  String licenseName = '',
  String licenseUrl = '',
  String recordingId = '',
  String recordingMbid = '',
  String? localPath,
  bool isDownloaded = false,
  bool isPlayable = true,
  bool isMetadataOnly = false,
  int durationMs = 180000,
  List<Track> alternatives = const [],
}) {
  return Track(
    id: id,
    title: title,
    artist: artist,
    providerId: providerId,
    providerName: providerName,
    streamUrl: streamUrl,
    downloadUrl: downloadUrl,
    downloadAllowed: downloadAllowed,
    sourceUrl: sourceUrl,
    licenseName: licenseName,
    licenseUrl: licenseUrl,
    recordingId: recordingId,
    recordingMbid: recordingMbid,
    localPath: localPath,
    isDownloaded: isDownloaded,
    isPlayable: isPlayable,
    isMetadataOnly: isMetadataOnly,
    durationMs: durationMs,
    alternatives: alternatives,
  );
}

void main() {
  group('LocalTrackPriority', () {
    final onlineCommons = recording(
      id: 'commons-21',
      providerId: 'wikimedia_commons',
      providerName: 'Wikimedia Commons',
      title: 'Midnight Avenue',
      artist: 'Aurel Ensemble',
      streamUrl:
          'https://upload.wikimedia.org/wikipedia/commons/a/a0/midnight.ogg',
      downloadUrl:
          'https://upload.wikimedia.org/wikipedia/commons/a/a0/midnight.ogg',
      downloadAllowed: true,
      sourceUrl: 'https://commons.wikimedia.org/wiki/File:Midnight.ogg',
      licenseName: 'CC BY-SA 4.0',
      licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
      recordingId: 'USABC2600001',
    );

    final savedDownload = recording(
      id: 'download-51',
      providerId: 'wikimedia_commons',
      providerName: 'Wikimedia Commons',
      title: 'Midnight Avenue',
      artist: 'Aurel Ensemble',
      streamUrl:
          'https://upload.wikimedia.org/wikipedia/commons/a/a0/midnight.ogg',
      downloadUrl:
          'https://upload.wikimedia.org/wikipedia/commons/a/a0/midnight.ogg',
      downloadAllowed: true,
      sourceUrl: 'https://commons.wikimedia.org/wiki/File:Midnight.ogg',
      licenseName: 'CC BY-SA 4.0',
      licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
      localPath: '/data/user/0/com.aurel.aurel/files/AUREL Downloads/51.mp3',
      isDownloaded: true,
      recordingId: 'USABC2600001',
    );

    test('selects an AUREL download ahead of an online stream', () {
      final selected = LocalTrackPriority.preferLocalCopy(onlineCommons, [
        savedDownload,
      ]);

      expect(selected.id, 'download-51');
      expect(selected.isDownloaded, isTrue);
      expect(selected.isLocal, isTrue);
      expect(selected.canPlay, isTrue);
    });

    test('retains the permitted online recording as a recovery source', () {
      final selected = LocalTrackPriority.preferLocalCopy(onlineCommons, [
        savedDownload,
      ]);

      expect(selected.alternatives, hasLength(1));
      expect(selected.alternatives.single.id, 'commons-21');
      expect(selected.alternatives.single.providerId, 'wikimedia_commons');
      expect(selected.alternatives.single.canPlay, isTrue);
    });

    test('finds a download through an eligible catalogue alternative', () {
      final metadata = recording(
        id: 'spotify-17',
        providerId: 'spotify',
        providerName: 'Spotify',
        title: 'Midnight Avenue',
        artist: 'Aurel Ensemble',
        isPlayable: false,
        isMetadataOnly: true,
        alternatives: [onlineCommons],
      );

      expect(
        LocalTrackPriority.findLocalCopy(metadata, [savedDownload])?.id,
        'download-51',
      );

      final selected = LocalTrackPriority.preferLocalCopy(metadata, [
        savedDownload,
      ]);

      expect(selected.id, 'download-51');
      expect(selected.alternatives.single.id, 'commons-21');
    });

    test('recognizes a saved download only when its file still exists', () {
      final brokenDownload = recording(
        id: 'broken-download',
        providerId: 'jamendo',
        providerName: 'Jamendo',
        title: 'Midnight Avenue',
        artist: 'Aurel Ensemble',
        isDownloaded: true,
        recordingId: 'USABC2600001',
      );

      expect(
        LocalTrackPriority.findLocalCopy(onlineCommons, [brokenDownload]),
        isNull,
      );
      expect(
        LocalTrackPriority.preferLocalCopy(onlineCommons, [brokenDownload]).id,
        'commons-21',
      );
    });

    test('does not import a matching file outside AUREL downloads', () {
      final externalFile = recording(
        id: 'external-file-21',
        providerId: 'jamendo',
        providerName: 'Jamendo',
        title: 'Midnight Avenue',
        artist: 'Aurel Ensemble',
        localPath: '/storage/emulated/0/Music/Midnight Avenue.mp3',
        recordingId: 'USABC2600001',
      );

      expect(
        LocalTrackPriority.findLocalCopy(onlineCommons, [externalFile]),
        isNull,
      );
      expect(
        LocalTrackPriority.preferLocalCopy(onlineCommons, [externalFile]).id,
        'commons-21',
      );
    });

    test('does not match two unrelated recordings with empty IDs', () {
      final onlineWithoutId = recording(
        id: '',
        providerId: 'jamendo',
        providerName: 'Jamendo',
        title: 'First Recording',
        artist: 'Aurel Ensemble',
        streamUrl: 'https://audio.example/first.mp3',
        durationMs: 180000,
      );
      final unrelatedLocal = recording(
        id: '',
        providerId: 'jamendo',
        providerName: 'Jamendo',
        title: 'Different Recording',
        artist: 'Another Artist',
        localPath:
            '/data/user/0/com.aurel.aurel/files/AUREL Downloads/different.mp3',
        isDownloaded: true,
        durationMs: 205000,
      );

      expect(
        LocalTrackPriority.findLocalCopy(onlineWithoutId, [unrelatedLocal]),
        isNull,
      );
    });

    test('keeps only verified downloadable sources in local playback fallbacks', () {
      final onlineWithoutId = recording(
        id: '',
        providerId: 'wikimedia_commons',
        providerName: 'Wikimedia Commons',
        title: 'Quiet Horizon',
        artist: 'Aurel Ensemble',
        streamUrl:
            'https://upload.wikimedia.org/wikipedia/commons/a/a0/quiet-horizon.ogg',
        downloadUrl:
            'https://upload.wikimedia.org/wikipedia/commons/a/a0/quiet-horizon.ogg',
        downloadAllowed: true,
        sourceUrl: 'https://commons.wikimedia.org/wiki/File:quiet-horizon.ogg',
        licenseName: 'CC BY 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
        recordingId: 'USABC2600001',
      );
      final audiusAlternative = recording(
        id: '',
        providerId: 'audius',
        providerName: 'Audius',
        title: 'Quiet Horizon',
        artist: 'Aurel Ensemble',
        streamUrl: 'https://audio.example/audius.mp3',
        recordingMbid: 'recording-no-id-001',
      );
      final soundcloudAlternative = recording(
        id: '',
        providerId: 'soundcloud',
        providerName: 'SoundCloud',
        title: 'Quiet Horizon',
        artist: 'Aurel Ensemble',
        streamUrl: 'https://audio.example/soundcloud.mp3',
        recordingMbid: 'recording-no-id-001',
      );
      final localDownload = recording(
        id: '',
        providerId: 'wikimedia_commons',
        providerName: 'Wikimedia Commons',
        title: 'Quiet Horizon',
        artist: 'Aurel Ensemble',
        streamUrl:
            'https://upload.wikimedia.org/wikipedia/commons/a/a0/quiet-horizon.ogg',
        downloadUrl:
            'https://upload.wikimedia.org/wikipedia/commons/a/a0/quiet-horizon.ogg',
        downloadAllowed: true,
        sourceUrl: 'https://commons.wikimedia.org/wiki/File:quiet-horizon.ogg',
        licenseName: 'CC BY 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
        localPath:
            '/data/user/0/com.aurel.aurel/files/AUREL Downloads/quiet.mp3',
        isDownloaded: true,
        recordingId: 'USABC2600001',
      );

      final selected = LocalTrackPriority.preferLocalCopy(
        onlineWithoutId.copyWith(
          alternatives: [audiusAlternative, soundcloudAlternative],
        ),
        [localDownload],
      );

      expect(selected.isLocal, isTrue);
      expect(selected.alternatives.map((item) => item.providerId).toSet(), {
        'wikimedia_commons',
      });
      expect(selected.alternatives, hasLength(1));
    });

    test('never substitutes a different recording version', () {
      final liveVersion = recording(
        id: 'download-live',
        providerId: 'wikimedia_commons',
        providerName: 'Wikimedia Commons',
        title: 'Midnight Avenue (Live)',
        artist: 'Aurel Ensemble',
        streamUrl:
            'https://upload.wikimedia.org/wikipedia/commons/a/a0/live.ogg',
        downloadUrl:
            'https://upload.wikimedia.org/wikipedia/commons/a/a0/live.ogg',
        downloadAllowed: true,
        sourceUrl: 'https://commons.wikimedia.org/wiki/File:Live.ogg',
        licenseName: 'CC BY 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
        localPath:
            '/data/user/0/com.aurel.aurel/files/AUREL Downloads/live.mp3',
        isDownloaded: true,
      );

      expect(
        LocalTrackPriority.findLocalCopy(onlineCommons, [liveVersion]),
        isNull,
      );
    });

    test('local download metadata fills gaps without changing its identity', () {
      final sparseDownload = recording(
        id: 'download-53',
        providerId: 'wikimedia_commons',
        providerName: 'Wikimedia Commons',
        title: 'Midnight Avenue',
        artist: 'Aurel Ensemble',
        streamUrl:
            'https://upload.wikimedia.org/wikipedia/commons/a/a0/midnight.ogg',
        downloadUrl:
            'https://upload.wikimedia.org/wikipedia/commons/a/a0/midnight.ogg',
        downloadAllowed: true,
        sourceUrl: 'https://commons.wikimedia.org/wiki/File:Midnight.ogg',
        licenseName: 'CC BY-SA 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
        localPath: '/data/user/0/com.aurel.aurel/files/AUREL Downloads/53.mp3',
        isDownloaded: true,
        durationMs: 0,
        recordingId: 'USABC2600001',
      );

      final selected = LocalTrackPriority.preferLocalCopy(onlineCommons, [
        sparseDownload,
      ]);

      expect(selected.id, 'download-53');
      expect(selected.isLocal, isTrue);
      expect(selected.title, 'Midnight Avenue');
      expect(selected.artist, 'Aurel Ensemble');
      expect(selected.durationMs, 180000);
      expect(selected.recordingId, 'USABC2600001');
      expect(selected.matchedSources, contains('Wikimedia Commons'));
    });

    test('keeps ISRCs from both local and online fallback alternatives', () {
      final localAlternative = recording(
        id: 'local-alt-53',
        providerId: 'internet_archive',
        providerName: 'Internet Archive',
        title: 'Midnight Avenue',
        artist: 'Aurel Ensemble',
        streamUrl: 'https://archive.org/download/alt-midnight/midnight.mp3',
        downloadUrl: 'https://archive.org/download/alt-midnight/midnight.mp3',
        downloadAllowed: true,
        sourceUrl: 'https://archive.org/details/alt-midnight',
        licenseName: 'CC BY 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
      ).copyWith(recordingIsrcs: ['USABC2600003']);
      final savedWithAlternative = savedDownload.copyWith(
        recordingIsrcs: ['USABC2600002'],
        alternatives: [localAlternative],
      );
      final onlineWithIsrc = onlineCommons.copyWith(
        recordingIsrcs: ['USABC2600004'],
      );

      final selected = LocalTrackPriority.preferLocalCopy(onlineWithIsrc, [
        savedWithAlternative,
      ]);

      expect(selected.recordingIsrcs, [
        'USABC2600001',
        'USABC2600002',
        'USABC2600003',
        'USABC2600004',
      ]);
      expect(selected.recordingId, 'USABC2600001');
    });

    test('drops unsupported providers from local playback fallbacks', () {
      final audius = recording(
        id: 'audius-21',
        providerId: 'audius',
        providerName: 'Audius',
        title: 'Midnight Avenue',
        artist: 'Aurel Ensemble',
        streamUrl: 'https://audio.example/audius-21.mp3',
        recordingId: 'USABC2600001',
      );
      final soundcloud = recording(
        id: 'soundcloud-21',
        providerId: 'soundcloud',
        providerName: 'SoundCloud',
        title: 'Midnight Avenue',
        artist: 'Aurel Ensemble',
        streamUrl: 'https://audio.example/soundcloud-21.mp3',
        recordingId: 'USABC2600001',
      );
      final selected = LocalTrackPriority.preferLocalCopy(
        onlineCommons.copyWith(alternatives: [soundcloud, audius]),
        [savedDownload],
      );

      expect(selected.alternatives.map((track) => track.providerId).toList(), [
        'wikimedia_commons',
      ]);
    });
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:aurel/data/models/track.dart';
import 'package:aurel/data/services/cloud_track_codec.dart';

Track cloudTrack({
  String id = 'commons-42',
  String provider = 'wikimedia_commons',
  String streamUrl =
      'https://upload.wikimedia.org/wikipedia/commons/a/a0/audio.ogg',
  String downloadUrl =
      'https://upload.wikimedia.org/wikipedia/commons/a/a0/audio.ogg',
  bool playable = true,
  bool downloaded = false,
  String? localPath = '/private/local/audio.mp3',
  List<Track> alternatives = const [],
  String title = 'Cloud track',
  String artworkUrl = '',
  String sourceUrl = 'https://commons.wikimedia.org/wiki/File:Audio.ogg',
  String licenseName = 'CC BY-SA 4.0',
  String licenseUrl = 'https://creativecommons.org/licenses/by-sa/4.0/',
}) => Track(
  id: id,
  title: title,
  artist: 'AUREL Artist',
  artworkUrl: artworkUrl,
  sourceUrl: sourceUrl,
  providerId: provider,
  providerName: provider,
  streamUrl: streamUrl,
  downloadUrl: downloadUrl,
  downloadAllowed: true,
  licenseName: licenseName,
  licenseUrl: licenseUrl,
  isDownloaded: downloaded,
  localPath: localPath,
  isPlayable: playable,
  alternatives: alternatives,
  playbackHeaders: const {'Authorization': 'secret-token'},
);

void main() {
  group('CloudTrackCodec', () {
    test(
      'persists only verified public download rights and strips local files',
      () {
        final track = cloudTrack();
        final json = CloudTrackCodec.toCloudJson(track);

        expect(json['streamUrl'], track.streamUrl);
        expect(json['downloadUrl'], track.downloadUrl);
        expect(json['downloadAllowed'], isTrue);
        expect(json['isDownloaded'], isFalse);
        expect(json['localPath'], isNull);
        expect(json['alternatives'], isEmpty);
        expect(json.containsKey('playbackHeaders'), isFalse);
      },
    );

    test('never persists authorization-bound provider stream URLs', () {
      final soundCloud = cloudTrack(
        id: 'soundcloud-42',
        provider: 'soundcloud',
        streamUrl: 'https://api.soundcloud.com/tracks/42/stream',
      );
      final signed = cloudTrack(
        streamUrl:
            'https://cdn.example.com/audio.mp3?X-Amz-Credential=private&X-Amz-Algorithm=AWS4-HMAC-SHA256',
      );

      expect(CloudTrackCodec.toCloudJson(soundCloud)['streamUrl'], isEmpty);
      expect(CloudTrackCodec.toCloudJson(signed)['streamUrl'], isEmpty);
    });

    test('removes legacy Audius and SoundCloud audio URLs from cloud sync', () {
      final audius = cloudTrack(
        id: 'audius-legacy',
        provider: 'audius',
        streamUrl:
            'https://discoveryprovider.audius.co/v1/tracks/legacy/stream',
        downloadUrl: 'https://audius.co/legacy/download',
      );
      final soundCloud = cloudTrack(
        id: 'soundcloud-legacy',
        provider: 'soundcloud',
        streamUrl: 'https://api.soundcloud.com/tracks/legacy/stream',
        downloadUrl: 'https://api.soundcloud.com/tracks/legacy/download',
      );

      for (final legacy in [audius, soundCloud]) {
        final json = CloudTrackCodec.toCloudJson(legacy);
        final restored = CloudTrackCodec.fromCloudJson(json);

        expect(json['streamUrl'], isEmpty);
        expect(json['downloadUrl'], isEmpty);
        expect(json['downloadAllowed'], isFalse);
        expect(json['isPlayable'], isFalse);
        expect(restored.canPlay, isFalse);
        expect(restored.canDownloadDirectly, isFalse);
      }
    });

    test(
      'does not persist metadata-only or insecure playback and never uploads local files',
      () {
        final metadata = cloudTrack(playable: false);
        final insecure = cloudTrack(streamUrl: 'http://example.com/audio.mp3');
        final local = cloudTrack(downloaded: true);

        final metadataJson = CloudTrackCodec.toCloudJson(metadata);
        final insecureJson = CloudTrackCodec.toCloudJson(insecure);
        final localJson = CloudTrackCodec.toCloudJson(local);

        expect(metadataJson['streamUrl'], isEmpty);
        expect(metadataJson['isPlayable'], isFalse);
        expect(insecureJson['streamUrl'], isEmpty);
        expect(insecureJson['isPlayable'], isFalse);
        expect(localJson['localPath'], isNull);
        expect(localJson['isDownloaded'], isFalse);
        expect(localJson['streamUrl'], local.streamUrl);
        expect(localJson['downloadAllowed'], isTrue);
      },
    );

    test('strips signed artwork and source URLs from cloud data', () {
      final track = cloudTrack(
        artworkUrl: 'https://cdn.example.com/art.jpg?token=temporary-art-token',
        sourceUrl:
            'https://catalog.example.com/track/42?expires=123&signature=temporary',
      );
      final json = CloudTrackCodec.toCloudJson(track);

      expect(json['artworkUrl'], isEmpty);
      expect(json['sourceUrl'], isEmpty);
    });

    test(
      'rejects signed cloud artwork and source links from known URL schemes',
      () {
        final track = cloudTrack(
          artworkUrl:
              'https://cdn.example.com/art.jpg?X-Goog-Algorithm=GOOG4-RSA-SHA256',
          sourceUrl:
              'https://catalog.example.com/track/42?GoogleAccessId=private&Signature=temporary',
        );
        final json = CloudTrackCodec.toCloudJson(track);

        expect(json['artworkUrl'], isEmpty);
        expect(json['sourceUrl'], isEmpty);
      },
    );

    test(
      'restores legacy downloaded records without reintroducing local audio',
      () {
        final legacy = cloudTrack(
          id: 'jamendo-legacy-download',
          provider: 'jamendo',
          downloaded: true,
          localPath:
              '/data/user/0/com.aurel.aurel/files/AUREL Downloads/old.mp3',
          streamUrl: 'https://api.jamendo.com/v3.0/tracks/legacy.mp3',
        );

        final restored = CloudTrackCodec.fromCloudJson(legacy.toJson());

        expect(restored.isDownloaded, isFalse);
        expect(restored.localPath, isNull);
        expect(restored.downloadUrl, isEmpty);
        expect(restored.downloadAllowed, isFalse);
        expect(restored.streamUrl, isEmpty);
        expect(restored.canPlay, isFalse);
      },
    );

    test('restores a standard online favourite without a stale local path', () {
      final legacy = cloudTrack(
        id: 'commons-legacy-favorite',
        localPath:
            '/data/user/0/com.aurel.aurel/files/AUREL Downloads/missing.mp3',
      );

      final restored = CloudTrackCodec.fromCloudJson(legacy.toJson());

      expect(restored.isDownloaded, isFalse);
      expect(restored.localPath, isNull);
      expect(restored.canPlay, isTrue);
      expect(restored.streamUrl, legacy.streamUrl);
    });

    test(
      'history is newest-first, bounded by count and Firestore document bytes',
      () {
        final tracks = List<Track>.generate(
          CloudTrackCodec.maxRecentTracks + 10,
          (index) => cloudTrack(id: 'commons-$index', title: 'Track $index'),
        );

        final encoded = CloudTrackCodec.encodeRecentHistory(tracks);

        expect(encoded, hasLength(CloudTrackCodec.maxRecentTracks));
        expect(encoded.first['id'], 'commons-0');
        expect(
          utf8.encode(jsonEncode(encoded)).length,
          lessThanOrEqualTo(CloudTrackCodec.maxHistoryDocumentBytes),
        );
      },
    );

    test(
      'drops oldest history entries when metadata would exceed the safe size',
      () {
        final tracks = List<Track>.generate(
          100,
          (index) => cloudTrack(
            id: 'commons-$index',
            title: List<String>.filled(8000, 'X').join(),
          ),
        );

        final encoded = CloudTrackCodec.encodeRecentHistory(tracks);

        expect(encoded.length, lessThan(100));
        expect(
          utf8.encode(jsonEncode(encoded)).length,
          lessThanOrEqualTo(CloudTrackCodec.maxHistoryDocumentBytes),
        );
      },
    );
  });
}

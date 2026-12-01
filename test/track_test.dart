import 'package:aurel/data/models/track.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Track.fromLibraryJson legacy streaming migration', () {
    test('never restores removed AUREL downloads as playable streams', () {
      const legacy = {
        'id': 'old-download',
        'title': 'Legacy audio',
        'artist': 'AUREL Artist',
        'providerId': 'jamendo',
        'streamUrl': 'https://api.jamendo.com/v3.0/tracks/legacy.mp3',
        'downloadUrl':
            'https://api.jamendo.com/v3.0/tracks/legacy-download.mp3',
        'downloadAllowed': true,
        'isDownloaded': true,
        'localPath':
            '/data/user/0/com.aurel.aurel/files/AUREL Downloads/legacy.mp3',
      };

      final restored = Track.fromLibraryJson(legacy);

      expect(restored.isDownloaded, isFalse);
      expect(restored.localPath, isNull);
      expect(restored.streamUrl, isEmpty);
      expect(restored.downloadUrl, isEmpty);
      expect(restored.downloadAllowed, isFalse);
      expect(restored.canPlay, isFalse);
    });

    test(
      'keeps a normal online favorite streamable while removing stale paths',
      () {
        final restored = Track.fromLibraryJson({
          'id': 'online-favorite',
          'title': 'Online favorite',
          'artist': 'AUREL Artist',
          'providerId': 'wikimedia_commons',
          'streamUrl':
              'https://upload.wikimedia.org/wikipedia/commons/a/a0/audio.ogg',
          'downloadUrl':
              'https://upload.wikimedia.org/wikipedia/commons/a/a0/audio.ogg',
          'downloadAllowed': true,
          'sourceUrl': 'https://commons.wikimedia.org/wiki/File:Audio.ogg',
          'licenseName': 'CC BY-SA 4.0',
          'licenseUrl': 'https://creativecommons.org/licenses/by-sa/4.0/',
          'isDownloaded': false,
          'localPath':
              '/data/user/0/com.aurel.aurel/files/AUREL Downloads/missing.mp3',
        });

        expect(restored.isDownloaded, isFalse);
        expect(restored.localPath, isNull);
        expect(
          restored.streamUrl,
          'https://upload.wikimedia.org/wikipedia/commons/a/a0/audio.ogg',
        );
        expect(restored.canPlay, isTrue);
      },
    );
  });

  group('Track.fromJamendo', () {
    test(
      'keeps Jamendo stream-only results out of the playable library',
      () {
        final track = Track.fromJamendo({
          'id': 'track-1',
          'name': 'Golden Hour',
          'artist_name': 'Aurel Artist',
          'album_name': 'First Light',
          'audio': 'https://example.com/audio.mp3',
          'audiodownload': 'https://example.com/download.mp3',
          'audiodownload_allowed': true,
          'license_ccurl': 'https://creativecommons.org/licenses/by/4.0/',
          'duration': 205,
          'image': 'https://example.com/art.jpg',
          'isrc': 'USABC2600001',
        });

        expect(track.id, 'track-1');
        expect(track.title, 'Golden Hour');
        expect(track.artist, 'Aurel Artist');
        expect(track.album, 'First Light');
        expect(track.durationMs, 205000);
        expect(track.artworkUrl, 'https://example.com/art.jpg');
        expect(track.downloadAllowed, isFalse);
        expect(track.downloadUrl, isEmpty);
        expect(track.canDownloadDirectly, isFalse);
        expect(track.licenseUrl, contains('creativecommons.org'));
        expect(track.recordingId, 'USABC2600001');
        expect(track.providerId, 'jamendo');
        expect(track.canPlay, isFalse);
      },
    );

    test('rejects non-HTTPS audio URLs as playable streams', () {
      final track = Track.fromJamendo({
        'id': 'track-insecure',
        'name': 'Insecure Stream',
        'audio': 'http://example.com/audio.mp3',
      });

      expect(track.isPlayable, isFalse);
      expect(track.canPlay, isFalse);
    });

    test('does not allow a download when the artist has disabled it', () {
      final track = Track.fromJamendo({
        'id': 'track-2',
        'name': 'No Download',
        'audio': 'https://example.com/audio.mp3',
        'audiodownload': '',
        'audiodownload_allowed': false,
      });

      expect(track.downloadAllowed, isFalse);
      expect(track.downloadUrl, isEmpty);
    });

    test('does not infer download permission from a URL alone', () {
      final track = Track.fromJamendo({
        'id': 'track-3',
        'name': 'Unknown Permission',
        'audio': 'https://example.com/audio.mp3',
        'audiodownload': 'https://example.com/download.mp3',
      });

      expect(track.downloadAllowed, isFalse);
      expect(track.downloadUrl, isEmpty);
    });
  });

  group('Multi-source capability parsing', () {
    test('Spotify results are metadata-only, never fake in-app streams', () {
      final track = Track.fromSpotify({
        'id': 'spotify-id',
        'name': 'Midnight City',
        'duration_ms': 240000,
        'artists': [
          {'name': 'M83'},
        ],
        'album': {
          'name': 'Hurry Up, We Are Dreaming',
          'images': [
            {'url': 'https://example.com/cover.jpg'},
          ],
        },
        'external_ids': {'isrc': 'USABC2600002'},
        'external_urls': {
          'spotify': 'https://open.spotify.com/track/spotify-id',
        },
      });

      expect(track.providerId, 'spotify');
      expect(track.title, 'Midnight City');
      expect(track.artist, 'M83');
      expect(track.recordingId, 'USABC2600002');
      expect(track.canPlay, isFalse);
      expect(track.isMetadataOnly, isTrue);
      expect(track.streamUrl, isEmpty);
      expect(track.downloadAllowed, isFalse);
    });

    test('Apple Music results are metadata-only', () {
      final track = Track.fromAppleMusic({
        'id': 'apple-id',
        'attributes': {
          'name': 'Blue',
          'artistName': 'Joni Mitchell',
          'albumName': 'Blue',
          'durationInMillis': 230000,
          'isrc': 'USABC2600003',
          'url': 'https://music.apple.com/us/album/blue/1',
          'artwork': {'url': 'https://example.com/{w}x{h}bb.jpg'},
        },
      });

      expect(track.providerId, 'apple_music');
      expect(track.canPlay, isFalse);
      expect(track.isMetadataOnly, isTrue);
      expect(track.artworkUrl, 'https://example.com/600x600bb.jpg');
    });

    test('Audius honours streamable and downloadable flags separately', () {
      final playable = Track.fromAudius({
        'id': 'audius-id',
        'title': 'Indigo',
        'duration': 180,
        'is_streamable': true,
        'is_downloadable': false,
        'permalink': 'https://audius.co/artist/indigo',
        'user': {'name': 'Artist'},
      });
      final blocked = Track.fromAudius({
        'id': 'audius-blocked',
        'title': 'Unavailable',
        'is_streamable': false,
        'is_downloadable': true,
        'permalink': 'https://audius.co/artist/unavailable',
        'user': {'name': 'Artist'},
      });

      expect(playable.canPlay, isFalse);
      expect(playable.downloadAllowed, isFalse);
      expect(playable.canDownloadDirectly, isFalse);
      expect(blocked.canPlay, isFalse);
      expect(blocked.downloadAllowed, isFalse);
      expect(blocked.canDownloadDirectly, isFalse);
      expect(blocked.streamUrl, isEmpty);
      expect(playable.isMetadataOnly, isTrue);
      expect(blocked.isMetadataOnly, isTrue);
    });

    test(
      'SoundCloud rejects blocked items and needs explicit download flag',
      () {
        final blocked = Track.fromSoundCloud({
          'id': 100,
          'title': 'Blocked',
          'access': 'blocked',
          'streamable': true,
          'downloadable': true,
          'download_url': 'https://example.com/download',
          'user': {'username': 'Artist'},
        });
        final playable = Track.fromSoundCloud({
          'id': 101,
          'title': 'Playable',
          'access': 'playable',
          'streamable': true,
          'downloadable': false,
          'user': {'username': 'Artist'},
        });

        expect(blocked.canPlay, isFalse);
        expect(blocked.downloadAllowed, isFalse);
        expect(blocked.downloadUrl, isEmpty);
        expect(playable.canPlay, isFalse);
        expect(playable.downloadAllowed, isFalse);
        expect(playable.downloadUrl, isEmpty);
      },
    );

    test(
      'Openverse licence metadata is not accepted as independent rights verification',
      () {
        final by = Track.fromOpenverse({
          'id': 'open-by',
          'title': 'Open Piece',
          'creator': 'Composer',
          'url': 'https://example.com/open.mp3',
          'filetype': 'mp3',
          'license': 'by',
          'license_url': 'https://creativecommons.org/licenses/by/4.0/',
          'foreign_landing_url': 'https://example.com/open-piece',
          'attribution': 'Open Piece by Composer',
          'category': 'music',
        });
        final nc = Track.fromOpenverse({
          'id': 'open-nc',
          'title': 'Non-commercial Piece',
          'url': 'https://example.com/nc.mp3',
          'filetype': 'mp3',
          'license': 'by-nc',
          'license_url': 'https://creativecommons.org/licenses/by-nc/4.0/',
          'category': 'music',
        });

        expect(by.canPlay, isFalse);
        expect(by.isMetadataOnly, isTrue);
        expect(by.streamUrl, isEmpty);
        expect(by.downloadUrl, isEmpty);
        expect(by.downloadAllowed, isFalse);
        expect(by.licenseName, 'by');
        expect(by.attribution, contains('Composer'));
        expect(nc.canPlay, isFalse);
        expect(nc.streamUrl, isEmpty);
        expect(nc.downloadAllowed, isFalse);
      },
    );

    test('Openverse rejects a forged Creative Commons license URL', () {
      final forged = Track.fromOpenverse({
        'id': 'forged-license',
        'title': 'Unverified license',
        'url': 'https://example.com/audio.mp3',
        'filetype': 'mp3',
        'license': 'by',
        'license_url':
            'https://attacker.example/creativecommons.org/licenses/by/4.0/',
        'category': 'music',
      });

      expect(forged.canPlay, isFalse);
      expect(forged.streamUrl, isEmpty);
      expect(forged.downloadAllowed, isFalse);
    });

    test('Openverse rejects landing pages and unknown media file types', () {
      final landingPage = Track.fromOpenverse({
        'id': 'landing-page',
        'title': 'Not a direct file',
        'url': 'https://example.com/listen',
        'filetype': 'html',
        'license': 'by',
        'license_url': 'https://creativecommons.org/licenses/by/4.0/',
        'category': 'music',
      });
      final insecureUrl = Track.fromOpenverse({
        'id': 'insecure-url',
        'url': 'http://example.com/audio.mp3',
        'filetype': 'mp3',
        'license': 'by',
        'license_url': 'https://creativecommons.org/licenses/by/4.0/',
        'category': 'music',
      });
      final missingIdentity = Track.fromOpenverse({
        'url': 'https://example.com/audio.mp3',
        'filetype': 'mp3',
        'license': 'by',
        'license_url': 'https://creativecommons.org/licenses/by/4.0/',
        'category': 'music',
      });

      expect(landingPage.canPlay, isFalse);
      expect(landingPage.downloadAllowed, isFalse);
      expect(insecureUrl.canPlay, isFalse);
      expect(missingIdentity.canPlay, isFalse);
    });
  });

  group('Track persistence and provider identity', () {
    test('does not serialize ephemeral provider authorization headers', () {
      const original = Track(
        id: 'soundcloud-42',
        title: 'Authorized',
        artist: 'Artist',
        providerId: 'soundcloud',
        providerName: 'SoundCloud',
        streamUrl: 'https://api.soundcloud.com/tracks/42/stream',
        playbackHeaders: {'Authorization': 'OAuth private-temporary-token'},
      );

      final json = original.toJson();
      final restored = Track.fromJson(json);

      expect(json.containsKey('playbackHeaders'), isFalse);
      expect(json.toString(), isNot(contains('private-temporary-token')));
      expect(restored.playbackHeaders, isEmpty);
    });

    test(
      'keeps provider attribution but strips local file identity from normal restore',
      () {
        const original = Track(
          id: 'openverse-1',
          title: 'Open Piece',
          artist: 'Composer',
          providerId: 'openverse',
          providerName: 'Openverse',
          licenseName: 'CC BY',
          licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
          attribution: 'Open Piece by Composer',
          matchedSources: ['Openverse', 'Jamendo'],
          streamUrl: 'https://example.com/audio.mp3',
        );

        final copied = original.copyWith(
          localPath: '/music/open-piece.mp3',
          isDownloaded: true,
        );
        final restored = Track.fromJson(copied.toJson());

        expect(restored.providerId, 'openverse');
        expect(restored.licenseName, 'CC BY');
        expect(restored.attribution, 'Open Piece by Composer');
        expect(restored.matchedSources, ['Openverse', 'Jamendo']);
        expect(restored.isDownloaded, isFalse);
        expect(restored.localPath, isNull);
        expect(restored.playbackUri, 'https://example.com/audio.mp3');
      },
    );

    test('keeps the downloaded file path when serialised and restored', () {
      const original = Track(
        id: 'track-4',
        title: 'Offline Track',
        artist: 'Aurel Artist',
        streamUrl: 'https://archive.org/download/aurel-test/song.mp3',
        downloadUrl: 'https://archive.org/download/aurel-test/song.mp3',
        downloadAllowed: true,
        isDownloaded: true,
        localPath:
            '/data/user/0/com.aurel.aurel/files/AUREL Downloads/song.mp3',
        providerId: 'internet_archive',
        providerName: 'Internet Archive',
        sourceUrl: 'https://archive.org/details/aurel-test',
        licenseName: 'CC BY 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
      );

      final restored = Track.fromDownloadedJson(original.toJson());

      expect(restored.isDownloaded, isTrue);
      expect(restored.localPath, original.localPath);
      expect(restored.playbackUri, startsWith('file:'));
    });
    group('Expanded catalogue metadata', () {
      test('preserves exact MusicBrainz artist-credit join phrases', () {
        final track = Track.fromMusicBrainz({
          'id': 'recording-joinphrase',
          'title': 'A Song',
          'artist-credit': [
            {'name': 'Lana Del Rey', 'joinphrase': ' & '},
            {'name': 'Featured Artist', 'joinphrase': ''},
          ],
        });

        expect(track.artist, 'Lana Del Rey & Featured Artist');
      });

      test('normalizes recording metadata and preserves ISRC', () {
        final track = Track.fromMusicBrainz({
          'id': 'recording-123',
          'title': 'A Song',
          'length': 213000,
          'isrcs': ['USABC2600001'],
          'artist-credit': [
            {
              'name': 'Aurel Artist',
              'artist': {'name': 'Aurel Artist'},
              'joinphrase': '',
            },
          ],
        });

        expect(track.id, 'musicbrainz-recording-123');
        expect(track.title, 'A Song');
        expect(track.artist, 'Aurel Artist');
        expect(track.recordingId, 'USABC2600001');
        expect(track.recordingIsrcs, ['USABC2600001']);
        expect(track.durationMs, 213000);
        expect(track.canPlay, isFalse);
        expect(track.isMetadataOnly, isTrue);
      });

      test('preserves every ISRC returned by MusicBrainz', () {
        final track = Track.fromMusicBrainz({
          'id': '13dd61c7-ce73-4e97-9f0c-9f0e53144411',
          'title': 'A Song',
          'isrcs': ['USABC2600001', 'USABC2600002', 'USABC2600003'],
          'artist-credit': [
            {'name': 'Aurel Artist', 'joinphrase': ''},
          ],
        });

        expect(track.recordingId, 'USABC2600001');
        expect(track.recordingIsrcs, [
          'USABC2600001',
          'USABC2600002',
          'USABC2600003',
        ]);
      });

      test(
        'round-trips the full ISRC set and migrates legacy single ISRCs',
        () {
          const original = Track(
            id: 'aurel-track',
            title: 'A Song',
            artist: 'Aurel Artist',
            recordingId: 'USABC2600001',
            recordingIsrcs: ['USABC2600001', 'USABC2600002'],
          );

          final restored = Track.fromJson(original.toJson());
          final legacy = Track.fromJson({
            'id': 'legacy-track',
            'title': 'Old Song',
            'artist': 'Aurel Artist',
            'recordingId': 'USABC2600003',
          });

          expect(restored.recordingIsrcs, original.recordingIsrcs);
          expect(legacy.recordingIsrcs, ['USABC2600003']);
        },
      );

      test('imports ListenBrainz popularity as metadata-only evidence', () {
        final track = Track.fromAurelCatalogIndex({
          'mbid': '52345678-1234-4234-8234-123456789abc',
          'title': 'Popular song',
          'artist_credit': 'AUREL Artist',
          'isrcs': ['USABC2600005'],
          'popularity_listen_count': 8200,
          'popularity_window': '90d',
          'popularity_source': 'listenbrainz',
          'popularity_scope': 'ListenBrainz public community',
        }, popularityRank: 4);

        expect(track.popularityTier, 5);
        expect(track.popularityRank, 4);
        expect(track.popularitySource, 'listenbrainz');
        expect(track.popularityChart, 'ListenBrainz 90d public listens');
        expect(track.popularityScope, 'ListenBrainz public community');
        expect(track.popularityScore, 8200);
        expect(track.canPlay, isFalse);
        expect(track.isMetadataOnly, isTrue);
      });

      test('rejects malformed MBIDs from the remote catalogue index', () {
        final track = Track.fromAurelCatalogIndex({
          'mbid': 'not-a-valid-mbid',
          'title': 'Unverified recording',
          'artist_credit': 'AUREL Artist',
        });

        expect(track.recordingMbid, isEmpty);
        expect(track.sourceUrl, isEmpty);
        expect(track.canPlay, isFalse);
        expect(track.isMetadataOnly, isTrue);
      });

      test('marks openly licensed audio as playable and downloadable', () {
        final track = Track.fromWikimediaCommons(
          pageId: '98765',
          title: 'Open Piano',
          artist: 'Aurel Composer',
          mediaUrl: 'https://upload.wikimedia.org/wikipedia/commons/a/a0/open-piano.ogg',
          sourceUrl: 'https://commons.wikimedia.org/wiki/File:open-piano.ogg',
          licenseName: 'CC BY-SA',
          licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
          attribution: 'Open Piano by Aurel Composer',
          durationMs: 120000,
        );

        expect(track.canPlay, isTrue);
        expect(track.downloadAllowed, isTrue);
        expect(track.providerId, 'wikimedia_commons');
        expect(track.licenseName, 'CC BY-SA');
        expect(track.attribution, contains('Aurel Composer'));
      });
    });
  });

  group('Playable capability safeguards', () {
    test('preview-only recordings are not playable', () {
      const preview = Track(
        id: 'preview',
        title: 'Preview',
        artist: 'Artist',
        streamUrl: 'https://example.com/preview.mp3',
        isPreviewOnly: true,
      );

      expect(preview.canPlay, isFalse);
    });

    test('rejects insecure remote playback URLs', () {
      const insecure = Track(
        id: 'insecure',
        title: 'Insecure stream',
        artist: 'Artist',
        streamUrl: 'http://example.com/audio.mp3',
      );

      expect(insecure.canPlay, isFalse);
    });

    test('metadata-only recordings are not playable even with a URL', () {
      const metadata = Track(
        id: 'metadata',
        title: 'Metadata',
        artist: 'Artist',
        streamUrl: 'https://example.com/metadata.mp3',
        isMetadataOnly: true,
      );

      expect(metadata.canPlay, isFalse);
    });
  });

  group('Local playback eligibility', () {
    test('does not treat a downloaded record without a file as playable', () {
      const track = Track(
        id: 'broken-download',
        title: 'Missing file',
        artist: 'Artist',
        streamUrl: 'https://example.com/stream.mp3',
        isDownloaded: true,
      );

      expect(track.isLocal, isFalse);
      expect(track.canPlay, isFalse);
    });

    test('rejects legacy tracks imported from Android MediaStore', () {
      expect(
        () => Track.fromJson({
          'id': 'device-42',
          'title': 'Old imported song',
          'artist': 'Phone library',
          'providerId': 'device',
          'providerName': 'On device',
          'isDeviceTrack': true,
          'localPath': 'content://media/external/audio/media/42',
        }),
        throwsFormatException,
      );
    });

    test(
      'skips legacy device alternatives while restoring an online recording',
      () {
        final track = Track.fromJson({
          'id': 'jamendo-42',
          'title': 'AUREL recording',
          'artist': 'AUREL artist',
          'providerId': 'jamendo',
          'streamUrl': 'https://audio.example/track.mp3',
          'alternatives': [
            {
              'id': 'device-42',
              'title': 'Old imported song',
              'artist': 'Phone library',
              'providerId': 'device',
              'isDeviceTrack': true,
              'localPath': 'content://media/external/audio/media/42',
            },
          ],
        });

        expect(track.id, 'jamendo-42');
        expect(track.alternatives, isEmpty);
        expect(track.canPlay, isFalse);
      },
    );

    test('only an AUREL-managed download becomes a local playable track', () {
      const downloaded = Track(
        id: 'saved-track',
        title: 'Saved',
        artist: 'Artist',
        providerId: 'wikimedia_commons',
        streamUrl: 'https://upload.wikimedia.org/wikipedia/commons/a/a0/saved.ogg',
        downloadUrl: 'https://upload.wikimedia.org/wikipedia/commons/a/a0/saved.ogg',
        downloadAllowed: true,
        sourceUrl: 'https://commons.wikimedia.org/wiki/File:Saved.ogg',
        licenseName: 'CC BY-SA 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
        isDownloaded: true,
        localPath: '/data/user/0/com.aurel.aurel/files/saved.mp3',
      );
      const externalFile = Track(
        id: 'external-file',
        title: 'Not downloaded in AUREL',
        artist: 'Artist',
        localPath: '/storage/emulated/0/Music/external.mp3',
      );

      expect(downloaded.isLocal, isTrue);
      expect(downloaded.canPlay, isTrue);
      expect(externalFile.isLocal, isFalse);
      expect(externalFile.canPlay, isFalse);
    });
  });

  group('AUREL download persistence', () {
    test('ordinary library records never restore a local file path', () {
      final restored = Track.fromJson({
        'id': 'ordinary-favorite',
        'title': 'AUREL Song',
        'artist': 'AUREL Artist',
        'providerId': 'jamendo',
        'streamUrl': 'https://audio.example/song.mp3',
        'isDownloaded': true,
        'localPath':
            '/data/user/0/com.aurel.aurel/files/AUREL Downloads/song.mp3',
      });

      expect(restored.isDownloaded, isFalse);
      expect(restored.localPath, isNull);
      expect(restored.isLocal, isFalse);
      expect(restored.playbackUri, 'https://audio.example/song.mp3');
    });

    test(
      'only the dedicated downloads parser restores a candidate local path',
      () {
        final restored = Track.fromDownloadedJson({
          'id': 'saved-download',
          'title': 'AUREL Song',
          'artist': 'AUREL Artist',
          'providerId': 'wikimedia_commons',
          'streamUrl': 'https://upload.wikimedia.org/wikipedia/commons/a/a0/song.ogg',
          'downloadUrl': 'https://upload.wikimedia.org/wikipedia/commons/a/a0/song.ogg',
          'downloadAllowed': true,
          'sourceUrl': 'https://commons.wikimedia.org/wiki/File:Song.ogg',
          'licenseName': 'CC BY 4.0',
          'licenseUrl': 'https://creativecommons.org/licenses/by/4.0/',
          'isDownloaded': true,
          'localPath':
              '/data/user/0/com.aurel.aurel/files/AUREL Downloads/song.ogg',
        });

        expect(restored.isDownloaded, isTrue);
        expect(restored.isLocal, isTrue);
        expect(restored.localPath, endsWith('AUREL Downloads/song.ogg'));
        expect(restored.playbackUri, startsWith('file:'));
        expect(restored.canPlay, isTrue);
      },
    );

    test(
      'the dedicated downloads parser rejects items without offline rights', () {
        expect(
          () => Track.fromDownloadedJson({
            'id': 'unlicensed-download',
            'title': 'Unlicensed song',
            'artist': 'Unknown',
            'providerId': 'jamendo',
            'downloadUrl': 'https://example.com/song.mp3',
            'downloadAllowed': true,
            'isDownloaded': true,
            'localPath':
                '/data/user/0/com.aurel.aurel/files/AUREL Downloads/song.mp3',
          }),
          throwsFormatException,
        );
      },
    );

    test(
      'the dedicated downloads parser rejects entries without AUREL download status',
      () {
        expect(
          () => Track.fromDownloadedJson({
            'id': 'ordinary-track',
            'title': 'AUREL Song',
            'artist': 'AUREL Artist',
            'providerId': 'jamendo',
            'streamUrl': 'https://audio.example/song.mp3',
            'localPath': '/storage/emulated/0/Music/song.mp3',
          }),
          throwsFormatException,
        );
      },
    );

    test('the ordinary parser rejects content URI playback paths', () {
      final restored = Track.fromJson({
        'id': 'ordinary-track',
        'title': 'AUREL Song',
        'artist': 'AUREL Artist',
        'providerId': 'jamendo',
        'streamUrl': 'https://audio.example/song.mp3',
        'isDownloaded': true,
        'localPath': 'content://media/external/audio/media/42',
      });

      expect(restored.isDownloaded, isFalse);
      expect(restored.localPath, isNull);
      expect(restored.playbackUri, 'https://audio.example/song.mp3');
    });
  });

  group('Popularity evidence persistence', () {
    test('preserves chart provenance, scope, tier and rank', () {
      const original = Track(
        id: 'listenbrainz-recording',
        title: 'A famous recording',
        artist: 'A known artist',
        providerId: 'listenbrainz',
        providerName: 'ListenBrainz',
        isPlayable: false,
        isMetadataOnly: true,
        popularityTier: 5,
        popularityRank: 12,
        popularitySource: 'listenbrainz',
        popularityChart: 'sitewide top recordings',
        popularityScope: 'global all-time',
      );

      final restored = Track.fromJson(original.toJson());

      expect(restored.popularityTier, 5);
      expect(restored.popularityRank, 12);
      expect(restored.popularitySource, 'listenbrainz');
      expect(restored.popularityChart, 'sitewide top recordings');
      expect(restored.popularityScope, 'global all-time');
      expect(restored.canPlay, isFalse);
    });
  });

  group('MusicBrainz recording identity', () {
    test('keeps recording MBID separate from ISRC for MusicBrainz', () {
      final track = Track.fromMusicBrainz({
        'id': '13dd61c7-ce73-4e97-9f0c-9f0e53144411',
        'title': 'Closer',
        'isrcs': ['USABC2600001'],
        'artist-credit': [
          {'name': 'Nine Inch Nails', 'joinphrase': ''},
        ],
      });

      expect(track.recordingMbid, '13dd61c7-ce73-4e97-9f0c-9f0e53144411');
      expect(track.recordingId, 'USABC2600001');
    });

    test('maps Last.fm MBID without treating it as an ISRC', () {
      final track = Track.fromLastFm({
        'name': 'Closer',
        'mbid': '13dd61c7-ce73-4e97-9f0c-9f0e53144411',
        'artist': {'name': 'Nine Inch Nails'},
      });

      expect(track.recordingMbid, '13dd61c7-ce73-4e97-9f0c-9f0e53144411');
      expect(track.recordingId, isEmpty);
    });

    test('maps ListenBrainz MBID without treating it as an ISRC', () {
      final track = Track.fromListenBrainz({
        'recording_mbid': '13dd61c7-ce73-4e97-9f0c-9f0e53144411',
        'track_name': 'Closer',
        'artist_name': 'Nine Inch Nails',
      });

      expect(track.recordingMbid, '13dd61c7-ce73-4e97-9f0c-9f0e53144411');
      expect(track.recordingId, isEmpty);
    });

    test('persists recording MBID independently from ISRC', () {
      const original = Track(
        id: 'metadata-recording',
        title: 'Closer',
        artist: 'Nine Inch Nails',
        recordingId: 'USABC2600001',
        recordingMbid: '13dd61c7-ce73-4e97-9f0c-9f0e53144411',
        isPlayable: false,
        isMetadataOnly: true,
      );

      final restored = Track.fromJson(original.toJson());

      expect(restored.recordingId, 'USABC2600001');
      expect(restored.recordingMbid, '13dd61c7-ce73-4e97-9f0c-9f0e53144411');
    });
  });

  group('Same-recording download eligibility', () {
    test('rejects offline download eligibility for a Jamendo alternative', () {
      const primary = Track(
        id: 'audius-42',
        title: 'Golden Hour',
        artist: 'Aurel Artist',
        providerId: 'audius',
        streamUrl: 'https://audio.example/stream.mp3',
        downloadAllowed: false,
        alternatives: [
          Track(
            id: 'jamendo-42',
            title: 'Golden Hour',
            artist: 'Aurel Artist',
            providerId: 'jamendo',
            streamUrl: 'https://audio.example/stream.mp3',
            downloadUrl: 'https://audio.example/download.mp3',
            downloadAllowed: true,
          ),
        ],
      );

      expect(primary.canPlay, isFalse);
      expect(primary.downloadAllowed, isFalse);
      expect(primary.canDownloadDirectly, isFalse);
      // Legacy or malformed records may still contain a Jamendo download
      // URL, but AUREL must never make that source available offline.
      expect(primary.alternatives.single.canDownloadDirectly, isFalse);
      expect(primary.hasDownloadableSource, isFalse);
    });

    test(
      'does not infer download eligibility from an insecure alternative',
      () {
        const primary = Track(
          id: 'audius-43',
          title: 'Night Drive',
          artist: 'Aurel Artist',
          providerId: 'audius',
          streamUrl: 'https://audio.example/stream.mp3',
          alternatives: [
            Track(
              id: 'jamendo-43',
              title: 'Night Drive',
              artist: 'Aurel Artist',
              providerId: 'jamendo',
              downloadUrl: 'http://audio.example/download.mp3',
              downloadAllowed: true,
            ),
          ],
        );

        expect(primary.hasDownloadableSource, isFalse);
      },
    );

    test('keeps metadata-only records without a permitted file ineligible', () {
      const metadata = Track(
        id: 'spotify-44',
        title: 'Afterglow',
        artist: 'Aurel Artist',
        providerId: 'spotify',
        isMetadataOnly: true,
        downloadUrl: 'https://example.com/audio.mp3',
        downloadAllowed: false,
      );

      expect(metadata.hasDownloadableSource, isFalse);
    });
  });
  group('Download-first provider and licence safeguards', () {
    test('provider flags cannot override sources that forbid offline copies', () {
      const blockedProviders = [
        'audius',
        'jamendo',
        'soundcloud',
        'spotify',
        'apple_music',
        'openverse',
        'lastfm',
        'listenbrainz',
        'musicbrainz',
      ];

      for (final provider in blockedProviders) {
        final forged = Track(
          id: 'forged-$provider',
          title: 'Forged permission',
          artist: 'AUREL Test',
          providerId: provider,
          streamUrl: 'https://audio.example/full-track.mp3',
          downloadUrl: 'https://audio.example/full-track.mp3',
          sourceUrl: 'https://archive.org/details/example',
          licenseName: 'CC BY 4.0',
          licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
          downloadAllowed: true,
          isPlayable: true,
        );

        expect(
          forged.canDownloadDirectly,
          isFalse,
          reason: '$provider must not gain download rights from API flags',
        );
        expect(
          forged.canPlay,
          isFalse,
          reason: '$provider must not play without an allowed download path',
        );
      }
    });

    test('a local file flag cannot bypass the recording download policy', () {
      const forgedLocal = Track(
        id: 'forged-local',
        title: 'Unverified local file',
        artist: 'AUREL Test',
        providerId: 'jamendo',
        isDownloaded: true,
        localPath:
            '/data/user/0/com.aurel.aurel/files/AUREL Downloads/forged.mp3',
        isPlayable: true,
      );

      expect(forgedLocal.hasLocalPlaybackUri, isTrue);
      expect(forgedLocal.canDownloadDirectly, isFalse);
      expect(forgedLocal.canPlay, isFalse);
    });

    test('a permitted download URL cannot authorize an unrelated stream host', () {
      const mismatchedStream = Track(
        id: 'mismatched-stream-host',
        title: 'Mismatched stream',
        artist: 'AUREL Test',
        providerId: 'internet_archive',
        streamUrl: 'https://cdn.audio.example/song.mp3',
        downloadUrl: 'https://archive.org/download/example/song.mp3',
        sourceUrl: 'https://archive.org/details/example',
        licenseName: 'CC BY 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
        downloadAllowed: true,
      );

      expect(mismatchedStream.canDownloadDirectly, isTrue);
      expect(mismatchedStream.canPlay, isFalse);
    });

    test('a different file URL cannot borrow the download permission', () {
      const mismatchedFile = Track(
        id: 'mismatched-audio-file',
        title: 'Different file',
        artist: 'AUREL Test',
        providerId: 'internet_archive',
        streamUrl: 'https://archive.org/download/example/other-file.mp3',
        downloadUrl: 'https://archive.org/download/example/licensed-file.mp3',
        sourceUrl: 'https://archive.org/details/example',
        licenseName: 'CC BY 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
        downloadAllowed: true,
      );

      expect(mismatchedFile.canDownloadDirectly, isTrue);
      expect(mismatchedFile.canPlay, isFalse);
    });

    test('rejects an Internet Archive file linked to a different item page', () {
      const wrongArchiveItem = Track(
        id: 'wrong-archive-item',
        title: 'Source item mismatch',
        artist: 'AUREL Test',
        providerId: 'internet_archive',
        streamUrl:
            'https://archive.org/download/licensed-item/audio.mp3',
        downloadUrl:
            'https://archive.org/download/licensed-item/audio.mp3',
        sourceUrl: 'https://archive.org/details/different-item',
        licenseName: 'CC BY 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
        downloadAllowed: true,
      );

      expect(wrongArchiveItem.canDownloadDirectly, isFalse);
      expect(wrongArchiveItem.canPlay, isFalse);
    });

    test('rejects a Wikimedia file page for a different media filename', () {
      const wrongCommonsFile = Track(
        id: 'wrong-commons-file',
        title: 'Source file mismatch',
        artist: 'AUREL Test',
        providerId: 'wikimedia_commons',
        streamUrl:
            'https://upload.wikimedia.org/wikipedia/commons/a/a0/other-audio.ogg',
        downloadUrl:
            'https://upload.wikimedia.org/wikipedia/commons/a/a0/other-audio.ogg',
        sourceUrl:
            'https://commons.wikimedia.org/wiki/File:licensed-audio.ogg',
        licenseName: 'CC BY 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
        downloadAllowed: true,
      );

      expect(wrongCommonsFile.canDownloadDirectly, isFalse);
      expect(wrongCommonsFile.canPlay, isFalse);
    });

    test('rejects provider URLs that are not item and original-media paths', () {
      const archiveSearchUrl = Track(
        id: 'archive-search-url',
        title: 'Search page is not a recording',
        artist: 'AUREL Test',
        providerId: 'internet_archive',
        streamUrl: 'https://archive.org/download/example/song.mp3',
        downloadUrl: 'https://archive.org/details/example',
        sourceUrl: 'https://archive.org/search.php?query=audio',
        licenseName: 'CC BY 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
        downloadAllowed: true,
      );
      const commonsThumbnail = Track(
        id: 'commons-thumbnail',
        title: 'Thumbnail is not original audio',
        artist: 'AUREL Test',
        providerId: 'wikimedia_commons',
        streamUrl:
            'https://upload.wikimedia.org/wikipedia/commons/thumb/a/a1/song.ogg/120px-song.ogg',
        downloadUrl:
            'https://upload.wikimedia.org/wikipedia/commons/thumb/a/a1/song.ogg/120px-song.ogg',
        sourceUrl: 'https://commons.wikimedia.org/wiki/File:Song.ogg',
        licenseName: 'CC BY 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
        downloadAllowed: true,
      );
      const commonsMainPage = Track(
        id: 'commons-main-page',
        title: 'Main page is not a file source',
        artist: 'AUREL Test',
        providerId: 'wikimedia_commons',
        streamUrl:
            'https://upload.wikimedia.org/wikipedia/commons/a/a1/song.ogg',
        downloadUrl:
            'https://upload.wikimedia.org/wikipedia/commons/a/a1/song.ogg',
        sourceUrl: 'https://commons.wikimedia.org/wiki/Main_Page',
        licenseName: 'CC BY 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
        downloadAllowed: true,
      );

      expect(archiveSearchUrl.canDownloadDirectly, isFalse);
      expect(archiveSearchUrl.canPlay, isFalse);
      expect(commonsThumbnail.canDownloadDirectly, isFalse);
      expect(commonsThumbnail.canPlay, isFalse);
      expect(commonsMainPage.canDownloadDirectly, isFalse);
      expect(commonsMainPage.canPlay, isFalse);
    });

    test('rejects mismatched Creative Commons name and URL versions', () {
      const mismatchedInternetArchive = Track(
        id: 'internet-archive-mismatched-license',
        title: 'Mismatched licence',
        artist: 'AUREL Test',
        providerId: 'internet_archive',
        streamUrl: 'https://archive.org/download/example/audio.mp3',
        downloadUrl: 'https://archive.org/download/example/audio.mp3',
        sourceUrl: 'https://archive.org/details/example',
        licenseName: 'CC BY 3.0',
        licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
        downloadAllowed: true,
      );

      const mismatchedWikimedia = Track(
        id: 'wikimedia-mismatched-license',
        title: 'Mismatched licence',
        artist: 'AUREL Test',
        providerId: 'wikimedia_commons',
        streamUrl: 'https://upload.wikimedia.org/wikipedia/commons/a/a0/audio.ogg',
        downloadUrl: 'https://upload.wikimedia.org/wikipedia/commons/a/a0/audio.ogg',
        sourceUrl: 'https://commons.wikimedia.org/wiki/File:audio.ogg',
        licenseName: 'CC BY-SA 3.0',
        licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
        downloadAllowed: true,
      );

      expect(mismatchedInternetArchive.canDownloadDirectly, isFalse);
      expect(mismatchedInternetArchive.canPlay, isFalse);
      expect(mismatchedWikimedia.canDownloadDirectly, isFalse);
      expect(mismatchedWikimedia.canPlay, isFalse);
    });

    test('rejects non-commercial and no-derivatives licence claims', () {
      const nonCommercial = Track(
        id: 'non-commercial',
        title: 'Non-commercial',
        artist: 'AUREL Test',
        providerId: 'wikimedia_commons',
        streamUrl: 'https://upload.wikimedia.org/wikipedia/commons/a/a0/audio.ogg',
        downloadUrl: 'https://upload.wikimedia.org/wikipedia/commons/a/a0/audio.ogg',
        sourceUrl: 'https://commons.wikimedia.org/wiki/File:audio.ogg',
        licenseName: 'CC BY-NC 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by-nc/4.0/',
        downloadAllowed: true,
      );

      const noDerivatives = Track(
        id: 'no-derivatives',
        title: 'No derivatives',
        artist: 'AUREL Test',
        providerId: 'internet_archive',
        streamUrl: 'https://archive.org/download/example/audio.mp3',
        downloadUrl: 'https://archive.org/download/example/audio.mp3',
        sourceUrl: 'https://archive.org/details/example',
        licenseName: 'CC BY-ND 4.0',
        licenseUrl: 'https://creativecommons.org/licenses/by-nd/4.0/',
        downloadAllowed: true,
      );

      expect(nonCommercial.canDownloadDirectly, isFalse);
      expect(noDerivatives.canDownloadDirectly, isFalse);
    });
  });

}

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'package:aurel/data/catalog/music_catalog_service.dart';
import 'package:aurel/data/catalog/providers/apple_music_catalog_service.dart';
import 'package:aurel/data/catalog/providers/audius_service.dart';
import 'package:aurel/data/catalog/providers/internet_archive_service.dart';
import 'package:aurel/data/catalog/providers/jamendo_service.dart';
import 'package:aurel/data/catalog/providers/lastfm_catalog_service.dart';
import 'package:aurel/data/catalog/providers/listenbrainz_catalog_service.dart';
import 'package:aurel/data/catalog/providers/music_brainz_service.dart';
import 'package:aurel/data/catalog/providers/openverse_service.dart';
import 'package:aurel/data/catalog/providers/soundcloud_service.dart';
import 'package:aurel/data/catalog/providers/spotify_catalog_service.dart';
import 'package:aurel/data/catalog/providers/wikimedia_commons_service.dart';
import 'package:aurel/data/models/track.dart';
import 'package:aurel/data/repositories/library_repository.dart';
import 'package:aurel/data/services/aurel_account_service.dart';
import 'package:aurel/data/services/catalog_token_service.dart';

MusicCatalogService createCatalog() {
  final tokens = CatalogTokenService(account: AurelAccountService());
  return MusicCatalogService(
    jamendo: JamendoService(LibraryRepository(SharedPreferencesAsync())),
    audius: AudiusService(),
    soundcloud: SoundCloudService(tokens: tokens),
    spotify: SpotifyCatalogService(tokens: tokens),
    appleMusic: AppleMusicCatalogService(tokens: tokens),
    openverse: OpenverseService(tokens: tokens),
    internetArchive: InternetArchiveService(),
    wikimediaCommons: WikimediaCommonsService(),
    musicBrainz: MusicBrainzService(),
    lastFm: LastFmCatalogService(),
    listenBrainz: ListenBrainzCatalogService(),
  );
}

const commonsAudioUrl = 'https://upload.wikimedia.org/wikipedia/commons/a/a0/test-recording.ogg';
const commonsSourceUrl =
    'https://commons.wikimedia.org/wiki/File:test-recording.ogg';

const commonsLicenseName = 'CC BY-SA 4.0';
const commonsLicenseUrl = 'https://creativecommons.org/licenses/by-sa/4.0/';

Track commonsCopy({required String id, required String title}) => Track(
  id: id,
  title: title,
  artist: 'AUREL Artist',
  providerId: 'wikimedia_commons',
  providerName: 'Wikimedia Commons',
  streamUrl: commonsAudioUrl,
  downloadUrl: commonsAudioUrl,
  sourceUrl: commonsSourceUrl,
  licenseName: commonsLicenseName,
  licenseUrl: commonsLicenseUrl,
  downloadAllowed: true,
);

void main() {
  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
  });

  group('MusicCatalogService.prepareTrackForDownload', () {
    test('selects a verified same-recording alternative', () async {
      final primary = Track(
        id: 'metadata-42',
        title: 'Golden Hour',
        artist: 'Aurel Artist',
        providerId: 'metadata',
        isMetadataOnly: true,
        alternatives: [
          commonsCopy(id: 'commons-42', title: 'Golden Hour'),
        ],
      );

      final prepared = await createCatalog().prepareTrackForDownload(primary);

      expect(prepared.id, primary.id);
      expect(prepared.providerId, 'wikimedia_commons');
      expect(prepared.downloadUrl, commonsAudioUrl);
      expect(prepared.downloadAllowed, isTrue);
      expect(prepared.alternatives, isEmpty);
    });

    test('skips Jamendo and selects an individually licensed Archive item', () async {
      const primary = Track(
        id: 'jamendo-43',
        title: 'Night Drive',
        artist: 'Aurel Artist',
        providerId: 'jamendo',
        downloadUrl: 'https://example.com/night-drive.mp3',
        downloadAllowed: true,
        alternatives: [
          Track(
            id: 'ia-43',
            title: 'Night Drive',
            artist: 'Aurel Artist',
            providerId: 'internet_archive',
            downloadUrl:
                'https://archive.org/download/night-drive/night-drive.mp3',
            sourceUrl: 'https://archive.org/details/night-drive',
            licenseName: 'CC BY 4.0',
            licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
            downloadAllowed: true,
          ),
        ],
      );

      final prepared = await createCatalog().prepareTrackForDownload(primary);

      expect(prepared.id, primary.id);
      expect(prepared.providerId, 'internet_archive');
      expect(
        prepared.downloadUrl,
        'https://archive.org/download/night-drive/night-drive.mp3',
      );
      expect(prepared.alternatives, isEmpty);
    });

    test('keeps ineligible alternatives while preparing the permitted source', () async {
      const primary = Track(
        id: 'metadata-44',
        title: 'Quiet Horizon',
        artist: 'Aurel Artist',
        providerId: 'metadata',
        recordingMbid: 'recording-empty-id-001',
        isMetadataOnly: true,
        alternatives: [
          Track(
            id: 'jamendo-44',
            title: 'Quiet Horizon',
            artist: 'Aurel Artist',
            providerId: 'jamendo',
            recordingMbid: 'recording-empty-id-001',
            downloadUrl: 'https://example.com/jamendo-download.mp3',
            downloadAllowed: true,
          ),
          Track(
            id: 'commons-44',
            title: 'Quiet Horizon',
            artist: 'Aurel Artist',
            providerId: 'wikimedia_commons',
            recordingMbid: 'recording-empty-id-001',
            streamUrl: commonsAudioUrl,
            downloadUrl: commonsAudioUrl,
            sourceUrl: commonsSourceUrl,
            licenseName: commonsLicenseName,
            licenseUrl: commonsLicenseUrl,
            downloadAllowed: true,
          ),
        ],
      );

      final prepared = await createCatalog().prepareTrackForDownload(primary);

      expect(prepared.providerId, 'wikimedia_commons');
      expect(prepared.downloadUrl, commonsAudioUrl);
      expect(prepared.alternatives, hasLength(1));
      expect(prepared.alternatives.single.providerId, 'jamendo');
      expect(prepared.alternatives.single.canDownloadDirectly, isFalse);
    });

    test('does not prepare a metadata-only track or an insecure alternative', () async {
      const primary = Track(
        id: 'spotify-45',
        title: 'Afterglow',
        artist: 'Aurel Artist',
        providerId: 'spotify',
        isMetadataOnly: true,
        alternatives: [
          Track(
            id: 'jamendo-45',
            title: 'Afterglow',
            artist: 'Aurel Artist',
            providerId: 'jamendo',
            downloadUrl: 'http://example.com/afterglow.mp3',
            downloadAllowed: true,
          ),
        ],
      );

      await expectLater(
        createCatalog().prepareTrackForDownload(primary),
        throwsA(isA<CatalogPlaybackException>()),
      );
    });
  });
}

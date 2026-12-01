import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import 'package:aurel/data/models/music_playlist.dart';
import 'package:aurel/data/models/track.dart';
import 'package:aurel/data/repositories/library_repository.dart';

Track savedTrack(String id, String title) => Track(
  id: id,
  title: title,
  artist: 'AUREL Artist',
  providerId: 'test_provider',
  streamUrl: 'https://audio.example/$id.mp3',
);

void main() {
  group('LibraryRepository account isolation', () {
    setUp(() {
      SharedPreferencesAsyncPlatform.instance =
          InMemorySharedPreferencesAsync.empty();
    });

    test(
      'keeps each account favorites and playlists in its own namespace',
      () async {
        final repository = LibraryRepository(SharedPreferencesAsync());
        final accountATrack = savedTrack('account-a', 'Account A Song');
        final accountBTrack = savedTrack('account-b', 'Account B Song');

        final playlistA = MusicPlaylist(
          id: 'playlist-a',
          name: 'Account A',
          tracks: [accountATrack],
        );
        final playlistB = MusicPlaylist(
          id: 'playlist-b',
          name: 'Account B',
          tracks: [accountBTrack],
        );

        await repository.setAccountScope('firebase-user-a');
        await repository.saveFavorites([accountATrack]);
        await repository.savePlaylists([playlistA]);
        await repository.saveDownloadHistory([accountATrack]);

        await repository.setAccountScope('firebase-user-b');
        expect(await repository.loadFavorites(), isEmpty);
        expect(await repository.loadPlaylists(), isEmpty);
        expect(await repository.loadDownloadHistory(), isEmpty);
        await repository.saveFavorites([accountBTrack]);
        await repository.savePlaylists([playlistB]);
        await repository.saveDownloadHistory([accountBTrack]);

        await repository.setAccountScope('firebase-user-a');
        expect((await repository.loadFavorites()).map((track) => track.id), [
          'account-a',
        ]);
        expect(
          (await repository.loadPlaylists()).map((playlist) => playlist.id),
          ['playlist-a'],
        );
        expect(
          (await repository.loadDownloadHistory()).map((track) => track.id),
          ['account-a'],
        );

        await repository.setAccountScope('firebase-user-b');
        expect((await repository.loadFavorites()).map((track) => track.id), [
          'account-b',
        ]);
        expect(
          (await repository.loadPlaylists()).map((playlist) => playlist.id),
          ['playlist-b'],
        );
        expect(
          (await repository.loadDownloadHistory()).map((track) => track.id),
          ['account-b'],
        );
      },
    );

    test(
      'migrates a legacy guest library only into its first account',
      () async {
        final legacyTrack = savedTrack('legacy-song', 'Legacy Song');
        final preferences = SharedPreferencesAsync();
        await preferences.setStringList('aurel.favorites.v1', [
          jsonEncode(legacyTrack.toJson()),
        ]);
        await preferences.setStringList('aurel.download_history.v1', [
          jsonEncode(legacyTrack.toJson()),
        ]);

        final repository = LibraryRepository(preferences);
        await repository.setAccountScope('firebase-user-a');
        expect((await repository.loadFavorites()).single.id, 'legacy-song');
        expect(
          (await repository.loadDownloadHistory()).single.id,
          'legacy-song',
        );

        await repository.setAccountScope(null);
        await repository.setAccountScope('firebase-user-b');
        expect(await repository.loadFavorites(), isEmpty);
        expect(await repository.loadDownloadHistory(), isEmpty);
      },
    );

    test(
      'account deletion clears only that account collections and keeps downloads',
      () async {
        const download = Track(
          id: 'keep-offline-audio',
          title: 'Saved on device',
          artist: 'AUREL Artist',
          providerId: 'wikimedia_commons',
          providerName: 'Wikimedia Commons',
          streamUrl:
              'https://upload.wikimedia.org/wikipedia/commons/a/a0/saved.ogg',
          downloadUrl:
              'https://upload.wikimedia.org/wikipedia/commons/a/a0/saved.ogg',
          sourceUrl: 'https://commons.wikimedia.org/wiki/File:saved.ogg',
          licenseName: 'CC BY 4.0',
          licenseUrl: 'https://creativecommons.org/licenses/by/4.0/',
          downloadAllowed: true,
          isDownloaded: true,
          localPath: '/private/AUREL Downloads/saved.ogg',
        );
        final repository = LibraryRepository(SharedPreferencesAsync());
        final accountTrack = savedTrack(
          'account-only',
          'Account-only favourite',
        );

        await repository.setAccountScope('firebase-user-a');
        await repository.saveFavorites([accountTrack]);
        await repository.saveRecentlyPlayed([accountTrack]);
        await repository.saveDownloadHistory([accountTrack]);
        await repository.savePlaylists([
          MusicPlaylist(
            id: 'account-list',
            name: 'Account list',
            tracks: [accountTrack],
          ),
        ]);
        await repository.saveDownloads([download]);

        await repository.clearAccountData('firebase-user-a');
        await repository.setAccountScope(null);

        expect(await repository.loadFavorites(), isEmpty);
        expect(await repository.loadRecentlyPlayed(), isEmpty);
        expect(await repository.loadDownloadHistory(), isEmpty);
        expect(await repository.loadPlaylists(), isEmpty);
        expect(
          (await repository.loadDownloads()).single.id,
          'keep-offline-audio',
        );
      },
    );

    test(
      'keeps device downloads available when the signed-in account changes',
      () async {
        const download = Track(
          id: 'offline-song',
          title: 'Offline Song',
          artist: 'AUREL Artist',
          providerId: 'wikimedia_commons',
          providerName: 'Wikimedia Commons',
          streamUrl:
              'https://upload.wikimedia.org/wikipedia/commons/a/a0/offline-song.ogg',
          downloadUrl:
              'https://upload.wikimedia.org/wikipedia/commons/a/a0/offline-song.ogg',
          downloadAllowed: true,
          sourceUrl: 'https://commons.wikimedia.org/wiki/File:offline-song.ogg',
          licenseName: 'CC BY-SA 4.0',
          licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
          isDownloaded: true,
          localPath: '/private/AUREL Downloads/offline-song.ogg',
        );
        final repository = LibraryRepository(SharedPreferencesAsync());

        await repository.setAccountScope('firebase-user-a');
        await repository.saveDownloads([download]);
        await repository.setAccountScope('firebase-user-b');

        expect((await repository.loadDownloads()).map((track) => track.id), [
          'offline-song',
        ]);
      },
    );
  });
}

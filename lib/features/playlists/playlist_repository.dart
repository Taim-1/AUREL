import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import 'playlist.dart';

class PlaylistRepository {
  static const _storageKey = 'aurel.playlists.v1';

  Future<List<AurelPlaylist>> load() async {
    final preferences = await SharedPreferences.getInstance();
    final raw = preferences.getString(_storageKey);
    if (raw == null || raw.isEmpty) return const [];

    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      return decoded
          .map(
            (entry) => AurelPlaylist.fromJson(
              Map<String, dynamic>.from(entry as Map),
            ),
          )
          .toList(growable: false);
    } on FormatException {
      return const [];
    } on TypeError {
      return const [];
    }
  }

  Future<void> save(List<AurelPlaylist> playlists) async {
    final preferences = await SharedPreferences.getInstance();
    final encoded = jsonEncode(
      playlists.map((playlist) => playlist.toJson()).toList(),
    );
    await preferences.setString(_storageKey, encoded);
  }

  Future<AurelPlaylist> create(String name) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) {
      throw ArgumentError.value(name, 'name', 'Playlist name cannot be empty');
    }
    final playlists = await load();
    final playlist = AurelPlaylist(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: cleanName,
      trackUris: const [],
      createdAt: DateTime.now(),
    );
    await save([...playlists, playlist]);
    return playlist;
  }

  Future<void> addTrack(String playlistId, String uri) async {
    final playlists = await load();
    final updated = playlists.map((playlist) {
      if (playlist.id != playlistId || playlist.trackUris.contains(uri)) {
        return playlist;
      }
      return playlist.copyWith(trackUris: [...playlist.trackUris, uri]);
    }).toList(growable: false);
    await save(updated);
  }

  Future<void> removeTrack(String playlistId, String uri) async {
    final playlists = await load();
    final updated = playlists.map((playlist) {
      if (playlist.id != playlistId) return playlist;
      return playlist.copyWith(
        trackUris: playlist.trackUris.where((item) => item != uri).toList(),
      );
    }).toList(growable: false);
    await save(updated);
  }

  Future<void> delete(String playlistId) async {
    final playlists = await load();
    await save(
      playlists.where((playlist) => playlist.id != playlistId).toList(),
    );
  }
}

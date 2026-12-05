import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:on_audio_query/on_audio_query.dart';

final musicLibraryProvider = StateNotifierProvider<MusicLibraryController,
    AsyncValue<List<SongModel>>>((ref) {
  return MusicLibraryController(OnAudioQuery());
});

class MusicLibraryController
    extends StateNotifier<AsyncValue<List<SongModel>>> {
  MusicLibraryController(this._query) : super(const AsyncValue.data([]));

  final OnAudioQuery _query;

  Future<void> scan() async {
    state = const AsyncValue.loading();
    try {
      final permitted = await _query.permissionsStatus();
      final granted = permitted || await _query.permissionsRequest();
      if (!granted) {
        state = AsyncValue.error(
          const MusicPermissionDenied(),
          StackTrace.current,
        );
        return;
      }

      final results = await _query.querySongs(
        sortType: SongSortType.TITLE,
        orderType: OrderType.ASC_OR_SMALLER,
        uriType: UriType.EXTERNAL,
        ignoreCase: true,
      );

      final songs = results.where(_isLikelyMusic).toList(growable: false);
      state = AsyncValue.data(songs);
    } catch (error, stackTrace) {
      state = AsyncValue.error(error, stackTrace);
    }
  }

  bool _isLikelyMusic(SongModel song) {
    final title = song.title.trim();
    final uri = (song.uri ?? '').toLowerCase();
    final path = (song.data).replaceAll('\\', '/').toLowerCase();
    final excludedFolder = const [
      '/recordings/',
      '/voice recorder/',
      '/call recordings/',
      '/voicerecorder/',
      '/whatsapp audio/',
      '/telegram audio/',
      '/sound recorder/',
    ].any(path.contains);

    if (excludedFolder || title.isEmpty || uri.isEmpty) return false;
    if (song.isMusic == false) return false;

    // Very short media is usually a sound effect or notification, not a song.
    final duration = song.duration ?? 0;
    if (duration > 0 && duration < 30000) return false;

    return true;
  }
}

class MusicPermissionDenied implements Exception {
  const MusicPermissionDenied();

  @override
  String toString() => 'Music library permission was not granted.';
}

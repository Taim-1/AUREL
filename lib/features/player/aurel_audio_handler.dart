import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:on_audio_query/on_audio_query.dart';

class AurelAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  AurelAudioHandler() {
    _player.playbackEventStream.listen(
      (_) => _publishPlaybackState(),
      onError: (Object error, StackTrace stackTrace) {
        playbackState.add(
          playbackState.value.copyWith(
            processingState: AudioProcessingState.error,
          ),
        );
      },
    );
    _player.currentIndexStream.listen((index) {
      if (index != null && index >= 0 && index < queue.value.length) {
        mediaItem.add(queue.value[index]);
      }
    });
  }

  final ja.AudioPlayer _player = ja.AudioPlayer();

  Future<void> playSongs(List<SongModel> songs, int startIndex) async {
    final playable = songs
        .where((song) => song.uri != null && song.uri!.isNotEmpty)
        .toList(growable: false);
    if (playable.isEmpty) return;

    final safeIndex = startIndex.clamp(0, playable.length - 1);
    final items = playable.map(_toMediaItem).toList(growable: false);
    queue.add(items);

    final source = ja.ConcatenatingAudioSource(
      children: playable
          .map(
            (song) => ja.AudioSource.uri(
              Uri.parse(song.uri!),
              tag: _toMediaItem(song),
            ),
          )
          .toList(growable: false),
    );

    await _player.setAudioSource(source, initialIndex: safeIndex);
    await _player.play();
  }

  MediaItem _toMediaItem(SongModel song) {
    final artist = song.artist?.trim();
    final album = song.album?.trim();
    return MediaItem(
      id: song.uri!,
      title: song.title.trim().isEmpty ? 'Unknown title' : song.title.trim(),
      artist: artist == null || artist.isEmpty ? 'Unknown artist' : artist,
      album: album == null || album.isEmpty ? 'Unknown album' : album,
      duration: Duration(milliseconds: song.duration ?? 0),
    );
  }

  void _publishPlaybackState() {
    final event = _player.playbackEvent;
    final processingState = switch (_player.processingState) {
      ja.ProcessingState.idle => AudioProcessingState.idle,
      ja.ProcessingState.loading => AudioProcessingState.loading,
      ja.ProcessingState.buffering => AudioProcessingState.buffering,
      ja.ProcessingState.ready => AudioProcessingState.ready,
      ja.ProcessingState.completed => AudioProcessingState.completed,
    };

    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          if (_player.playing) MediaControl.pause else MediaControl.play,
          MediaControl.skipToNext,
          MediaControl.stop,
        ],
        systemActions: const {MediaAction.seek},
        androidCompactActionIndices: const [0, 1, 2],
        processingState: processingState,
        playing: _player.playing,
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: event.currentIndex,
      ),
    );
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async {
    if (_player.hasNext) await _player.seekToNext();
  }

  @override
  Future<void> skipToPrevious() async {
    if (_player.hasPrevious) await _player.seekToPrevious();
  }

  @override
  Future<void> skipToQueueItem(int index) async {
    if (index >= 0 && index < queue.value.length) {
      await _player.seek(Duration.zero, index: index);
    }
  }

  @override
  Future<void> stop() async {
    await _player.stop();
    await super.stop();
  }
}

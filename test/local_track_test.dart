import 'package:flutter_test/flutter_test.dart';
import 'package:aurel/data/local_track.dart';

void main() {
  test('normalizes missing MediaStore metadata safely', () {
    final track = LocalTrack.fromMap({
      'id': 42,
      'title': '',
      'artist': '<unknown>',
      'album': null,
      'durationMs': 180000,
      'uri': 'content://media/external/audio/media/42',
    });

    expect(track.id, '42');
    expect(track.title, 'Unknown title');
    expect(track.artist, 'Unknown artist');
    expect(track.album, 'Unknown album');
    expect(track.durationMs, 180000);
  });

  test('parses duration values returned as strings', () {
    final track = LocalTrack.fromMap({
      'id': '77',
      'title': 'A Song',
      'artist': 'An Artist',
      'album': 'An Album',
      'durationMs': '245000',
      'uri': 'content://media/external/audio/media/77',
    });

    expect(track.durationMs, 245000);
  });

  test('uses a safe duration for malformed MediaStore values', () {
    final track = LocalTrack.fromMap({
      'id': '78',
      'durationMs': 'not-a-duration',
      'uri': 'content://media/external/audio/media/78',
    });

    expect(track.durationMs, 0);
  });

  test('groups artists without case-sensitive duplicates', () {
    final tracks = [
      _track('1', 'Northern Lights', 'The Aures', 'First Light'),
      _track('2', 'Quiet River', 'the aures', 'Open Water'),
      _track('3', 'Blue Hour', 'Mira', 'Blue Hour'),
    ];

    final collections = groupTracksByArtist(tracks);
    expect(
      collections.map((item) => item.name).toList(),
      ['Mira', 'The Aures'],
    );
    expect(collections.last.tracks, hasLength(2));
    expect(collections.last.subtitle, '2 songs');
  });

  test('keeps same-named albums by different artists separate', () {
    final tracks = [
      _track('1', 'One', 'Artist A', 'Home'),
      _track('2', 'Two', 'Artist B', 'Home'),
      _track('3', 'Three', 'Artist A', 'Home'),
    ];

    final collections = groupTracksByAlbum(tracks);
    expect(collections, hasLength(2));
    expect(
      collections.map((item) => item.subtitle).toSet(),
      {'Artist A', 'Artist B'},
    );
    expect(collections.first.tracks, hasLength(2));
  });
}

LocalTrack _track(
  String id,
  String title,
  String artist,
  String album,
) =>
    LocalTrack(
      id: id,
      title: title,
      artist: artist,
      album: album,
      durationMs: 180000,
      uri: 'content://media/external/audio/media/$id',
      artworkUri: null,
    );

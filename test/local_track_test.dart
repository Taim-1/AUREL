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
}

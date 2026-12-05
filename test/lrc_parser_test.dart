import 'package:aurel/features/lyrics/lrc_parser.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('parses and sorts timestamped lyric lines', () {
    final lyrics = LrcParser.parse(
      '[00:02.50]Second line\n[00:01.00]First line\n[00:03.250][00:04.0]Echo',
    );

    expect(lyrics, hasLength(4));
    expect(lyrics.first.text, 'First line');
    expect(lyrics.first.position, const Duration(seconds: 1));
    expect(lyrics[1].position, const Duration(seconds: 2, milliseconds: 500));
  });

  test('finds active lyric line using a binary search', () {
    final lyrics = LrcParser.parse(
      '[00:01.00]One\n[00:03.00]Two\n[00:05.00]Three',
    );

    expect(
      LrcParser.activeLineIndex(lyrics, const Duration(milliseconds: 2999)),
      0,
    );
    expect(
      LrcParser.activeLineIndex(lyrics, const Duration(seconds: 4)),
      1,
    );
    expect(LrcParser.activeLineIndex(lyrics, Duration.zero), -1);
  });
}

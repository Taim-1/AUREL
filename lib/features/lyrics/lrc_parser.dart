class LyricLine {
  const LyricLine({required this.position, required this.text});

  final Duration position;
  final String text;
}

abstract final class LrcParser {
  static final _timestampPattern = RegExp(r'\[(\d{1,2}):(\d{2})(?:\.(\d{1,3}))?\]');

  static List<LyricLine> parse(String source) {
    final lines = <LyricLine>[];

    for (final rawLine in source.split(RegExp(r'\r?\n'))) {
      final matches = _timestampPattern.allMatches(rawLine).toList();
      if (matches.isEmpty) continue;

      final text = rawLine.replaceAll(_timestampPattern, '').trim();
      for (final match in matches) {
        final minutes = int.tryParse(match.group(1) ?? '');
        final seconds = int.tryParse(match.group(2) ?? '');
        final fraction = match.group(3) ?? '0';
        if (minutes == null || seconds == null || seconds > 59) continue;

        final milliseconds = int.parse(fraction.padRight(3, '0').substring(0, 3));
        lines.add(
          LyricLine(
            position: Duration(
              minutes: minutes,
              seconds: seconds,
              milliseconds: milliseconds,
            ),
            text: text,
          ),
        );
      }
    }

    lines.sort((a, b) => a.position.compareTo(b.position));
    return List.unmodifiable(lines);
  }

  static int activeLineIndex(List<LyricLine> lines, Duration position) {
    var low = 0;
    var high = lines.length - 1;
    var answer = -1;

    while (low <= high) {
      final middle = low + ((high - low) >> 1);
      if (lines[middle].position <= position) {
        answer = middle;
        low = middle + 1;
      } else {
        high = middle - 1;
      }
    }
    return answer;
  }
}

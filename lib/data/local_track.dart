class LocalTrack {
  const LocalTrack({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.durationMs,
    required this.uri,
    required this.artworkUri,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final int durationMs;
  final String uri;
  final String? artworkUri;

  factory LocalTrack.fromMap(Map<dynamic, dynamic> map) => LocalTrack(
        id: map['id']?.toString() ?? '',
        title: _clean(map['title'], 'Unknown title'),
        artist: _clean(map['artist'], 'Unknown artist'),
        album: _clean(map['album'], 'Unknown album'),
        durationMs: (map['durationMs'] as num?)?.toInt() ?? 0,
        uri: map['uri']?.toString() ?? '',
        artworkUri: map['artworkUri']?.toString(),
      );

  static String _clean(Object? value, String fallback) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty || text == '<unknown>' ? fallback : text;
  }
}

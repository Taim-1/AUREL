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
        durationMs: _duration(map['durationMs']),
        uri: map['uri']?.toString() ?? '',
        artworkUri: map['artworkUri']?.toString(),
      );

  static int _duration(Object? value) {
    if (value is num) return value.toInt();
    return int.tryParse(value?.toString() ?? '') ?? 0;
  }

  static String _clean(Object? value, String fallback) {
    final text = value?.toString().trim() ?? '';
    return text.isEmpty || text == '<unknown>' ? fallback : text;
  }
}


/// A browsable group of local tracks, such as one artist or one album.
class TrackCollection {
  const TrackCollection({
    required this.name,
    required this.subtitle,
    required this.tracks,
  });

  final String name;
  final String subtitle;
  final List<LocalTrack> tracks;
}

/// Groups tracks by normalized artist name and keeps the original display name.
List<TrackCollection> groupTracksByArtist(List<LocalTrack> tracks) {
  final groups = <String, List<LocalTrack>>{};
  for (final track in tracks) {
    final key = track.artist.trim().toLowerCase();
    groups.putIfAbsent(key, () => <LocalTrack>[]).add(track);
  }

  return groups.values
      .map(
        (group) => TrackCollection(
          name: group.first.artist,
          subtitle: '${group.length} songs',
          tracks: List<LocalTrack>.unmodifiable(group),
        ),
      )
      .toList()
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
}

/// Groups albums by both album and artist so identically named albums
/// from different artists remain separate collections.
List<TrackCollection> groupTracksByAlbum(List<LocalTrack> tracks) {
  final groups = <String, List<LocalTrack>>{};
  for (final track in tracks) {
    final key =
        '${track.album.trim().toLowerCase()}\u0000${track.artist.trim().toLowerCase()}';
    groups.putIfAbsent(key, () => <LocalTrack>[]).add(track);
  }

  return groups.values
      .map(
        (group) => TrackCollection(
          name: group.first.album,
          subtitle: group.first.artist,
          tracks: List<LocalTrack>.unmodifiable(group),
        ),
      )
      .toList()
    ..sort((a, b) {
      final albumOrder = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return albumOrder != 0
          ? albumOrder
          : a.subtitle.toLowerCase().compareTo(b.subtitle.toLowerCase());
    });
}

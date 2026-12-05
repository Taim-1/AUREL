class AurelPlaylist {
  const AurelPlaylist({
    required this.id,
    required this.name,
    required this.trackUris,
    required this.createdAt,
  });

  final String id;
  final String name;
  final List<String> trackUris;
  final DateTime createdAt;

  AurelPlaylist copyWith({
    String? name,
    List<String>? trackUris,
  }) {
    return AurelPlaylist(
      id: id,
      name: name ?? this.name,
      trackUris: trackUris ?? this.trackUris,
      createdAt: createdAt,
    );
  }

  Map<String, Object?> toJson() => {
        'id': id,
        'name': name,
        'trackUris': trackUris,
        'createdAt': createdAt.toIso8601String(),
      };

  factory AurelPlaylist.fromJson(Map<String, dynamic> json) {
    return AurelPlaylist(
      id: json['id'] as String,
      name: json['name'] as String,
      trackUris: (json['trackUris'] as List<dynamic>).cast<String>(),
      createdAt: DateTime.parse(json['createdAt'] as String),
    );
  }
}

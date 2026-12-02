import '../models/track.dart';

/// Recording identity rules shared by search, discovery and catalogue tests.
///
/// A matching MusicBrainz recording MBID is authoritative, followed by an
/// exact ISRC. Explicitly different performance versions remain separate even
/// when a provider accidentally reuses an identifier.
class CatalogIdentity {
  const CatalogIdentity._();

  static const int durationToleranceMs = 5000;

  /// Explicit alternate-performance markers. A remaster is intentionally not
  /// included because a remastered edition commonly retains the same
  /// underlying performance and can enrich the original recording.
  static final Map<String, RegExp> _alternateVersionPatterns = {
    'live': RegExp(
      r'[\(\[][^)\]]*\blive\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)live(?:\s+(?:at|from|in|version|recording|session)\b.*)?$|(?:^|\s)mtv\s+unplugged\b',
      caseSensitive: false,
    ),
    'remix': RegExp(
      r'[\(\[][^)\]]*\bremix(?:ed|es)?\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)remix(?:ed|es)?\s*$|(?:^|\s)the\s+remixes(?:\s|$)',
      caseSensitive: false,
    ),
    'acoustic': RegExp(
      r'[\(\[][^)\]]*\bacoustic\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)acoustic(?:\s+(?:version|sessions?))?\s*$',
      caseSensitive: false,
    ),
    'demo': RegExp(
      r'[\(\[][^)\]]*\bdemo\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)demo(?:\s+version)?\s*$',
      caseSensitive: false,
    ),
    'instrumental': RegExp(
      r'[\(\[][^)\]]*\binstrumental\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)instrumental(?:\s+version)?\s*$',
      caseSensitive: false,
    ),
    'sped_up': RegExp(
      r'[\(\[][^)\]]*\b(?:sped\s*up|speed\s*up)\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)(?:sped\s*up|speed\s*up)\s*$',
      caseSensitive: false,
    ),
    'slowed': RegExp(
      r'[\(\[][^)\]]*\bslowed(?:\s+down)?\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)slowed(?:\s+down)?\s*$',
      caseSensitive: false,
    ),
    'nightcore': RegExp(
      r'[\(\[][^)\]]*\bnightcore\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)nightcore\s*$',
      caseSensitive: false,
    ),
    '8d': RegExp(
      r'[\(\[][^)\]]*\b8d\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)8d(?:\s+audio)?\s*$',
      caseSensitive: false,
    ),
    'cover': RegExp(
      r'[\(\[][^)\]]*\bcover\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)cover(?:\s+version)?\s*$',
      caseSensitive: false,
    ),
    'karaoke': RegExp(
      r'[\(\[][^)\]]*\bkaraoke\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)karaoke\s*$',
      caseSensitive: false,
    ),
    'radio_edit': RegExp(
      r'[\(\[][^)\]]*\bradio\s+edit\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)radio\s+edit\s*$',
      caseSensitive: false,
    ),
    'extended_mix': RegExp(
      r'[\(\[][^)\]]*\bextended\s+(?:mix|version)\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)extended\s+(?:mix|version)\s*$',
      caseSensitive: false,
    ),
    'alternate': RegExp(
      r'[\(\[][^)\]]*\b(?:alternate|alternative)\s+version\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)(?:alternate|alternative)\s+version\s*$',
      caseSensitive: false,
    ),
    'rework': RegExp(
      r'[\(\[][^)\]]*\brework\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)rework\s*$',
      caseSensitive: false,
    ),
    'bootleg': RegExp(
      r'[\(\[][^)\]]*\bbootleg\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)bootleg\s*$',
      caseSensitive: false,
    ),
    'mashup': RegExp(
      r'[\(\[][^)\]]*\bmash\s*up\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)mash\s*up\s*$',
      caseSensitive: false,
    ),
    'reverb': RegExp(
      r'[\(\[][^)\]]*\breverb\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)reverb\s*$',
      caseSensitive: false,
    ),
    'bass_boosted': RegExp(
      r'[\(\[][^)\]]*\bbass\s*boosted\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)bass\s*boosted\s*$',
      caseSensitive: false,
    ),
    'chipmunk': RegExp(
      r'[\(\[][^)\]]*\bchipmunk\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)chipmunk\s*$',
      caseSensitive: false,
    ),
    'pitch_shifted': RegExp(
      r'[\(\[][^)\]]*\bpitch\s*shifted\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)pitch\s*shifted\s*$',
      caseSensitive: false,
    ),
    'piano_version': RegExp(
      r'[\(\[][^)\]]*\bpiano\s+version\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)piano\s+version\s*$',
      caseSensitive: false,
    ),
    'orchestral_version': RegExp(
      r'[\(\[][^)\]]*\borchestral\s+version\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)orchestral\s+version\s*$',
      caseSensitive: false,
    ),
    'guitar_version': RegExp(
      r'[\(\[][^)\]]*\bguitar\s+version\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)guitar\s+version\s*$',
      caseSensitive: false,
    ),
  };

  /// Canonical recording key. Verified cross-provider IDs are shared, but an
  /// explicitly labelled alternate version gets a separate identity suffix.
  static String keyOf(Track track) {
    final versionKey = _versionKey(track);
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid$versionKey';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc$versionKey';

    if (track.id.trim().isNotEmpty) {
      return '${track.providerId}:${track.id.trim()}';
    }

    return [
      track.providerId,
      normalizeText(track.title),
      normalizeText(track.artist),
      normalizeText(track.album),
      track.durationMs,
    ].join(':');
  }

  /// Provider-specific key for trying every eligible source exactly once.
  /// Unlike [keyOf], this deliberately keeps same-recording providers apart.
  static String providerKeyOf(Track track) {
    final id = track.id.trim();
    if (id.isNotEmpty) return '${track.providerId}:$id';

    final isrcs = _normalizedIsrcs(track).toList()..sort();
    return [
      track.providerId,
      _normalizeMbid(track.recordingMbid),
      ...isrcs,
      normalizeText(track.title),
      normalizeText(track.artist),
      normalizeText(track.album),
      track.durationMs,
    ].join(':');
  }

  /// Conflicting identifiers and conflicting explicit performance-version
  /// labels are hard boundaries; weak metadata must never bridge them.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    if (!_sameExplicitVersion(a, b)) return true;

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);
    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final sharesMbid = aMbid.isNotEmpty && aMbid == bMbid;
    final aHasRecordingId = aMbid.isNotEmpty || aIsrcs.isNotEmpty;
    final bHasRecordingId = bMbid.isNotEmpty || bIsrcs.isNotEmpty;

    // A shared exact ISRC may reconcile duplicate catalogue MBIDs. Otherwise,
    // two records that both carry verified identifiers must share at least
    // one identifier; weak title/artist/duration matching cannot bridge an
    // MBID-only record to an unrelated ISRC-only record.
    if (aHasRecordingId &&
        bHasRecordingId &&
        !sharesMbid &&
        !sharesIsrc) {
      return true;
    }
    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative for that provider
    // record, even when duration and recording identifiers are unavailable.
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return true;
    }

    if (_hasIdentifierConflict(a, b)) return false;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    if (aMbid.isNotEmpty && bMbid.isNotEmpty && aMbid == bMbid) {
      return true;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    if (aIsrcs.isNotEmpty && bIsrcs.isNotEmpty) {
      return aIsrcs.any(bIsrcs.contains);
    }

    final aTitle = normalizeText(a.title);
    final bTitle = normalizeText(b.title);
    final aArtist = normalizeText(a.artist);
    final bArtist = normalizeText(b.artist);

    if (aTitle.isEmpty ||
        bTitle.isEmpty ||
        aArtist.isEmpty ||
        bArtist.isEmpty ||
        aTitle != bTitle ||
        aArtist != bArtist) {
      return false;
    }

    if (a.durationMs <= 0 || b.durationMs <= 0) return false;
    return (a.durationMs - b.durationMs).abs() <= durationToleranceMs;
  }

  /// Groups cross-source matches conservatively. Every existing member must
  /// be compatible with a new candidate, not just one member.
  static List<List<Track>> group(List<Track> tracks) {
    final groups = <List<Track>>[];
    for (final track in tracks) {
      final matchingGroups = <int>[];
      for (var index = 0; index < groups.length; index++) {
        final group = groups[index];
        final compatibleWithEveryMember = group.every(
          (candidate) => !_hasIdentifierConflict(candidate, track),
        );
        if (compatibleWithEveryMember &&
            group.any((candidate) => matches(candidate, track))) {
          matchingGroups.add(index);
        }
      }

      if (matchingGroups.length == 1) {
        groups[matchingGroups.single].add(track);
      } else {
        groups.add([track]);
      }
    }
    return groups;
  }

  static String normalizeText(String value) => value
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  static Set<String> _normalizedIsrcs(Track track) => [
    track.recordingId,
    ...track.recordingIsrcs,
  ].map(_normalizeIsrc).where((value) => value.isNotEmpty).toSet();

  /// Returns the union of valid ISRCs found across provider copies.
  ///
  /// [primaryIsrc] is preserved as the first item when valid; all remaining
  /// identifiers retain their source order and duplicates are removed.
  /// Malformed identifiers are never propagated into canonical track data.
  static List<String> mergeIsrcs(
    Iterable<Track> tracks, {
    String primaryIsrc = '',
  }) {
    final merged = <String>[];
    final seen = <String>{};

    void add(String value) {
      final normalized = _normalizeIsrc(value);
      if (normalized.isNotEmpty && seen.add(normalized)) {
        merged.add(normalized);
      }
    }

    add(primaryIsrc);
    for (final track in tracks) {
      add(track.recordingId);
      for (final isrc in track.recordingIsrcs) {
        add(isrc);
      }
    }

    return List<String>.unmodifiable(merged);
  }

  static Set<String> _versionQualifiers(Track track) {
    final text = '${track.title}\n${track.album}';
    return {
      for (final entry in _alternateVersionPatterns.entries)
        if (entry.value.hasMatch(text)) entry.key,
    };
  }

  static bool _sameExplicitVersion(Track a, Track b) {
    final aVersions = _versionQualifiers(a);
    final bVersions = _versionQualifiers(b);
    if (aVersions.isEmpty && bVersions.isEmpty) return true;
    return aVersions.length == bVersions.length &&
        aVersions.containsAll(bVersions);
  }

  static String _versionKey(Track track) {
    final versions = _versionQualifiers(track).toList()..sort();
    return versions.isEmpty ? '' : ':version:${versions.join('+')}';
  }

  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    return RegExp(
          r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$',
        ).hasMatch(normalized)
        ? normalized
        : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}$').hasMatch(normalized)
        ? normalized
        : '';
  }
}

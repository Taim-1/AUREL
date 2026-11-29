import '../models/track.dart';

/// Recording identity rules shared by search, discovery and catalogue tests.
///
/// A matching MusicBrainz recording MBID is authoritative, followed by an
/// exact ISRC. Otherwise title, credited artist and a close duration must all
/// agree. Version words remain in the normalized title, so Live/Remix/Acoustic
/// releases stay distinct.
class CatalogIdentity {
  const CatalogIdentity._();

  static const int durationToleranceMs = 5000;

  /// Explicit alternate-performance markers that must stay distinct even if
  /// a provider has accidentally reused an MBID or ISRC.
  ///
  /// Remaster is intentionally not included: remaster editions commonly retain
  /// the same underlying performance and are allowed to enrich the original.
  static final Map<String, RegExp> _alternateVersionPatterns = {
    'live': RegExp(
      r'[\(\[][^)\]]*\blive\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)live(?:\s+(?:at|from|in|version|recording|session)\b.*)?$|(?:^|\s)mtv\s+unplugged\b',
      caseSensitive: false,
    ),
    'remix': RegExp(
      r'[\(\[][^)\]]*\bremixes?\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)remixes?(?:ed)?\s*$|(?:^|\s)the\s+remixes(?:\s|$)',
      caseSensitive: false,
    ),
    'acoustic': RegExp(
      r'[\(\[][^)\]]*\bacoustic\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)acoustic(?:\s+(?:version|sessions?))?\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    if (!_sameExplicitVersion(a, b)) return true;

    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'demo': RegExp(
      r'[\(\[][^)\]]*\bdemo\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)demo(?:\s+version)?\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'instrumental': RegExp(
      r'[\(\[][^)\]]*\binstrumental\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)instrumental(?:\s+version)?\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'sped_up': RegExp(
      r'[\(\[][^)\]]*\b(?:sped\s*up|speed\s*up)\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)(?:sped\s*up|speed\s*up)\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'slowed': RegExp(
      r'[\(\[][^)\]]*\bslowed(?:\s+down)?\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)slowed(?:\s+down)?\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'nightcore': RegExp(
      r'[\(\[][^)\]]*\bnightcore\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)nightcore\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    '8d': RegExp(
      r'[\(\[][^)\]]*\b8d\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)8d(?:\s+audio)?\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'cover': RegExp(
      r'[\(\[][^)\]]*\bcover\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)cover(?:\s+version)?\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'karaoke': RegExp(
      r'[\(\[][^)\]]*\bkaraoke\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)karaoke\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'radio_edit': RegExp(
      r'[\(\[][^)\]]*\bradio\s+edit\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)radio\s+edit\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'extended_mix': RegExp(
      r'[\(\[][^)\]]*\bextended\s+(?:mix|version)\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)extended\s+(?:mix|version)\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'alternate': RegExp(
      r'[\(\[][^)\]]*\b(?:alternate|alternative)\s+version\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)(?:alternate|alternative)\s+version\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'rework': RegExp(
      r'[\(\[][^)\]]*\brework\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)rework\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'bootleg': RegExp(
      r'[\(\[][^)\]]*\bbootleg\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)bootleg\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'mashup': RegExp(
      r'[\(\[][^)\]]*\bmash\s*up\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)mash\s*up\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'reverb': RegExp(
      r'[\(\[][^)\]]*\breverb\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)reverb\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'bass_boosted': RegExp(
      r'[\(\[][^)\]]*\bbass\s*boosted\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)bass\s*boosted\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'chipmunk': RegExp(
      r'[\(\[][^)\]]*\bchipmunk\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)chipmunk\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'pitch_shifted': RegExp(
      r'[\(\[][^)\]]*\bpitch\s*shifted\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)pitch\s*shifted\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'piano_version': RegExp(
      r'[\(\[][^)\]]*\bpiano\s+version\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)piano\s+version\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'orchestral_version': RegExp(
      r'[\(\[][^)\]]*\borchestral\s+version\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)orchestral\s+version\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
    'guitar_version': RegExp(
      r'[\(\[][^)\]]*\bguitar\s+version\b[^)\]]*[\)\]]|(?:^|\s[-–—|:]\s*|\s+)guitar\s+version\s*
  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}
,
      caseSensitive: false,
    ),
  };

  /// Canonical recording key. Verified cross-provider IDs are shared; when
  /// neither exists the source identity remains part of the fallback key.
  static String keyOf(Track track) {
    final mbid = _normalizeMbid(track.recordingMbid);
    if (mbid.isNotEmpty) return 'mbid:$mbid';

    final isrc = _normalizeIsrc(track.recordingId);
    if (isrc.isNotEmpty) return 'isrc:$isrc';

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

  /// Conflicting verified identifiers are a hard boundary. A weak metadata
  /// result must never bridge two groups that identify different recordings.
  static bool _hasIdentifierConflict(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();
    if (a.providerId == b.providerId && aId.isNotEmpty && aId == bId) {
      return false;
    }

    final aIsrcs = _normalizedIsrcs(a);
    final bIsrcs = _normalizedIsrcs(b);
    final bothHaveIsrcs = aIsrcs.isNotEmpty && bIsrcs.isNotEmpty;
    final sharesIsrc = aIsrcs.any(bIsrcs.contains);

    if (bothHaveIsrcs && !sharesIsrc) return true;

    final aMbid = _normalizeMbid(a.recordingMbid);
    final bMbid = _normalizeMbid(b.recordingMbid);
    final bothHaveMbid = aMbid.isNotEmpty && bMbid.isNotEmpty;

    // Any exact ISRC shared by both records may reconcile duplicate
    // catalogue MBIDs. Disjoint verified ISRC sets remain a hard boundary.
    if (bothHaveMbid && aMbid != bMbid) {
      return !sharesIsrc;
    }

    return false;
  }

  static bool matches(Track a, Track b) {
    final aId = a.id.trim();
    final bId = b.id.trim();

    // A provider's own stable track ID is authoritative even when that
    // provider omits duration and recording identifiers.
    if (a.providerId == b.providerId &&
        aId.isNotEmpty &&
        aId == bId) {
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
  /// be compatible with a new candidate, not just one member. That prevents
  /// an identifier-free result from joining two different known recordings.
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


  static String _normalizeMbid(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.length != 36) return '';
    final pattern = RegExp(
      r'^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}',
    );
    return pattern.hasMatch(normalized) ? normalized : '';
  }

  static String _normalizeIsrc(String value) {
    final normalized = value.trim().toUpperCase().replaceAll(
      RegExp(r'[^A-Z0-9]'),
      '',
    );
    // ISRC is exactly 12 characters: country (2), registrant (3),
    // year (2), and designation (5). Reject malformed IDs so a bad
    // provider field cannot collapse unrelated recordings into one group.
    return RegExp(r'^[A-Z]{2}[A-Z0-9]{3}[0-9]{7}').hasMatch(normalized) &&
            normalized.length == 12
        ? normalized
        : '';
  }
}

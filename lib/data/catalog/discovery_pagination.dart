import '../models/track.dart';
import 'catalog_identity.dart';

/// Tracks per-provider discovery progress using unique, playable recording
/// identities rather than raw response sizes.
///
/// Some catalogue APIs can return overlapping or repeated pages. Counting
/// provider rows alone would let those pages keep Home paginating forever.
class DiscoveryPagination {
  DiscoveryPagination({required this.pageSize, required this.playableSources}) {
    if (pageSize <= 0) {
      throw ArgumentError.value(pageSize, 'pageSize', 'Must be positive.');
    }
  }

  final int pageSize;
  final Set<String> playableSources;

  final Map<String, Set<String>> _seenIdentitiesBySource = {};
  final Map<String, Map<int, bool>> _pageHasMoreBySource = {};

  /// Starts a fresh discovery session, for example after a pull-to-refresh.
  void reset() {
    _seenIdentitiesBySource.clear();
    _pageHasMoreBySource.clear();
  }

  /// Returns true only when at least one eligible source returned a full
  /// page containing a recording identity not seen on an earlier page.
  ///
  /// The page result is memoized per source so cache expiry/re-fetching the
  /// same page cannot consume its identities twice and incorrectly stop a
  /// still-valid feed.
  bool hasMore(Map<String, List<Track>> sourceTracks, {required int page}) {
    if (page < 0) {
      throw ArgumentError.value(page, 'page', 'Must not be negative.');
    }

    var hasMore = false;
    for (final source in playableSources) {
      final processedPages = _pageHasMoreBySource.putIfAbsent(
        source,
        () => <int, bool>{},
      );

      final previousResult = processedPages[page];
      if (previousResult != null) {
        hasMore = hasMore || previousResult;
        continue;
      }

      final eligibleTracks = (sourceTracks[source] ?? const <Track>[])
          .where((track) => track.canPlay && track.popularityTier > 0)
          .toList(growable: false);
      final seen = _seenIdentitiesBySource.putIfAbsent(
        source,
        () => <String>{},
      );

      var foundNewIdentity = false;
      for (final track in eligibleTracks) {
        if (seen.add(CatalogIdentity.keyOf(track))) {
          foundNewIdentity = true;
        }
      }

      final sourceHasMore =
          eligibleTracks.length >= pageSize && foundNewIdentity;
      processedPages[page] = sourceHasMore;
      hasMore = hasMore || sourceHasMore;
    }

    return hasMore;
  }
}
Formatted 1 file (1 changed) in 0.01 seconds.

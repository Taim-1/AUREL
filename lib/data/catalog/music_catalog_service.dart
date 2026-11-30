import 'package:dio/dio.dart';

import '../models/track.dart';
import 'aurel_remote_catalog_service.dart';
import 'catalog_identity.dart';
import 'discovery_pagination.dart';
import 'catalog_ranking.dart';
import 'providers/apple_music_catalog_service.dart';
import 'providers/audius_service.dart';
import 'providers/jamendo_service.dart';
import 'providers/internet_archive_service.dart';
import 'providers/openverse_service.dart';
import 'providers/soundcloud_service.dart';
import 'providers/spotify_catalog_service.dart';
import 'providers/wikimedia_commons_service.dart';
import 'providers/music_brainz_service.dart';
import 'providers/lastfm_catalog_service.dart';
import 'providers/listenbrainz_catalog_service.dart';

class CatalogPage {
  const CatalogPage({
    required this.tracks,
    required this.hasMore,
    required this.sourceCounts,
    required this.sourceErrors,
  });

  final List<Track> tracks;
  final bool hasMore;
  final Map<String, int> sourceCounts;
  final Map<String, String> sourceErrors;
}

class MusicCatalogService {
  MusicCatalogService({
    required this.jamendo,
    required this.audius,
    required this.soundcloud,
    required this.spotify,
    required this.appleMusic,
    required this.openverse,
    required this.internetArchive,
    required this.wikimediaCommons,
    required this.musicBrainz,
    required this.lastFm,
    required this.listenBrainz,
    this.enableAudius = false,
    this.enableSoundCloud = false,
    this.enableSpotifyMetadata = false,
    this.enableAppleMusicMetadata = false,
    this.remoteCatalog,
  });

  final JamendoService jamendo;
  final AudiusService audius;
  final SoundCloudService soundcloud;
  final SpotifyCatalogService spotify;
  final AppleMusicCatalogService appleMusic;
  final OpenverseService openverse;
  final InternetArchiveService internetArchive;
  final WikimediaCommonsService wikimediaCommons;
  final MusicBrainzService musicBrainz;
  final LastFmCatalogService lastFm;
  final ListenBrainzCatalogService listenBrainz;
  final AurelRemoteCatalogService? remoteCatalog;

  /// Audius requires prior parent/legal-guardian permission for AUREL's
  /// current 13–17-year-old developer. Keep disabled until the guardian has
  /// reviewed the Terms and granted the required permission.
  final bool enableAudius;

  /// SoundCloud audio is disabled because its API Terms prohibit offline
  /// access/persistent downloads required by AUREL's product rule.
  final bool enableSoundCloud;
  final bool enableSpotifyMetadata;
  final bool enableAppleMusicMetadata;

  // Fetch a deeper page from high-volume providers without exceeding their
  // documented per-request limits.
  static const pageSize = 50;

  // Track unique playable recordings per source across sequential discovery
  // pages. This prevents a provider repeating a full page from creating an
  // endless Home feed.
  late final DiscoveryPagination _discoveryPagination = DiscoveryPagination(
    pageSize: pageSize,
    playableSources: const {
      'Internet Archive discovery',
      'Open audio discovery',
    },
  );

  // Search text fields can emit several near-identical requests while the
  // user is typing. A short in-memory cache avoids repeated provider fan-out.
  final Map<String, _CatalogCacheEntry> _pageCache = {};

  bool _isProviderEnabled(Track candidate) {
    switch (candidate.providerId.toLowerCase()) {
      case 'audius':
      case 'openverse':
        return false;
      case 'internet_archive':
      case 'wikimedia_commons':
        return true;
      default:
        return false;
    }
  }

  /// Whether this recording has an eligible source that is permitted to play.
  bool hasPlayableSource(Track track) =>
      <Track>[track, ...track.alternatives].any(
        (candidate) => _isProviderEnabled(candidate) && candidate.canPlay,
      );

  /// Whether this recording has an eligible source for a full offline copy.
  bool hasDownloadableSource(Track track) =>
      <Track>[track, ...track.alternatives].any(
        (candidate) =>
            _isProviderEnabled(candidate) && candidate.canDownloadDirectly,
      );

  CatalogPage? _readCache(String key, CancelToken? cancelToken) {
    if (cancelToken?.isCancelled ?? false) {
      throw DioException(
        requestOptions: RequestOptions(path: 'catalog-cache'),
        type: DioExceptionType.cancel,
        message: 'Catalogue request cancelled.',
      );
    }
    final entry = _pageCache[key];
    if (entry == null) return null;
    if (!entry.expiresAt.isAfter(DateTime.now())) {
      _pageCache.remove(key);
      return null;
    }
    return entry.page;
  }

  /// Drops only Home/Discover pages and resets its pagination session.
  ///
  /// Search results remain cached because refreshing discovery must not
  /// invalidate unrelated searches.
  void clearDiscoveryCache() {
    _pageCache.removeWhere((key, _) => key.startsWith('discover:'));
    _discoveryPagination.reset();
  }

  /// Drops cached pages and resets the in-memory discovery cursor state.
  void clearCache() {
    _pageCache.clear();
    _discoveryPagination.reset();
  }

  void _writeCache(String key, CatalogPage page) {
    // Last.fm's API licence sets a strict data-storage cap and requires
    // caching to respect its response headers. Do not place Last.fm records
    // (including merged alternatives) in AUREL's generic catalogue cache.
    final containsLastFmData = page.tracks.any(
      (track) =>
          track.providerId == 'lastfm' ||
          track.alternatives.any(
            (alternative) => alternative.providerId == 'lastfm',
          ),
    );
    if (containsLastFmData) return;

    // Bound the cache so long sessions cannot accumulate unbounded results.
    if (_pageCache.length >= 30 && !_pageCache.containsKey(key)) {
      _pageCache.remove(_pageCache.keys.first);
    }
    final lifetime = page.sourceErrors.isEmpty
        ? const Duration(minutes: 4)
        : const Duration(seconds: 30);
    _pageCache[key] = _CatalogCacheEntry(page, DateTime.now().add(lifetime));
  }

  Future<CatalogPage> search(
    String query, {
    int page = 0,
    CancelToken? cancelToken,
  }) async {
    final normalized = query.trim();
    if (normalized.isEmpty) {
      return const CatalogPage(
        tracks: [],
        hasMore: false,
        sourceCounts: {},
        sourceErrors: {},
      );
    }
    final cacheKey = 'search:${normalized.toLowerCase()}:$page';
    final cached = _readCache(cacheKey, cancelToken);
    if (cached != null) return cached;

    final offset = page * pageSize;
    final collected = await _collect([
      if (enableAudius)
        _SourceRequest(
          'Audius',
          () => audius.search(
            normalized,
            limit: pageSize,
            offset: offset,
            cancelToken: cancelToken,
          ),
        ),
      if (enableSoundCloud)
        _SourceRequest(
          'SoundCloud',
          () => soundcloud.search(
            normalized,
            limit: pageSize,
            offset: offset,
            cancelToken: cancelToken,
          ),
        ),
      if (enableSpotifyMetadata)
        _SourceRequest(
          'Spotify',
          () => spotify.search(
            normalized,
            limit: 10,
            offset: page * 10,
            cancelToken: cancelToken,
          ),
        ),
      if (enableAppleMusicMetadata)
        _SourceRequest(
          'Apple Music',
          () => appleMusic.search(
            normalized,
            limit: 15,
            offset: page * 15,
            cancelToken: cancelToken,
          ),
        ),
      _SourceRequest(
        'Openverse',
        () => openverse.search(
          normalized,
          page: page + 1,
          pageSize: 20,
          cancelToken: cancelToken,
        ),
      ),
      _SourceRequest(
        'Internet Archive',
        () => internetArchive.search(
          normalized,
          page: page,
          pageSize: 20,
          cancelToken: cancelToken,
        ),
      ),
      if (lastFm.isConfigured)
        _SourceRequest(
          'Last.fm discovery',
          () => lastFm.search(
            normalized,
            limit: pageSize,
            page: page + 1,
            cancelToken: cancelToken,
          ),
        ),
      if (lastFm.isConfigured)
        _SourceRequest(
          'Last.fm artist catalogue',
          () => lastFm.searchArtistTopTracks(
            normalized,
            limit: pageSize,
            page: page + 1,
            cancelToken: cancelToken,
          ),
        ),
      if (remoteCatalog?.isConfigured ?? false)
        _SourceRequest(
          'AUREL Cloud Index',
          () => remoteCatalog!.search(
            normalized,
            page: page,
            limit: pageSize,
            cancelToken: cancelToken,
          ),
        ),
      _SourceRequest(
        'Recording metadata',
        () => musicBrainz.search(
          normalized,
          limit: 25,
          offset: page * 25,
          cancelToken: cancelToken,
        ),
      ),
      _SourceRequest(
        'Open audio',
        () => wikimediaCommons.search(
          normalized,
          page: page,
          cancelToken: cancelToken,
        ),
      ),
    ]);
    final mergedPage = _buildPage(collected);
    final result = CatalogPage(
      tracks: mergedPage.tracks,
      hasMore:
          mergedPage.hasMore ||
          (remoteCatalog?.hasMoreAfterPage(normalized, page) ?? false),
      sourceCounts: mergedPage.sourceCounts,
      sourceErrors: mergedPage.sourceErrors,
    );
    _writeCache(cacheKey, result);
    return result;
  }

  Future<CatalogPage> discover({int page = 0, CancelToken? cancelToken}) async {
    final cacheKey = 'discover:$page';
    final cached = _readCache(cacheKey, cancelToken);
    if (cached != null) return cached;

    if (page == 0) _discoveryPagination.reset();

    final offset = page * pageSize;
    // Default discovery is intentionally popularity-first. Broad open-audio
    // indexes remain available for exact user searches, but are not allowed
    // to flood Home/Discover with obscure long-tail recordings.
    final collected = await _collect([
      if (enableAudius)
        _SourceRequest(
          'Audius',
          () => audius.trending(
            limit: pageSize,
            offset: offset,
            cancelToken: cancelToken,
          ),
        ),
      _SourceRequest(
        'Openverse discovery',
        () => openverse.search(
          'music',
          page: page + 1,
          pageSize: 20,
          cancelToken: cancelToken,
        ),
      ),
      _SourceRequest(
        'Internet Archive discovery',
        () => internetArchive.search(
          'music',
          page: page,
          pageSize: 20,
          cancelToken: cancelToken,
        ),
      ),
      _SourceRequest(
        'Open audio discovery',
        () => wikimediaCommons.search(
          'music',
          page: page,
          cancelToken: cancelToken,
        ),
      ),
      _SourceRequest(
        'ListenBrainz global charts',
        () => listenBrainz.sitewideTopRecordings(
          count: pageSize,
          offset: offset,
          cancelToken: cancelToken,
        ),
      ),
      if (lastFm.isConfigured)
        _SourceRequest(
          'Last.fm charts',
          () => lastFm.topTracks(
            limit: pageSize,
            page: page + 1,
            cancelToken: cancelToken,
          ),
        ),
      if (remoteCatalog?.isConfigured ?? false)
        _SourceRequest(
          'AUREL Remote Popularity',
          () => remoteCatalog!.popular(
            window: 'all_time',
            page: page,
            limit: pageSize,
            cancelToken: cancelToken,
          ),
        ),
    ]);
    final pageResult = _buildPage(collected);
    // A metadata-ranked canonical record can still have an independently
    // verified, downloadable Commons/Archive copy in its alternatives.
    // Keep that record discoverable without allowing unsupported audio.
    final popularityRanked = pageResult.tracks
        .where(hasPlayableSource)
        .toList(growable: false);
    final result = CatalogPage(
      tracks: popularityRanked,
      hasMore:
          _discoveryPagination.hasMore({
            for (final entry in collected.sources.entries)
              entry.key: entry.value.tracks,
          }, page: page) ||
          (remoteCatalog?.hasMoreAfterPopularPage('all_time', page) ?? false),
      sourceCounts: pageResult.sourceCounts,
      sourceErrors: pageResult.sourceErrors,
    );
    _writeCache(cacheKey, result);
    return result;
  }

  Future<List<Track>> prepareQueue(
    List<Track> tracks, {
    String? requiredTrackId,
  }) async {
    final output = <Track>[];
    for (final track in tracks) {
      final hasPlayableAlternative = track.alternatives.any(
        (alternative) => alternative.canPlay,
      );
      if (!track.canPlay && !hasPlayableAlternative) continue;
      try {
        output.add(await prepareTrack(track));
      } catch (_) {
        // An unavailable recording must not block the rest of the queue.
        // The specifically selected track remains strict and reports failure.
        if (track.id == requiredTrackId) rethrow;
      }
    }
    return output;
  }

  /// Tries same-recording copies in AUREL priority order. Alternatives were
  /// grouped by recording identity before this method is called, so fallback
  /// can never silently switch to a different song, remix or live version.
  Future<Track> prepareTrack(Track track) async {
    // AUREL-managed downloads are already authorized local files. Never ask
    // an online provider for a token while playing a saved offline copy.
    if (track.isLocal && track.canPlay) return track;

    final candidates = <Track>[
      track,
      ...track.alternatives,
    ].where(
      (candidate) =>
          _isProviderEnabled(candidate) && candidate.canPlay,
    );

    Object? lastError;
    final attemptedSources = <String>{};
    for (final candidate in candidates) {
      final sourceKey = CatalogIdentity.providerKeyOf(candidate);
      if (!attemptedSources.add(sourceKey)) continue;

      try {
        final prepared = candidate.isLocal && candidate.canPlay
            ? candidate
            : candidate.providerId == 'audius'
            ? await audius.prepareForPlayback(candidate)
            : candidate;
        final preparedSourceKey = CatalogIdentity.providerKeyOf(prepared);

        // Only remove the source that was prepared successfully. Sources that
        // failed authorization remain attached as possible playback fallbacks.
        final remaining = track.alternatives
            .where(
              (alternative) =>
                  CatalogIdentity.providerKeyOf(alternative) !=
                  preparedSourceKey,
            )
            .toList(growable: false);
        return prepared.copyWith(id: track.id, alternatives: remaining);
      } catch (error) {
        lastError = error;
      }
    }

    if (lastError != null) {
      throw CatalogPlaybackException(
        'The preferred source and its eligible alternatives could not '
        'prepare this recording: $lastError',
      );
    }
    throw const CatalogPlaybackException(
      'This recording is listed in the AUREL catalogue, but an '
      'authorized in-app audio stream is not available.',
    );
  }

  /// Prepares authorization for an allowed offline copy independently of
  /// streaming eligibility. Some providers permit downloads for tracks that
  /// are not available as live streams.
  Future<Track> prepareTrackForDownload(Track track) async {
    final candidates = <Track>[
      track,
      ...track.alternatives,
    ].where(
      (candidate) =>
          _isProviderEnabled(candidate) && candidate.canDownloadDirectly,
    );

    Object? lastError;
    final attemptedSources = <String>{};
    for (final candidate in candidates) {
      final sourceKey = CatalogIdentity.providerKeyOf(candidate);
      if (!attemptedSources.add(sourceKey)) continue;
      try {
        final prepared = candidate.providerId == 'audius'
            ? await audius.prepareForDownload(candidate)
            : candidate;
        final preparedSourceKey = CatalogIdentity.providerKeyOf(prepared);
        final remaining = track.alternatives
            .where(
              (alternative) =>
                  CatalogIdentity.providerKeyOf(alternative) !=
                  preparedSourceKey,
            )
            .toList(growable: false);
        return prepared.copyWith(id: track.id, alternatives: remaining);
      } catch (error) {
        lastError = error;
      }
    }

    if (lastError != null) {
      throw CatalogPlaybackException(
        'No permitted download source could prepare this recording: $lastError',
      );
    }
    throw const CatalogPlaybackException(
      'Offline download is not permitted for this recording.',
    );
  }

  Future<_CollectedSources> _collect(List<_SourceRequest> requests) async {
    final tasks = requests.map((request) async {
      try {
        final tracks = await request.load();
        return MapEntry(request.name, _SourceResult.success(tracks));
      } catch (error) {
        if (error is DioException && error.type == DioExceptionType.cancel) {
          rethrow;
        }
        return MapEntry(
          request.name,
          _SourceResult.failure(
            error.toString().replaceFirst('Exception: ', ''),
          ),
        );
      }
    });
    final entries = await Future.wait(tasks);
    return _CollectedSources({
      for (final entry in entries) entry.key: entry.value,
    });
  }

  CatalogPage _buildPage(_CollectedSources results) {
    final sourceCounts = <String, int>{
      for (final entry in results.sources.entries)
        entry.key: entry.value.tracks.length,
    };
    final sourceErrors = <String, String>{
      for (final entry in results.sources.entries)
        if (entry.value.error != null) entry.key: entry.value.error!,
    };

    final allTracks = results.sources.values
        .expand((result) => result.tracks)
        .where((track) => track.id.isNotEmpty)
        .toList(growable: false);

    // Group by verified recording identity, not rounded duration buckets.
    final groups = CatalogIdentity.group(allTracks);

    final ranked = <Track>[];
    for (final group in groups) {
      final best = [...group]..sort(CatalogRanking.compare);
      final selected = best.first;
      final sources = best
          .map((track) => track.providerName)
          .toSet()
          .toList(growable: false);

      // Metadata catalogues can improve a playable recording's presentation,
      // but must never replace its stream, download rights or attribution.
      final artwork = best
          .firstWhere(
            (track) => track.artworkUrl.trim().isNotEmpty,
            orElse: () => selected,
          )
          .artworkUrl;
      final album = best
          .firstWhere(
            (track) => track.album.trim().isNotEmpty,
            orElse: () => selected,
          )
          .album;
      final duration = best
          .firstWhere((track) => track.durationMs > 0, orElse: () => selected)
          .durationMs;
      final recordingIsrcs = CatalogIdentity.mergeIsrcs(
        best,
        primaryIsrc: selected.recordingId,
      );
      final recordingId = recordingIsrcs.isEmpty ? '' : recordingIsrcs.first;
      final recordingMbid = best
          .firstWhere(
            (track) => track.recordingMbid.trim().isNotEmpty,
            orElse: () => selected,
          )
          .recordingMbid;
      var strongestEvidence = selected;
      for (final candidate in best.skip(1)) {
        if (CatalogRanking.comparePopularityEvidence(
              candidate,
              strongestEvidence,
            ) <
            0) {
          strongestEvidence = candidate;
        }
      }

      ranked.add(
        selected.copyWith(
          artworkUrl: selected.artworkUrl.trim().isEmpty
              ? artwork
              : selected.artworkUrl,
          album: selected.album.trim().isEmpty ? album : selected.album,
          durationMs: selected.durationMs > 0 ? selected.durationMs : duration,
          recordingId: recordingId,
          recordingIsrcs: recordingIsrcs,
          recordingMbid: selected.recordingMbid.trim().isEmpty
              ? recordingMbid
              : selected.recordingMbid,
          popularityScore: strongestEvidence.popularityScore,
          popularityTier: strongestEvidence.popularityTier,
          popularityRank: strongestEvidence.popularityRank,
          popularitySource: strongestEvidence.popularitySource,
          popularityChart: strongestEvidence.popularityChart,
          popularityScope: strongestEvidence.popularityScope,
          matchedSources: sources,
          alternatives: best.skip(1).toList(growable: false),
        ),
      );
    }

    ranked.sort(CatalogRanking.compareForDisplay);
    final playable = ranked.where((track) => track.canPlay).toList();
    final metadataOnly = ranked.where((track) => !track.canPlay).toList();

    // Playable matches are always preferred. Commercial and community
    // metadata indexes remain discoverable without inventing an audio stream.
    final ordered = [...playable, ...metadataOnly];
    final pageThresholds = <String, int>{
      'Audius': pageSize,
      'Openverse discovery': 20,
      'Internet Archive discovery': 20,
      'Open audio discovery': 20,
      'SoundCloud': pageSize,
      'Spotify': 10,
      'Apple Music': 15,
      'Openverse': 20,
      'Internet Archive': 20,
      'Open audio': 20,
      'Recording metadata': 25,
      'AUREL Cloud Index': pageSize,
      'Last.fm discovery': pageSize,
      'Last.fm artist catalogue': pageSize,
      'Last.fm charts': pageSize,
      'AUREL Remote Popularity': pageSize,
      'ListenBrainz global charts': pageSize,
    };
    final hasMore = results.sources.entries.any(
      (entry) =>
          entry.value.tracks.length >= (pageThresholds[entry.key] ?? pageSize),
    );

    return CatalogPage(
      tracks: ordered,
      hasMore: hasMore,
      sourceCounts: sourceCounts,
      sourceErrors: sourceErrors,
    );
  }
}

class CatalogPlaybackException implements Exception {
  const CatalogPlaybackException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _SourceRequest {
  const _SourceRequest(this.name, this.load);

  final String name;
  final Future<List<Track>> Function() load;
}

class _SourceResult {
  const _SourceResult._(this.tracks, this.error);

  factory _SourceResult.success(List<Track> tracks) =>
      _SourceResult._(tracks, null);

  factory _SourceResult.failure(String error) =>
      _SourceResult._(const [], error);

  final List<Track> tracks;
  final String? error;
}

class _CollectedSources {
  const _CollectedSources(this.sources);

  final Map<String, _SourceResult> sources;
}

class _CatalogCacheEntry {
  const _CatalogCacheEntry(this.page, this.expiresAt);

  final CatalogPage page;
  final DateTime expiresAt;
}

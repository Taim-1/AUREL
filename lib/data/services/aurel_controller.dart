import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../models/lyrics_document.dart';
import '../models/music_playlist.dart';
import '../models/track.dart';
import '../catalog/aurel_remote_catalog_service.dart';
import '../catalog/catalog_identity.dart';
import '../catalog/catalog_ranking.dart';
import '../catalog/local_track_priority.dart';
import '../repositories/library_repository.dart';
import 'aurel_account_service.dart';
import 'cloud_track_codec.dart';
import 'download_service.dart';
import '../catalog/music_catalog_service.dart';
import 'lyrics_service.dart';
import 'library_collection_service.dart';
import 'playback_controller.dart';

class AurelController extends ChangeNotifier {
  bool _disposed = false;

  void _notifySafely() {
    if (!_disposed) super.notifyListeners();
  }

  AurelController({
    required this.repository,
    required this.downloads,
    required this.playback,
    required this.lyrics,
    required this.account,
    required this.catalog,
  }) {
    playback.setFallbackResolver((candidate) {
      if (offlineMode && !_isTrustedDownload(candidate)) {
        throw const PlaybackException(
          'Only verified AUREL downloads can play in Offline mode.',
        );
      }
      return catalog.prepareTrack(candidate);
    });
    playback.addListener(_onPlaybackChanged);
  }

  String? _lastHistoryTrackId;

  List<Track> _sanitizeLibraryTracks(Iterable<Track> tracks) =>
      List<Track>.unmodifiable(
        tracks.map((track) => CloudTrackCodec.fromCloudJson(track.toJson())),
      );

  List<MusicPlaylist> _sanitizeLibraryPlaylists(
    Iterable<MusicPlaylist> source,
  ) => List<MusicPlaylist>.unmodifiable(
    source.map(
      (playlist) =>
          playlist.copyWith(tracks: _sanitizeLibraryTracks(playlist.tracks)),
    ),
  );

  void _onPlaybackChanged() {
    if (_disposed) return;
    final track = playback.currentTrack;
    final trackId = track?.id;
    if (trackId != _lyricsTrackId) {
      unawaited(loadLyricsForCurrentTrack());
    }
    if (track != null && trackId != _lastHistoryTrackId) {
      unawaited(_recordRecentlyPlayed(track));
    }
    _notifySafely();
  }

  Future<void> _recordRecentlyPlayed(Track track) async {
    if (_disposed) return;
    if (_lastHistoryTrackId == track.id &&
        recentlyPlayed.isNotEmpty &&
        recentlyPlayed.first.id == track.id) {
      return;
    }
    _lastHistoryTrackId = track.id;
    recentlyPlayed = [
      track,
      ...recentlyPlayed.where((item) => item.id != track.id),
    ].take(100).toList(growable: false);
    await repository.saveRecentlyPlayed(recentlyPlayed);
    if (_disposed) return;
    try {
      await syncCloudRecentlyPlayed();
    } catch (error) {
      cloudSyncError = error.toString().replaceFirst('Exception: ', '');
    }
    _notifySafely();
  }

  Future<void> loadLyricsForCurrentTrack({bool forceRefresh = false}) async {
    final track = playback.currentTrack;
    if (track == null) {
      _lyricsRequestGeneration++;
      _lyricsTrackId = null;
      currentLyrics = null;
      isLoadingLyrics = false;
      lyricsError = null;
      _notifySafely();
      return;
    }
    if (!forceRefresh && _lyricsTrackId == track.id) return;

    final generation = ++_lyricsRequestGeneration;
    _lyricsTrackId = track.id;
    currentLyrics = null;
    lyricsError = null;
    isLoadingLyrics = true;
    _notifySafely();

    try {
      final document = await lyrics.fetchFor(
        track,
        forceRefresh: forceRefresh,
        allowNetwork: !offlineMode,
      );
      if (generation != _lyricsRequestGeneration) return;
      currentLyrics = document;
      if (document == null) {
        lyricsError = 'Lyrics are not available for this track yet.';
      }
    } catch (error) {
      if (generation != _lyricsRequestGeneration) return;
      lyricsError = error.toString().replaceFirst('Exception: ', '');
    } finally {
      if (generation == _lyricsRequestGeneration) {
        isLoadingLyrics = false;
        _notifySafely();
      }
    }
  }

  final LibraryRepository repository;
  final DownloadService downloads;
  final PlaybackController playback;
  final LyricsService lyrics;
  final AurelAccountService account;
  final MusicCatalogService catalog;
  AurelCatalogStats? catalogStats;
  bool isLoadingCatalogStats = false;
  String? catalogStatsError;
  int _catalogStatsGeneration = 0;
  CancelToken? _catalogStatsCancelToken;

  bool get isRemoteCatalogConfigured =>
      catalog.remoteCatalog?.isConfigured ?? false;

  Map<String, String> sourceErrors = const {};
  Map<String, int> sourceCounts = const {};

  String? cloudSyncError;
  String? _activeLibraryUid;

  // Cloud saves are serialized. Every queued operation reads the latest
  // in-memory collections when it starts, so rapid edits cannot be replayed
  // out of order and restore operations cannot leave older snapshots last.
  Future<void> _cloudSyncTail = Future<void>.value();
  int _cloudSyncRevision = 0;
  bool _accountDeletionInProgress = false;

  List<Track> discoverTracks = [];
  List<Track> searchResults = [];
  List<Track> favoriteTracks = [];
  List<Track> downloadedTracks = [];
  final Map<String, Track> activeDownloads = {};
  final Map<String, double?> downloadProgress = {};
  final Map<String, CancelToken> _downloadTokens = {};
  List<Track> recentlyPlayed = [];
  List<Track> previouslyDownloadedTracks = [];
  List<MusicPlaylist> playlists = [];
  bool offlineMode = false;

  LyricsDocument? currentLyrics;
  bool isLoadingLyrics = false;
  String? lyricsError;
  String? _lyricsTrackId;
  int _lyricsRequestGeneration = 0;

  bool isLoadingDiscover = false;
  bool isLoadingMoreDiscover = false;
  bool hasMoreDiscover = true;
  bool isSearching = false;
  bool isLoadingMoreSearch = false;
  bool hasMoreSearch = false;

  String? discoverError;
  String? searchError;
  String? searchMoreError;
  String searchQuery = '';
  int _discoverOffset = 0;
  int _searchOffset = 0;
  int _discoverGeneration = 0;
  int _searchGeneration = 0;
  CancelToken? _discoverCancelToken;
  CancelToken? _searchCancelToken;
  int selectedTab = 0;

  /// Loads only the server's measured bounded-index statistics. This call
  /// never downloads catalogue rows or treats the project target as a count.
  Future<void> refreshCatalogStats() async {
    if (offlineMode) {
      ++_catalogStatsGeneration;
      _catalogStatsCancelToken?.cancel('Offline mode enabled');
      _catalogStatsCancelToken = null;
      isLoadingCatalogStats = false;
      catalogStatsError =
          'Catalogue statistics are unavailable in Offline mode.';
      _notifySafely();
      return;
    }

    final remote = catalog.remoteCatalog;
    if (remote == null || !remote.isConfigured) {
      ++_catalogStatsGeneration;
      _catalogStatsCancelToken?.cancel('Remote catalogue is not configured');
      _catalogStatsCancelToken = null;
      catalogStats = null;
      isLoadingCatalogStats = false;
      catalogStatsError = null;
      _notifySafely();
      return;
    }

    _catalogStatsCancelToken?.cancel(
      'A newer catalogue statistics request started',
    );
    final cancelToken = CancelToken();
    _catalogStatsCancelToken = cancelToken;
    final generation = ++_catalogStatsGeneration;
    isLoadingCatalogStats = true;
    catalogStatsError = null;
    _notifySafely();
    try {
      final stats = await remote.stats(cancelToken: cancelToken);
      if (generation != _catalogStatsGeneration || _disposed) return;
      catalogStats = stats;
    } catch (error) {
      if (generation != _catalogStatsGeneration || _disposed) return;
      catalogStatsError = error.toString().replaceFirst('Exception: ', '');
    } finally {
      if (generation == _catalogStatsGeneration && !_disposed) {
        isLoadingCatalogStats = false;
        if (identical(_catalogStatsCancelToken, cancelToken)) {
          _catalogStatsCancelToken = null;
        }
        _notifySafely();
      }
    }
  }

  Future<void> initialize() async {
    await lyrics.initialize();
    await repository.setAccountScope(account.currentUser?.uid);
    _activeLibraryUid = account.currentUser?.uid;
    favoriteTracks = _sanitizeLibraryTracks(await repository.loadFavorites());

    // Restore only files that still exist inside AUREL's private directory
    // and pass an audio-signature check. Invalid entries are dropped.
    final savedDownloads = await repository.loadDownloads();
    downloadedTracks = await downloads.validateSavedDownloads(savedDownloads);
    await repository.saveDownloads(downloadedTracks);

    recentlyPlayed = _sanitizeLibraryTracks(
      await repository.loadRecentlyPlayed(),
    );
    previouslyDownloadedTracks = _sanitizeLibraryTracks(
      await repository.loadDownloadHistory(),
    );
    playlists = _sanitizeLibraryPlaylists(await repository.loadPlaylists());
    await repository.saveFavorites(favoriteTracks);
    await repository.saveRecentlyPlayed(recentlyPlayed);
    await repository.saveDownloadHistory(previouslyDownloadedTracks);
    await repository.savePlaylists(playlists);

    // Keep the user's offline preference only when at least one valid local
    // recording is available on this device.
    offlineMode =
        await repository.loadOfflineMode() && downloadedTracks.isNotEmpty;
    await repository.saveOfflineMode(offlineMode);
    if (account.isSignedIn && !offlineMode) {
      await restoreCloudLibrary();
    }
    _notifySafely();
    if (!offlineMode) {
      unawaited(refreshCatalogStats());
      await refreshDiscover();
    }
  }

  Future<void> restoreCloudLibrary() async {
    // Keep Offline mode genuinely local: do not read cloud collections until
    // the user explicitly returns online. Local edits are merged on reconnect.
    if (offlineMode) return;

    final userId = account.currentUser?.uid;
    if (userId == null) return;
    if (account.isDeletionPending) {
      cloudSyncError =
          'Account deletion is pending. Retry Delete AUREL account to finish.';
      _notifySafely();
      return;
    }

    // Switch the local namespace before reading collections so accounts
    // signing in on the same device never inherit one another's library.
    if (_activeLibraryUid != userId) {
      await repository.setAccountScope(userId);
      favoriteTracks = _sanitizeLibraryTracks(await repository.loadFavorites());
      recentlyPlayed = _sanitizeLibraryTracks(
        await repository.loadRecentlyPlayed(),
      );
      previouslyDownloadedTracks = _sanitizeLibraryTracks(
        await repository.loadDownloadHistory(),
      );
      playlists = _sanitizeLibraryPlaylists(await repository.loadPlaylists());
      await repository.saveFavorites(favoriteTracks);
      await repository.saveRecentlyPlayed(recentlyPlayed);
      await repository.savePlaylists(playlists);
      _activeLibraryUid = userId;
    }

    try {
      final cloud = await account.loadCloudLibrary();
      if (cloud == null) {
        await syncCloudLibrary();
        return;
      }

      favoriteTracks = _appendUnique(favoriteTracks, cloud.favorites);
      recentlyPlayed = _appendUnique(
        recentlyPlayed,
        cloud.recentlyPlayed,
      ).take(100).toList(growable: false);
      previouslyDownloadedTracks = _appendUnique(
        previouslyDownloadedTracks,
        cloud.downloadHistory,
      ).take(500).toList(growable: false);

      final mergedPlaylists = <String, MusicPlaylist>{
        for (final playlist in cloud.playlists) playlist.id: playlist,
        for (final playlist in playlists) playlist.id: playlist,
      };
      playlists = mergedPlaylists.values.toList(growable: false);

      await repository.saveFavorites(favoriteTracks);
      await repository.saveRecentlyPlayed(recentlyPlayed);
      await repository.saveDownloadHistory(previouslyDownloadedTracks);
      await repository.savePlaylists(playlists);
      await syncCloudLibrary();
    } catch (error) {
      cloudSyncError = error.toString().replaceFirst('Exception: ', '');
    }
    _notifySafely();
  }

  Future<void> syncCloudLibrary() {
    final accountUid = account.currentUser?.uid;
    if (offlineMode || accountUid == null || account.isDeletionPending) {
      return Future<void>.value();
    }

    return _enqueueCloudWrite(accountUid, () {
      return account.saveCloudLibrary(
        favorites: List<Track>.unmodifiable(favoriteTracks),
        playlists: List<MusicPlaylist>.unmodifiable(playlists),
        recentlyPlayed: List<Track>.unmodifiable(recentlyPlayed),
        downloadHistory: List<Track>.unmodifiable(previouslyDownloadedTracks),
      );
    });
  }

  Future<void> syncCloudFavorites() {
    final accountUid = account.currentUser?.uid;
    if (accountUid == null) return Future<void>.value();

    return _enqueueCloudWrite(accountUid, () {
      return account.saveCloudFavorites(
        List<Track>.unmodifiable(favoriteTracks),
      );
    });
  }

  Future<void> syncCloudPlaylist(String playlistId) {
    final accountUid = account.currentUser?.uid;
    if (accountUid == null) return Future<void>.value();

    return _enqueueCloudWrite(accountUid, () {
      final index = playlists.indexWhere(
        (playlist) => playlist.id == playlistId,
      );
      if (index < 0) return account.deleteCloudPlaylist(playlistId);
      return account.saveCloudPlaylist(playlists[index], sortOrder: index);
    });
  }

  /// History changes are frequent, so they update only the compact history
  /// document instead of rewriting favorites and every playlist on each song.
  Future<void> syncCloudRecentlyPlayed() {
    final accountUid = account.currentUser?.uid;
    if (accountUid == null) return Future<void>.value();

    return _enqueueCloudWrite(accountUid, () {
      return account.saveCloudRecentlyPlayed(
        List<Track>.unmodifiable(recentlyPlayed),
      );
    });
  }

  Future<void> _enqueueCloudWrite(
    String accountUid,
    Future<void> Function() write,
  ) {
    if (offlineMode ||
        _accountDeletionInProgress ||
        account.isDeletionPending) {
      return Future<void>.value();
    }

    final revision = ++_cloudSyncRevision;
    final operation = _cloudSyncTail.then((_) async {
      // Drop queued writes when deletion begins or the Firebase identity changes.
      if (offlineMode ||
          _accountDeletionInProgress ||
          account.isDeletionPending ||
          revision != _cloudSyncRevision ||
          account.currentUser?.uid != accountUid) {
        return;
      }

      await write();
      if (revision == _cloudSyncRevision) cloudSyncError = null;
      _notifySafely();
    });

    _cloudSyncTail = operation.catchError((Object error) {
      if (revision == _cloudSyncRevision) {
        cloudSyncError = error.toString().replaceFirst('Exception: ', '');
      }
      _notifySafely();
    });

    return operation;
  }

  /// Coordinates account deletion with any queued Firestore library writes.
  /// The account service re-authenticates, clears cloud documents, then deletes
  /// the Firebase Auth identity. A failed delete never silently signs out.
  Future<void> deleteAccount({String? currentPassword}) async {
    if (_accountDeletionInProgress) {
      throw StateError('AUREL account deletion is already in progress.');
    }

    _accountDeletionInProgress = true;
    ++_cloudSyncRevision;
    _notifySafely();
    try {
      await _cloudSyncTail;
      await account.deleteAccount(currentPassword: currentPassword);
    } finally {
      // The active operation ends even when Auth deletion fails. The
      // durable account.isDeletionPending marker keeps cloud writes blocked
      // while allowing the user to retry the deletion action.
      _accountDeletionInProgress = false;
      _notifySafely();
    }
  }

  /// Removes the deleted account's cached collections while preserving the
  /// device-owned Downloads directory and its validated file index.
  Future<void> onAccountDeleted(String deletedUserId) async {
    ++_cloudSyncRevision;
    _activeLibraryUid = null;

    await repository.clearAccountData(deletedUserId);
    await repository.setAccountScope(null);

    favoriteTracks = await repository.loadFavorites();
    recentlyPlayed = await repository.loadRecentlyPlayed();
    previouslyDownloadedTracks = await repository.loadDownloadHistory();
    playlists = await repository.loadPlaylists();
    offlineMode =
        await repository.loadOfflineMode() && downloadedTracks.isNotEmpty;
    await repository.saveOfflineMode(offlineMode);

    _lastHistoryTrackId = null;
    cloudSyncError = null;
    _notifySafely();
  }

  Future<void> onAccountSignedOut() async {
    ++_cloudSyncRevision;
    _activeLibraryUid = null;
    await repository.setAccountScope(null);
    favoriteTracks = await repository.loadFavorites();
    recentlyPlayed = await repository.loadRecentlyPlayed();
    previouslyDownloadedTracks = const [];
    await repository.saveDownloadHistory(const []);
    playlists = await repository.loadPlaylists();
    _lastHistoryTrackId = null;
    cloudSyncError = null;
    _notifySafely();
  }

  void notifyAccountChanged() => _notifySafely();

  List<Track> _appendUnique(List<Track> current, List<Track> incoming) {
    // IDs are not guaranteed to be present in every metadata-only catalogue.
    // Keep source-specific copies distinct in general library collections.
    final keys = current.map(CatalogIdentity.providerKeyOf).toSet();
    return [
      ...current,
      ...incoming.where(
        (track) => keys.add(CatalogIdentity.providerKeyOf(track)),
      ),
    ];
  }

  Future<void> refreshDiscover() async {
    if (offlineMode) return;
    _discoverCancelToken?.cancel('A newer discovery request started');
    catalog.clearDiscoveryCache();
    final cancelToken = CancelToken();
    _discoverCancelToken = cancelToken;
    final generation = ++_discoverGeneration;
    isLoadingDiscover = true;
    isLoadingMoreDiscover = false;
    hasMoreDiscover = true;
    discoverError = null;
    _discoverOffset = 0;
    _notifySafely();

    try {
      final page = await catalog.discover(page: 0, cancelToken: cancelToken);
      if (generation != _discoverGeneration) return;
      discoverTracks = page.tracks;
      sourceErrors = page.sourceErrors;
      sourceCounts = page.sourceCounts;
      _discoverOffset = 1;
      hasMoreDiscover = page.hasMore;
    } catch (error) {
      if (generation == _discoverGeneration) {
        discoverError = error.toString();
      }
    } finally {
      if (generation == _discoverGeneration) {
        isLoadingDiscover = false;
        if (identical(_discoverCancelToken, cancelToken)) {
          _discoverCancelToken = null;
        }
        _notifySafely();
      }
    }
  }

  Future<void> loadMoreDiscover() async {
    if (offlineMode ||
        !hasMoreDiscover ||
        isLoadingDiscover ||
        isLoadingMoreDiscover) {
      return;
    }
    final generation = _discoverGeneration;
    final cancelToken = _discoverCancelToken ??= CancelToken();
    isLoadingMoreDiscover = true;
    discoverError = null;
    _notifySafely();

    try {
      final page = await catalog.discover(
        page: _discoverOffset,
        cancelToken: cancelToken,
      );
      if (generation != _discoverGeneration) return;
      discoverTracks = _mergeCatalogResults(discoverTracks, page.tracks);
      sourceErrors = page.sourceErrors;
      sourceCounts = page.sourceCounts;
      _discoverOffset++;
      hasMoreDiscover = page.hasMore;
    } catch (error) {
      if (generation == _discoverGeneration) {
        discoverError = error.toString();
      }
    } finally {
      if (generation == _discoverGeneration) {
        isLoadingMoreDiscover = false;
        if (identical(_discoverCancelToken, cancelToken)) {
          _discoverCancelToken = null;
        }
        _notifySafely();
      }
    }
  }

  Future<void> searchMusic(String query) => _startSearch(query);

  Future<void> searchByTag(String tag) => _startSearch(tag);

  Future<void> _startSearch(String query) async {
    _searchCancelToken?.cancel('A newer search started');
    _searchCancelToken = null;
    final normalized = query.trim();
    final generation = ++_searchGeneration;
    searchQuery = normalized;
    searchResults = [];
    _searchOffset = 0;
    hasMoreSearch = false;
    isLoadingMoreSearch = false;
    searchError = null;
    searchMoreError = null;

    if (offlineMode) {
      final localTracksById = <String, Track>{};
      for (final track in downloadedTracks) {
        localTracksById[track.id] = track;
      }
      final localTracks = localTracksById.values.toList(growable: false);
      final term = normalized.toLowerCase();
      searchResults = term.isEmpty
          ? localTracks
          : localTracks
                .where((track) {
                  final searchable =
                      '${track.title} ${track.artist} ${track.album}'
                          .toLowerCase();
                  return searchable.contains(term);
                })
                .toList(growable: false);
      hasMoreSearch = false;
      isSearching = false;
      _notifySafely();
      return;
    }

    if (normalized.isEmpty) {
      isSearching = false;
      _notifySafely();
      return;
    }

    final cancelToken = CancelToken();
    _searchCancelToken = cancelToken;
    isSearching = true;
    _notifySafely();

    try {
      final page = await catalog.search(
        normalized,
        page: 0,
        cancelToken: cancelToken,
      );
      if (generation != _searchGeneration) return;
      searchResults = page.tracks;
      sourceErrors = page.sourceErrors;
      sourceCounts = page.sourceCounts;
      _searchOffset = 1;
      hasMoreSearch = page.hasMore;
      if (searchResults.isEmpty && page.sourceErrors.length >= 7) {
        searchError =
            'Music sources are unavailable. Check your connection or account setup.';
      }
    } catch (error) {
      if (generation == _searchGeneration) {
        searchError = error.toString();
      }
    } finally {
      if (generation == _searchGeneration) {
        isSearching = false;
        if (identical(_searchCancelToken, cancelToken)) {
          _searchCancelToken = null;
        }
        _notifySafely();
      }
    }
  }

  Future<void> loadMoreSearch() async {
    if (offlineMode || !hasMoreSearch || isSearching || isLoadingMoreSearch) {
      return;
    }
    final generation = _searchGeneration;
    final query = searchQuery;
    final cancelToken = _searchCancelToken ??= CancelToken();
    isLoadingMoreSearch = true;
    searchMoreError = null;
    _notifySafely();

    try {
      final page = await catalog.search(
        query,
        page: _searchOffset,
        cancelToken: cancelToken,
      );
      if (generation != _searchGeneration) return;
      searchResults = _mergeCatalogResults(searchResults, page.tracks);
      sourceErrors = page.sourceErrors;
      sourceCounts = page.sourceCounts;
      _searchOffset++;
      hasMoreSearch = page.hasMore;
    } catch (error) {
      if (generation == _searchGeneration) {
        searchMoreError = error.toString();
      }
    } finally {
      if (generation == _searchGeneration) {
        isLoadingMoreSearch = false;
        if (identical(_searchCancelToken, cancelToken)) {
          _searchCancelToken = null;
        }
        _notifySafely();
      }
    }
  }

  List<Track> _mergeCatalogResults(List<Track> current, List<Track> incoming) {
    // Pagination must retain alternatives already found on earlier pages.
    final byProviderRecord = <String, Track>{};
    for (final track in [...current, ...incoming]) {
      byProviderRecord[CatalogIdentity.providerKeyOf(track)] = track;
      for (final alternative in track.alternatives) {
        byProviderRecord[CatalogIdentity.providerKeyOf(alternative)] =
            alternative;
      }
    }

    final groups = CatalogIdentity.group(
      byProviderRecord.values.toList(growable: false),
    );
    return groups
        .map((group) {
          final ranked = [...group]..sort(CatalogRanking.compare);
          final selected = ranked.first;
          final sources = ranked
              .expand((track) => [...track.matchedSources, track.providerName])
              .where((source) => source.trim().isNotEmpty)
              .toSet()
              .toList(growable: false);
          final artwork = ranked
              .firstWhere(
                (track) => track.artworkUrl.trim().isNotEmpty,
                orElse: () => selected,
              )
              .artworkUrl;
          final album = ranked
              .firstWhere(
                (track) => track.album.trim().isNotEmpty,
                orElse: () => selected,
              )
              .album;
          final duration = ranked
              .firstWhere(
                (track) => track.durationMs > 0,
                orElse: () => selected,
              )
              .durationMs;
          final recordingIsrcs = CatalogIdentity.mergeIsrcs(
            ranked,
            primaryIsrc: selected.recordingId,
          );
          final recordingId = recordingIsrcs.isEmpty
              ? ''
              : recordingIsrcs.first;
          final recordingMbid = ranked
              .firstWhere(
                (track) => track.recordingMbid.trim().isNotEmpty,
                orElse: () => selected,
              )
              .recordingMbid;
          var strongestEvidence = selected;
          for (final candidate in ranked.skip(1)) {
            if (CatalogRanking.comparePopularityEvidence(
                  candidate,
                  strongestEvidence,
                ) <
                0) {
              strongestEvidence = candidate;
            }
          }
          return selected.copyWith(
            artworkUrl: selected.artworkUrl.trim().isEmpty
                ? artwork
                : selected.artworkUrl,
            album: selected.album.trim().isEmpty ? album : selected.album,
            durationMs: selected.durationMs > 0
                ? selected.durationMs
                : duration,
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
            alternatives: ranked.skip(1).toList(growable: false),
          );
        })
        .toList(growable: false);
  }

  Future<void> toggleFavorite(Track track) async {
    favoriteTracks = LibraryCollectionService.toggleFavorite(
      favoriteTracks,
      track,
    );
    await repository.saveFavorites(favoriteTracks);
    await syncCloudFavorites();
    _notifySafely();
  }

  bool isFavorite(Track track) =>
      LibraryCollectionService.isFavorite(favoriteTracks, track);

  Future<void> createPlaylist(String name, {Track? initialTrack}) async {
    final normalized = name.trim();
    if (normalized.isEmpty) return;
    final playlist = MusicPlaylist(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      name: normalized,
      tracks: initialTrack == null ? [] : [initialTrack],
    );
    playlists = [...playlists, playlist];
    await repository.savePlaylists(playlists);
    await syncCloudPlaylist(playlist.id);
    _notifySafely();
  }

  Future<void> addTrackToPlaylist(String playlistId, Track track) async {
    final index = playlists.indexWhere((playlist) => playlist.id == playlistId);
    if (index < 0) return;
    final playlist = playlists[index];
    final updated = LibraryCollectionService.addTrackToPlaylist(
      playlist,
      track,
    );
    if (identical(updated, playlist)) return;
    playlists = [
      for (var i = 0; i < playlists.length; i++)
        if (i == index) updated else playlists[i],
    ];
    await repository.savePlaylists(playlists);
    await syncCloudPlaylist(playlist.id);
    _notifySafely();
  }

  Future<void> removeTrackFromPlaylist(
    String playlistId,
    String trackId, {
    String? providerId,
  }) async {
    final index = playlists.indexWhere((playlist) => playlist.id == playlistId);
    if (index < 0) return;
    final playlist = playlists[index];
    final updated = LibraryCollectionService.removeTrackFromPlaylist(
      playlist,
      trackId,
      providerId: providerId,
    );
    if (identical(updated, playlist)) return;
    playlists = [
      for (var i = 0; i < playlists.length; i++)
        if (i == index) updated else playlists[i],
    ];
    await repository.savePlaylists(playlists);
    await syncCloudPlaylist(playlist.id);
    _notifySafely();
  }

  /// Moves one exact provider entry without collapsing same-ID recordings.
  Future<void> moveTrackInPlaylist(
    String playlistId,
    Track track,
    Track relativeTrack,
  ) async {
    final playlistIndex = playlists.indexWhere(
      (playlist) => playlist.id == playlistId,
    );
    if (playlistIndex < 0) return;

    final playlist = playlists[playlistIndex];
    final tracks = playlist.tracks;
    int indexOf(Track candidate) {
      final key = LibraryCollectionService.trackKey(candidate);
      return tracks.indexWhere(
        (item) => LibraryCollectionService.trackKey(item) == key,
      );
    }

    final trackIndex = indexOf(track);
    final targetIndex = indexOf(relativeTrack);
    if (trackIndex < 0 || targetIndex < 0 || trackIndex == targetIndex) return;

    final updated = playlist.moveTrack(
      fromIndex: trackIndex,
      toIndex: targetIndex,
    );
    playlists = [
      for (var i = 0; i < playlists.length; i++)
        if (i == playlistIndex) updated else playlists[i],
    ];
    await repository.savePlaylists(playlists);
    await syncCloudPlaylist(playlist.id);
    _notifySafely();
  }

  Future<void> renamePlaylist(String playlistId, String name) async {
    final normalized = name.trim();
    if (normalized.isEmpty || normalized.length > 32) return;
    final index = playlists.indexWhere((playlist) => playlist.id == playlistId);
    if (index < 0) return;
    playlists = [
      for (var i = 0; i < playlists.length; i++)
        if (i == index)
          playlists[i].copyWith(name: normalized)
        else
          playlists[i],
    ];
    await repository.savePlaylists(playlists);
    await syncCloudPlaylist(playlistId);
    _notifySafely();
  }

  Future<void> removePlaylist(String playlistId) async {
    playlists = playlists.where((item) => item.id != playlistId).toList();
    await repository.savePlaylists(playlists);
    await syncCloudPlaylist(playlistId);
    _notifySafely();
  }

  /// Returns the app-managed local copy when the same recording has
  /// already been downloaded. The download must still point to a playable
  /// local file; stale database entries never outrank a network source.
  /// Chooses an AUREL-managed download before any online stream. Downloaded
  /// files stay inside AUREL and never become part of the device music index.
  List<Track> get _availableLocalTracks => downloadedTracks;

  bool _isTrustedDownload(Track track) => downloadedTracks.any(
    (saved) =>
        saved.id == track.id &&
        saved.localPath == track.localPath &&
        saved.isDownloaded &&
        saved.isLocal &&
        saved.canDownloadDirectly &&
        saved.canPlay,
  );

  Track _preferLocalCopy(Track track) {
    final local = LocalTrackPriority.findLocalCopy(
      track,
      _availableLocalTracks,
    );
    if (local != null) {
      return LocalTrackPriority.preferLocalCopy(track, _availableLocalTracks);
    }
    if (track.isDownloaded) {
      return Track.fromJson(track.toJson());
    }
    return track;
  }

  bool hasLocalPlayableCopy(Track track) =>
      LocalTrackPriority.findLocalCopy(track, _availableLocalTracks) != null;

  bool hasDownloadedCopy(Track track) =>
      LocalTrackPriority.findLocalCopy(
        track,
        downloadedTracks.where((saved) => saved.isDownloaded),
      ) !=
      null;

  /// Whether this recording can actually start in the current mode.
  /// Online alternatives are never advertised as playable while offline.
  bool hasPlayableSource(Track track) {
    final localCopy = hasLocalPlayableCopy(track);
    if (offlineMode) return localCopy;
    return catalog.hasPlayableSource(track) || localCopy;
  }

  bool hasDownloadableSource(Track track) =>
      !hasDownloadedCopy(track) && catalog.hasDownloadableSource(track);

  void _requireTrustedOfflineTrack(Track track, String message) {
    if (offlineMode && !_isTrustedDownload(track)) {
      throw PlaybackException(message);
    }
  }

  Future<void> _pruneQueueWhenOffline() async {
    if (!offlineMode) return;
    await playback.retainOnlyDownloadedTracks(
      downloadedTracks.where(_isTrustedDownload),
    );
  }

  Future<void> addToQueue(Track track) async {
    final selected = _preferLocalCopy(track);
    _requireTrustedOfflineTrack(
      selected,
      'Only verified AUREL downloads can be queued in Offline mode.',
    );
    final prepared = await catalog.prepareTrack(selected);
    _requireTrustedOfflineTrack(
      prepared,
      'This recording is no longer available as a verified offline download.',
    );
    await playback.addToQueue(prepared);
    await _pruneQueueWhenOffline();
  }

  Future<void> playNext(Track track) async {
    final selected = _preferLocalCopy(track);
    _requireTrustedOfflineTrack(
      selected,
      'Only verified AUREL downloads can be played next in Offline mode.',
    );
    final prepared = await catalog.prepareTrack(selected);
    _requireTrustedOfflineTrack(
      prepared,
      'This recording is no longer available as a verified offline download.',
    );
    await playback.playNext(prepared);
    await _pruneQueueWhenOffline();
  }

  Future<void> playTrack(Track track, {List<Track>? queue}) async {
    final selectedTrack = _preferLocalCopy(track);
    _requireTrustedOfflineTrack(
      selectedTrack,
      'Download this track inside AUREL before playing it in Offline mode.',
    );
    final source =
        queue ??
        (selectedTrack.isDownloaded ? downloadedTracks : discoverTracks);

    // Substitute local copies throughout the queue while preserving one
    // canonical entry per recording and its visible queue identity.
    final sourceWithSelection = <Track>[];
    var selectionInserted = false;
    for (final item in source) {
      if (item.id == track.id || CatalogIdentity.matches(item, track)) {
        if (!selectionInserted) {
          sourceWithSelection.add(selectedTrack);
          selectionInserted = true;
        }
        continue;
      }
      sourceWithSelection.add(_preferLocalCopy(item));
    }
    if (!selectionInserted) {
      sourceWithSelection.insert(0, selectedTrack);
    }

    final tracks = offlineMode
        ? sourceWithSelection
              .where((item) => item.isLocal && item.canPlay)
              .toList(growable: false)
        : sourceWithSelection;
    final prepared = await catalog.prepareQueue(
      tracks,
      requiredTrackId: selectedTrack.id,
    );
    final safePrepared = offlineMode
        ? prepared.where(_isTrustedDownload).toList(growable: false)
        : prepared;
    final selected = safePrepared.where((item) => item.id == selectedTrack.id);
    if (selected.isEmpty) {
      throw const PlaybackException(
        'This track has no authorized in-app playback source.',
      );
    }
    final playableTrack = selected.first;
    _requireTrustedOfflineTrack(
      playableTrack,
      'This recording cannot be played in Offline mode because its verified download is unavailable.',
    );
    await playback.playTrack(playableTrack, safePrepared);
    await _pruneQueueWhenOffline();
    _requireTrustedOfflineTrack(
      playableTrack,
      'Offline mode stopped playback because this track is not a verified AUREL download.',
    );
    await _recordRecentlyPlayed(playableTrack);
    _notifySafely();
  }

  Future<void> setOfflineMode(bool enabled) async {
    if (enabled && downloadedTracks.isEmpty) {
      offlineMode = false;
      await repository.saveOfflineMode(false);
      _notifySafely();
      return;
    }
    if (offlineMode == enabled) return;

    // Flip the guard before cancelling so no completion can start new work
    // while the offline transition is being persisted.
    offlineMode = enabled;
    if (enabled) {
      await _cancelNetworkActivityForOfflineMode();
    }
    await repository.saveOfflineMode(offlineMode);

    if (!offlineMode) {
      if (account.isSignedIn) {
        await restoreCloudLibrary();
      }
      unawaited(refreshCatalogStats());
      await refreshDiscover();
    }
    _notifySafely();
  }

  Future<void> _cancelNetworkActivityForOfflineMode() async {
    // Drop cloud writes that are queued but have not started yet. On reconnect,
    // restoreCloudLibrary merges local changes with the latest cloud snapshot.
    ++_cloudSyncRevision;
    ++_discoverGeneration;
    _discoverCancelToken?.cancel('Offline mode enabled');
    _discoverCancelToken = null;
    isLoadingDiscover = false;
    isLoadingMoreDiscover = false;
    hasMoreDiscover = false;
    discoverTracks = List<Track>.unmodifiable(downloadedTracks);
    discoverError = null;
    sourceErrors = const {};
    sourceCounts = {'AUREL Downloads': downloadedTracks.length};
    catalog.clearDiscoveryCache();

    _searchCancelToken?.cancel('Offline mode enabled');
    _searchCancelToken = null;
    isSearching = false;
    isLoadingMoreSearch = false;
    hasMoreSearch = false;
    searchError = null;
    searchMoreError = null;
    // Re-run the current query against verified local downloads only.
    unawaited(_startSearch(searchQuery));

    ++_catalogStatsGeneration;
    _catalogStatsCancelToken?.cancel('Offline mode enabled');
    _catalogStatsCancelToken = null;
    isLoadingCatalogStats = false;
    catalogStatsError = 'Catalogue statistics are unavailable in Offline mode.';

    ++_lyricsRequestGeneration;
    lyrics.cancelPendingRequests('Offline mode enabled');
    isLoadingLyrics = false;

    // A transfer is network activity too. Cancellation is delegated to the
    // download service, which removes partial files and never records them.
    for (final token in _downloadTokens.values.toList(growable: false)) {
      token.cancel('Offline mode enabled');
    }

    // Keep only tracks whose local files passed AUREL's download validation.
    await playback.retainOnlyDownloadedTracks(
      downloadedTracks.where(_isTrustedDownload),
    );
  }

  String _downloadOperationKey(Track track) => CatalogIdentity.keyOf(track);

  bool isDownloading(Track track) =>
      _downloadTokens.containsKey(_downloadOperationKey(track));

  double? downloadProgressFor(Track track) =>
      downloadProgress[_downloadOperationKey(track)];

  void cancelDownload(Track track) {
    _downloadTokens[_downloadOperationKey(track)]?.cancel('Cancelled by user');
  }

  /// Downloads the selected recording only after the catalogue resolves a
  /// source that independently satisfies AUREL's download-first policy.
  /// Progress is reported per recording and cancellation removes partial files.
  /// Returns null on success, otherwise a user-safe error message.
  Future<String?> downloadTrack(Track track) async {
    if (offlineMode) return 'Turn off Offline mode to download more music.';
    if (hasDownloadedCopy(track)) return null;

    final key = _downloadOperationKey(track);
    if (_downloadTokens.containsKey(key)) {
      return 'This recording is already downloading.';
    }
    if (!catalog.hasDownloadableSource(track)) {
      return 'This recording does not pass AUREL’s source and licence checks.';
    }

    final token = CancelToken();
    _downloadTokens[key] = token;
    activeDownloads[key] = track;
    downloadProgress[key] = null;
    _notifySafely();

    try {
      final authorizedSource = await catalog.prepareTrackForDownload(track);
      if (token.isCancelled) return 'Download cancelled.';

      final saved = await downloads.download(
        authorizedSource,
        cancelToken: token,
        onProgress: (received, total) {
          if (_disposed || token.isCancelled) return;
          if (total <= 0) {
            if (downloadProgress[key] != null) {
              downloadProgress[key] = null;
              _notifySafely();
            }
            return;
          }
          final next = (received / total).clamp(0.0, 1.0).toDouble();
          final previous = downloadProgress[key] ?? 0;
          if ((next - previous).abs() >= 0.01 || next >= 1) {
            downloadProgress[key] = next;
            _notifySafely();
          }
        },
      );

      downloadedTracks = [
        ...downloadedTracks.where(
          (existing) =>
              existing.id != saved.id &&
              !CatalogIdentity.matches(existing, saved),
        ),
        saved,
      ];
      await repository.saveDownloads(downloadedTracks);
      downloadProgress[key] = 1;
      _notifySafely();

      // Keep re-download metadata, never local paths or audio bytes, in the
      // account library and cloud sync.
      final historyJson = saved.toJson()
        ..['isDownloaded'] = false
        ..['localPath'] = null
        ..['streamUrl'] = ''
        ..['isPlayable'] = false
        ..['isMetadataOnly'] = true
        ..['alternatives'] = const <Map<String, dynamic>>[];
      final historyRecord = Track.fromJson(historyJson);
      previouslyDownloadedTracks = [
        historyRecord,
        ...previouslyDownloadedTracks.where(
          (item) => item.id != historyRecord.id,
        ),
      ].take(500).toList(growable: false);
      await repository.saveDownloadHistory(previouslyDownloadedTracks);
      await syncCloudLibrary();
      return null;
    } catch (error) {
      if (token.isCancelled) return 'Download cancelled.';
      return error.toString().replaceFirst('Exception: ', '');
    } finally {
      if (identical(_downloadTokens[key], token)) {
        _downloadTokens.remove(key);
        activeDownloads.remove(key);
        downloadProgress.remove(key);
      }
      _notifySafely();
    }
  }

  Future<void> removeDownload(Track track) async {
    final matches = downloadedTracks
        .where(
          (saved) =>
              saved.id == track.id || CatalogIdentity.matches(saved, track),
        )
        .toList(growable: false);
    if (matches.isEmpty) return;

    final localPaths = matches
        .map((saved) => saved.localPath?.trim() ?? '')
        .where((path) => path.isNotEmpty)
        .toSet();
    // Evict the active and upcoming queue references before deleting files.
    await playback.removeDownloadedFilesFromQueue(localPaths);

    for (final saved in matches) {
      await downloads.delete(saved);
    }
    downloadedTracks = downloadedTracks
        .where(
          (saved) =>
              !matches.any((removed) => removed.localPath == saved.localPath),
        )
        .toList(growable: false);

    // Favourites, history and playlists may still hold an older copy of the
    // downloaded Track model. Remove only its local-file marker so the item
    // returns to its own approved online source instead of a deleted path.
    Track clearLocalReference(Track item) {
      final isRemovedLocalCopy =
          item.isDownloaded &&
          item.hasLocalPlaybackUri &&
          matches.any((saved) => CatalogIdentity.matches(saved, item));
      return isRemovedLocalCopy
          ? item.copyWith(isDownloaded: false, localPath: null)
          : item;
    }

    favoriteTracks = favoriteTracks
        .map(clearLocalReference)
        .toList(growable: false);
    recentlyPlayed = recentlyPlayed
        .map(clearLocalReference)
        .toList(growable: false);
    previouslyDownloadedTracks = previouslyDownloadedTracks
        .map(clearLocalReference)
        .toList(growable: false);
    playlists = playlists
        .map(
          (playlist) => playlist.copyWith(
            tracks: playlist.tracks
                .map(clearLocalReference)
                .toList(growable: false),
          ),
        )
        .toList(growable: false);

    await repository.saveDownloads(downloadedTracks);
    await repository.saveFavorites(favoriteTracks);
    await repository.saveRecentlyPlayed(recentlyPlayed);
    await repository.saveDownloadHistory(previouslyDownloadedTracks);
    await repository.savePlaylists(playlists);

    if (downloadedTracks.isEmpty && offlineMode) {
      offlineMode = false;
      await repository.saveOfflineMode(false);
    }
    await syncCloudLibrary();
    _notifySafely();
  }

  bool get hasLyricsApiKey => lyrics.hasApiKey;

  Future<void> saveLyricsApiKey(String value) async {
    await lyrics.saveApiKey(value);
    _lyricsRequestGeneration++;
    _lyricsTrackId = null;
    currentLyrics = null;
    lyricsError = null;
    _notifySafely();
    unawaited(loadLyricsForCurrentTrack(forceRefresh: true));
  }

  Future<void> clearLyricsApiKey() async {
    await lyrics.clearApiKey();
    _lyricsRequestGeneration++;
    currentLyrics = null;
    isLoadingLyrics = false;
    lyricsError =
        'Add your Musixmatch API key in Profile to load licensed lyrics.';
    _notifySafely();
  }

  void selectTab(int index) {
    selectedTab = index;
    _notifySafely();
  }

  @override
  void dispose() {
    _disposed = true;
    _discoverCancelToken?.cancel('AUREL is closing');
    _searchCancelToken?.cancel('AUREL is closing');
    _catalogStatsCancelToken?.cancel('AUREL is closing');
    lyrics.cancelPendingRequests('AUREL is closing');
    for (final token in _downloadTokens.values) {
      token.cancel('AUREL is closing');
    }
    playback.removeListener(_onPlaybackChanged);
    playback.dispose();
    super.dispose();
  }
}

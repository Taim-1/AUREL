class Track {
  const Track({
    required this.id,
    required this.title,
    required this.artist,
    this.album = '',
    this.artworkUrl = '',
    this.streamUrl = '',
    this.downloadUrl = '',
    this.licenseUrl = '',
    this.durationMs = 0,
    this.popularityScore = 0,
    this.popularityTier = 0,
    this.popularityRank = 0,
    this.popularitySource = '',
    this.popularityChart = '',
    this.popularityScope = '',
    this.downloadAllowed = false,
    this.isDownloaded = false,
    this.localPath,
    this.providerId = 'jamendo',
    this.providerName = 'Jamendo',
    this.sourceUrl = '',
    this.recordingId = '',
    this.recordingIsrcs = const [],
    this.recordingMbid = '',
    this.licenseName = '',
    this.attribution = '',
    this.isPlayable = true,
    this.isPreviewOnly = false,
    this.isMetadataOnly = false,
    this.matchedSources = const [],
    this.alternatives = const [],
    this.playbackHeaders = const {},
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final String artworkUrl;
  final String streamUrl;
  final String downloadUrl;
  final String licenseUrl;
  final int durationMs;

  /// Relative discovery signal from an attributed provider chart or API sort.
  /// Zero means no popularity evidence is available; it never grants playback rights.
  final double popularityScore;

  /// Explicit evidence tier: 0 none, 1 search, 2 provider chart,
  /// 3 genre/artist chart, 4 country/region chart, 5 global chart.
  final int popularityTier;

  /// One-based rank inside the recorded chart/search scope; zero if unknown.
  final int popularityRank;
  final String popularitySource;
  final String popularityChart;
  final String popularityScope;
  final bool downloadAllowed;
  final bool isDownloaded;
  final String? localPath;

  /// Stable provider key for the authorized catalogue adapter. The key is
  /// not inferred from a display label.
  final String providerId;
  final String providerName;
  final String sourceUrl;

  /// ISRC when the provider exposes one. Used for exact cross-source matches.
  final String recordingId;

  /// All ISRC identifiers supplied for this recording by trusted metadata.
  /// [recordingId] remains the primary value for older integrations.
  final List<String> recordingIsrcs;

  /// MusicBrainz recording UUID, distinct from an ISRC.
  final String recordingMbid;
  final String licenseName;
  final String attribution;

  /// Metadata-only results remain visible but cannot be sent to the player.
  final bool isPlayable;
  final bool isPreviewOnly;
  final bool isMetadataOnly;

  /// Other catalogues that matched this same recording.
  final List<String> matchedSources;

  /// Same-recording alternatives retained in AUREL's internal priority order.
  /// The player may try the next eligible copy if the preferred source fails.
  final List<Track> alternatives;

  /// Short-lived in-memory request headers (for example SoundCloud OAuth).
  /// Deliberately omitted from toJson so access tokens never reach local or
  /// cloud library persistence.
  final Map<String, String> playbackHeaders;

  bool get hasLocalPlaybackUri {
    final path = localPath?.trim();
    if (path == null || path.isEmpty) return false;
    final uri = Uri.tryParse(path);
    return uri != null && (uri.scheme.isEmpty || uri.scheme == 'file');
  }

  bool get isLocal => isDownloaded && hasLocalPlaybackUri;

  /// True only when the exact provider recording exposes an approved,
  /// item-level offline download route. Unknown providers fail closed.
  bool get canDownloadDirectly {
    if (!downloadAllowed || !_isSecureHttpsUrl(downloadUrl)) return false;

    final download = Uri.tryParse(downloadUrl);
    final source = Uri.tryParse(sourceUrl);
    if (download == null ||
        source == null ||
        source.scheme != 'https' ||
        source.host.isEmpty ||
        source.userInfo.isNotEmpty ||
        (source.hasPort && source.port != 443)) {
      return false;
    }

    switch (providerId.toLowerCase()) {
      case 'audius':
      case 'openverse':
        // Provider metadata flags do not by themselves establish AUREL's
        // right to retain a third-party offline copy. These integrations stay
        // metadata-only until their separate API/content licences are cleared.
        return false;
      case 'internet_archive':
        final downloadPath = download.pathSegments;
        final sourcePath = source.pathSegments;
        return (download.host.toLowerCase() == 'archive.org' ||
                download.host.toLowerCase() == 'www.archive.org') &&
            (source.host.toLowerCase() == 'archive.org' ||
                source.host.toLowerCase() == 'www.archive.org') &&
            downloadPath.length >= 3 &&
            downloadPath[0] == 'download' &&
            downloadPath[1].isNotEmpty &&
            downloadPath[2].isNotEmpty &&
            sourcePath.length >= 2 &&
            sourcePath[0] == 'details' &&
            sourcePath[1].isNotEmpty &&
            downloadPath[1] == sourcePath[1] &&
            _isReusableCreativeCommonsLicense(licenseName, licenseUrl);
      case 'wikimedia_commons':
        final downloadPath = download.pathSegments;
        final sourcePath = source.pathSegments;
        return download.host.toLowerCase() == 'upload.wikimedia.org' &&
            downloadPath.length >= 4 &&
            downloadPath[0] == 'wikipedia' &&
            downloadPath[1] == 'commons' &&
            downloadPath[2] != 'thumb' &&
            source.host.toLowerCase() == 'commons.wikimedia.org' &&
            sourcePath.length >= 2 &&
            sourcePath[0] == 'wiki' &&
            sourcePath[1].toLowerCase().startsWith('file:') &&
            downloadPath.length > 3 &&
            _normalizeWikimediaFileName(
                  sourcePath[1].substring('file:'.length),
                ) ==
                _normalizeWikimediaFileName(downloadPath.last) &&
            _isReusableCreativeCommonsLicense(licenseName, licenseUrl);
      default:
        return false;
    }
  }

  bool get hasDownloadableSource =>
      canDownloadDirectly ||
      alternatives.any((candidate) => candidate.canDownloadDirectly);

  bool get canPlay {
    if (isPreviewOnly || isMetadataOnly) return false;

    // A local file is not proof of AUREL download permission. The saved
    // item must retain its own eligible provider and item-level licence record.
    if (isDownloaded) {
      return hasLocalPlaybackUri && canDownloadDirectly;
    }
    if (!isPlayable) return false;

    // The stream and offline permission must belong to this same provider
    // recording. A different host or source's download flag cannot authorize it.
    return streamUrl.trim().isNotEmpty &&
        streamUrl.trim() == downloadUrl.trim() &&
        _isApprovedProviderMediaUrl(providerId, streamUrl) &&
        canDownloadDirectly;
  }

  String get playbackUri {
    if (isDownloaded && hasLocalPlaybackUri) {
      final path = localPath!.trim();
      final uri = Uri.tryParse(path);
      return uri?.scheme == 'file' ? uri.toString() : Uri.file(path).toString();
    }
    return streamUrl;
  }

  factory Track.fromJamendo(Map<String, dynamic> json) {
    final rawDuration = json['duration'];
    final seconds = rawDuration is num
        ? rawDuration.round()
        : int.tryParse(rawDuration?.toString() ?? '') ?? 0;
    return Track(
      id: (json['id'] ?? '').toString(),
      title: (json['name'] ?? 'Unknown track').toString(),
      artist: (json['artist_name'] ?? 'Unknown artist').toString(),
      album: (json['album_name'] ?? '').toString(),
      artworkUrl: (json['album_image'] ?? json['image'] ?? '').toString(),
      // Keep Jamendo metadata only. Its API terms prohibit the offline
      // access AUREL requires before enabling a recording for playback.
      streamUrl: '',
      downloadUrl: '',
      licenseUrl: (json['license_ccurl'] ?? '').toString(),
      durationMs: seconds * 1000,
      downloadAllowed: false,
      providerId: 'jamendo',
      providerName: 'Jamendo',
      sourceUrl: (json['shareurl'] ?? '').toString(),
      recordingId: (json['isrc'] ?? '').toString(),
      isPlayable: false,
    );
  }

  factory Track.fromAudius(Map<String, dynamic> json) {
    final user = json['user'];
    final artwork = json['artwork'];
    final artworkUrl = artwork is Map
        ? (artwork['480x480'] ??
                  artwork['1000x1000'] ??
                  artwork['150x150'] ??
                  '')
              .toString()
        : '';
    final id = (json['id'] ?? '').toString();
    final duration = json['duration'];
    final seconds = duration is num
        ? duration.round()
        : int.tryParse(duration?.toString() ?? '') ?? 0;

    return Track(
      id: 'audius-$id',
      title: (json['title'] ?? 'Unknown track').toString(),
      artist: user is Map
          ? (user['name'] ?? user['handle'] ?? 'Unknown artist').toString()
          : 'Unknown artist',
      album: (json['album_name'] ?? '').toString(),
      artworkUrl: artworkUrl,
      // Keep public Audius catalogue fields for discovery, but do not expose
      // any audio route until API Terms and the Open Music License are
      // explicitly approved for AUREL-managed offline copies.
      streamUrl: '',
      downloadUrl: '',
      durationMs: seconds * 1000,
      downloadAllowed: false,
      providerId: 'audius',
      providerName: 'Audius',
      sourceUrl: (json['permalink'] ?? '').toString(),
      recordingId: (json['isrc'] ?? '').toString(),
      isPlayable: false,
      isMetadataOnly: true,
    );
  }

  factory Track.fromSoundCloud(
    Map<String, dynamic> json, {
    String accessToken = '',
  }) {
    final id = (json['id'] ?? '').toString();
    final user = json['user'];
    final mediaArtist = (json['metadata_artist'] ?? '').toString();
    final userArtist = user is Map
        ? (user['username'] ?? 'Unknown artist').toString()
        : 'Unknown artist';
    final artwork = (json['artwork_url'] ?? '').toString();

    return Track(
      id: 'soundcloud-$id',
      title: (json['title'] ?? 'Unknown track').toString(),
      artist: mediaArtist.isNotEmpty ? mediaArtist : userArtist,
      album:
          (json['publisher_metadata'] is Map
                  ? (json['publisher_metadata']['album_title'] ?? '')
                  : '')
              .toString(),
      artworkUrl: artwork.isNotEmpty
          ? artwork
          : user is Map
          ? (user['avatar_url'] ?? '').toString()
          : '',
      // SoundCloud API terms prohibit persistent offline access for this
      // independent player. Keep only metadata; no playable audio endpoint.
      streamUrl: '',
      downloadUrl: '',
      durationMs: (json['duration'] as num?)?.round() ?? 0,
      downloadAllowed: false,
      providerId: 'soundcloud',
      providerName: 'SoundCloud',
      sourceUrl: (json['permalink_url'] ?? '').toString(),
      attribution:
          '"${(json['title'] ?? 'Untitled track').toString()}" by '
          '${mediaArtist.isNotEmpty ? mediaArtist : userArtist}. '
          'SoundCloud creator/source credit.',
      recordingId:
          (json['publisher_metadata'] is Map
                  ? (json['publisher_metadata']['isrc'] ?? '')
                  : '')
              .toString(),
      isPlayable: false,
      playbackHeaders: accessToken.isEmpty
          ? const {}
          : {'Authorization': 'OAuth $accessToken'},
    );
  }

  factory Track.fromSpotify(Map<String, dynamic> json) {
    final artists = json['artists'];
    final artistNames = artists is List
        ? artists
              .whereType<Map>()
              .map((artist) => (artist['name'] ?? '').toString())
              .where((name) => name.isNotEmpty)
              .join(', ')
        : '';
    final album = json['album'];
    final images = album is Map ? album['images'] : null;
    final artwork = images is List && images.isNotEmpty && images.first is Map
        ? (images.first['url'] ?? '').toString()
        : '';

    return Track(
      id: 'spotify-${json['id'] ?? ''}',
      title: (json['name'] ?? 'Unknown track').toString(),
      artist: artistNames.isEmpty ? 'Unknown artist' : artistNames,
      album: album is Map ? (album['name'] ?? '').toString() : '',
      artworkUrl: artwork,
      durationMs: (json['duration_ms'] as num?)?.round() ?? 0,
      providerId: 'spotify',
      providerName: 'Spotify',
      sourceUrl: json['external_urls'] is Map
          ? (json['external_urls']['spotify'] ?? '').toString()
          : '',
      recordingId: json['external_ids'] is Map
          ? (json['external_ids']['isrc'] ?? '').toString()
          : '',
      isPlayable: false,
      isMetadataOnly: true,
    );
  }

  factory Track.fromAppleMusic(Map<String, dynamic> json) {
    final attributes = json['attributes'];
    if (attributes is! Map) {
      return const Track(
        id: 'apple-music-unknown',

        title: 'Unknown track',

        artist: 'Unknown artist',

        providerId: 'apple_music',

        providerName: 'Apple Music',

        isPlayable: false,

        isMetadataOnly: true,
      );
    }
    final artwork = attributes['artwork'];
    var artworkUrl = artwork is Map ? (artwork['url'] ?? '').toString() : '';
    if (artworkUrl.isNotEmpty) {
      artworkUrl = artworkUrl.replaceAll('{w}', '600').replaceAll('{h}', '600');
    }

    return Track(
      id: 'apple-music-${json['id'] ?? ''}',
      title: (attributes['name'] ?? 'Unknown track').toString(),
      artist: (attributes['artistName'] ?? 'Unknown artist').toString(),
      album: (attributes['albumName'] ?? '').toString(),
      artworkUrl: artworkUrl,
      durationMs: (attributes['durationInMillis'] as num?)?.round() ?? 0,
      providerId: 'apple_music',
      providerName: 'Apple Music',
      sourceUrl: (attributes['url'] ?? '').toString(),
      recordingId: (attributes['isrc'] ?? '').toString(),
      isPlayable: false,
      isMetadataOnly: true,
    );
  }

  factory Track.fromOpenverse(Map<String, dynamic> json) {
    final license = (json['license'] ?? '').toString().trim().toLowerCase();
    final licenseUrl = (json['license_url'] ?? '').toString().trim();
    final attribution = (json['attribution'] ?? '').toString().trim();
    final id = (json['id'] ?? '').toString().trim();
    final duration = json['duration'];
    final landingUri = Uri.tryParse(
      (json['foreign_landing_url'] ?? '').toString(),
    );
    final safeLandingUrl =
        landingUri != null &&
            landingUri.scheme == 'https' &&
            landingUri.host.isNotEmpty &&
            landingUri.userInfo.isEmpty
        ? landingUri.toString()
        : '';

    return Track(
      id: 'openverse-$id',
      title: (json['title'] ?? 'Unknown track').toString(),
      artist: (json['creator'] ?? 'Unknown creator').toString(),
      artworkUrl: (json['thumbnail'] ?? '').toString(),
      // Openverse explicitly disclaims licence verification. Preserve
      // discovery metadata only until AUREL verifies the source page and host
      // terms independently.
      streamUrl: '',
      downloadUrl: '',
      licenseUrl: licenseUrl,
      licenseName: license,
      attribution: attribution,
      durationMs: duration is num ? duration.round() : 0,
      downloadAllowed: false,
      providerId: 'openverse',
      providerName: 'Openverse',
      sourceUrl: safeLandingUrl,
      isPlayable: false,
      isMetadataOnly: true,
    );
  }

  factory Track.fromInternetArchive({
    required String identifier,
    required String title,
    required String artist,
    required String album,
    required String artworkUrl,
    required String mediaUrl,
    required String sourceUrl,
    required String licenseUrl,
    required String licenseName,
    String attribution = '',
    required int durationMs,
  }) => Track(
    id: 'internet-archive-$identifier',
    title: title.isEmpty ? 'Untitled audio' : title,
    artist: artist.isEmpty ? 'Internet Archive contributor' : artist,
    album: album,
    artworkUrl: artworkUrl,
    streamUrl: mediaUrl,
    downloadUrl: mediaUrl,
    licenseUrl: licenseUrl,
    licenseName: licenseName,
    attribution: attribution.isEmpty
        ? '$title by $artist — Internet Archive. $licenseUrl'
        : attribution,
    durationMs: durationMs,
    downloadAllowed: _isSecureHttpsUrl(mediaUrl),
    providerId: 'internet_archive',
    providerName: 'Internet Archive',
    sourceUrl: sourceUrl,
    isPlayable: mediaUrl.isNotEmpty,
  );

  factory Track.fromWikimediaCommons({
    required String pageId,
    required String title,
    required String artist,
    required String mediaUrl,
    required String sourceUrl,
    required String licenseName,
    required String licenseUrl,
    required String attribution,
    required int durationMs,
  }) => Track(
    id: 'wikimedia-commons-$pageId',
    title: title.isEmpty ? 'Untitled audio' : title,
    artist: artist.isEmpty ? 'Open audio contributor' : artist,
    streamUrl: mediaUrl,
    downloadUrl: mediaUrl,
    licenseUrl: licenseUrl,
    licenseName: licenseName,
    attribution: attribution,
    durationMs: durationMs,
    downloadAllowed:
        _isSecureHttpsUrl(mediaUrl) && _isSecureHttpsUrl(licenseUrl),
    providerId: 'wikimedia_commons',
    providerName: 'Open audio collection',
    sourceUrl: sourceUrl,
    isPlayable: mediaUrl.isNotEmpty,
  );

  factory Track.fromAurelCatalogIndex(
    Map<String, dynamic> json, {
    int popularityRank = 0,
  }) {
    final rawMbid = (json['mbid'] ?? '').toString().trim();
    final mbid = _isValidMusicBrainzId(rawMbid) ? rawMbid.toLowerCase() : '';
    final rawIsrcs = json['isrcs'];
    final recordingIsrcs = rawIsrcs is List
        ? rawIsrcs
              .map((value) => value.toString().trim())
              .where((value) => value.isNotEmpty)
              .toList(growable: false)
        : const <String>[];
    final isrc = recordingIsrcs.isEmpty ? '' : recordingIsrcs.first;
    final rawLength = json['length_ms'];
    final durationMs = rawLength is num
        ? rawLength.round()
        : int.tryParse(rawLength?.toString() ?? '') ?? 0;
    final artistCredit = (json['artist_credit'] ?? '').toString().trim();
    final popularityCount =
        (json['popularity_listen_count'] as num?)?.toInt() ?? 0;
    final popularityWindow = (json['popularity_window'] ?? '')
        .toString()
        .trim();
    final popularitySource = (json['popularity_source'] ?? '')
        .toString()
        .trim();
    final popularityScope = (json['popularity_scope'] ?? '').toString().trim();
    final hasPopularity = popularityCount > 0 && popularityRank > 0;

    return Track(
      id: 'aurel-index-$mbid',
      title: (json['title'] ?? 'Unknown recording').toString(),
      artist: artistCredit.isEmpty ? 'Unknown artist' : artistCredit,
      durationMs: durationMs,
      providerId: 'aurel_catalog_index',
      providerName: 'AUREL Catalogue Index',
      sourceUrl: mbid.isEmpty ? '' : 'https://musicbrainz.org/recording/$mbid',
      recordingId: isrc,
      recordingIsrcs: recordingIsrcs,
      recordingMbid: mbid,
      popularityScore: popularityCount.toDouble(),
      popularityTier: hasPopularity ? 5 : 0,
      popularityRank: hasPopularity ? popularityRank : 0,
      popularitySource: hasPopularity ? popularitySource : '',
      popularityChart: hasPopularity
          ? 'ListenBrainz $popularityWindow public listens'
          : '',
      popularityScope: hasPopularity ? popularityScope : '',
      isPlayable: false,
      isMetadataOnly: true,
    );
  }

  factory Track.fromMusicBrainz(Map<String, dynamic> json) {
    final rawCredit = json['artist-credit'];
    final artistCredit = StringBuffer();
    if (rawCredit is List) {
      for (final entry in rawCredit) {
        if (entry is String) {
          artistCredit.write(entry);
          continue;
        }
        if (entry is! Map) continue;
        final directName = (entry['name'] ?? '').toString().trim();
        final artist = entry['artist'];
        final nestedName = artist is Map
            ? (artist['name'] ?? '').toString().trim()
            : '';
        final name = directName.isNotEmpty ? directName : nestedName;
        if (name.isNotEmpty) artistCredit.write(name);
        // MusicBrainz join phrases already contain their intended spacing.
        // Append directly instead of joining fragments with an extra space.
        artistCredit.write((entry['joinphrase'] ?? '').toString());
      }
    }
    final artistName = artistCredit.toString().trim();
    final rawIsrcs = json['isrcs'];
    final recordingIsrcs = rawIsrcs is List
        ? rawIsrcs
              .map((value) => value.toString().trim())
              .where((value) => value.isNotEmpty)
              .toList(growable: false)
        : const <String>[];
    final recordingId = recordingIsrcs.isEmpty ? '' : recordingIsrcs.first;
    final length = (json['length'] as num?)?.round() ?? 0;
    final id = (json['id'] ?? '').toString();

    return Track(
      id: 'musicbrainz-$id',
      title: (json['title'] ?? 'Unknown recording').toString(),
      artist: artistName.isEmpty ? 'Unknown artist' : artistName,
      durationMs: length,
      providerId: 'musicbrainz',
      providerName: 'Recording metadata',
      sourceUrl: id.isEmpty ? '' : 'https://musicbrainz.org/recording/$id',
      recordingId: recordingId,
      recordingIsrcs: recordingIsrcs,
      recordingMbid: _isValidMusicBrainzId(id) ? id : '',
      isPlayable: false,
      isMetadataOnly: true,
    );
  }

  factory Track.fromLastFm(Map<String, dynamic> json) {
    final rawArtist = json['artist'];
    final artist = rawArtist is Map
        ? (rawArtist['name'] ?? '').toString().trim()
        : (rawArtist ?? '').toString().trim();
    final rawAlbum = json['album'];
    final album = rawAlbum is Map
        ? (rawAlbum['title'] ?? rawAlbum['name'] ?? '').toString().trim()
        : '';
    // Last.fm API terms do not license artwork/image reuse.
    final rawDuration = json['duration'];
    final reportedDuration = rawDuration is num
        ? rawDuration.round()
        : int.tryParse(rawDuration?.toString() ?? '') ?? 0;
    // Last.fm search/track-info data may report milliseconds, while
    // artist.getTopTracks reports seconds. Normalize the smaller positive
    // values to milliseconds without changing already-millisecond values.
    final duration = reportedDuration > 0 && reportedDuration < 10000
        ? reportedDuration * 1000
        : reportedDuration;
    final mbid = (json['mbid'] ?? '').toString().trim();
    final source = (json['url'] ?? '').toString().trim();
    final parsedSource = Uri.tryParse(source);
    final sourceUri = parsedSource != null && parsedSource.scheme.isEmpty
        ? Uri.tryParse('https://$source')
        : parsedSource;
    final sourceHost = sourceUri?.host.toLowerCase() ?? '';
    final safeSource =
        sourceUri != null &&
            sourceUri.scheme == 'https' &&
            (sourceHost == 'last.fm' || sourceHost.endsWith('.last.fm'))
        ? sourceUri.toString()
        : '';
    final title = (json['name'] ?? 'Unknown recording').toString().trim();
    final stableKey = mbid.isNotEmpty
        ? mbid
        : safeSource.isNotEmpty
        ? safeSource
        : '${artist.toLowerCase()}::${title.toLowerCase()}';

    return Track(
      id: 'lastfm-$stableKey',
      title: title.isEmpty ? 'Unknown recording' : title,
      artist: artist.isEmpty ? 'Unknown artist' : artist,
      album: album,
      artworkUrl: '',
      durationMs: duration,
      providerId: 'lastfm',
      providerName: 'Last.fm',
      sourceUrl: safeSource,
      attribution:
          'Metadata provided by Last.fm. No audio is supplied by this source.',
      // Last.fm's MBID is a MusicBrainz recording UUID, not an ISRC.
      recordingMbid: _isValidMusicBrainzId(mbid) ? mbid : '',
      isPlayable: false,
      isMetadataOnly: true,
    );
  }

  factory Track.fromListenBrainz(Map<String, dynamic> json) {
    final recordingMbid = (json['recording_mbid'] ?? '').toString().trim();
    final releaseMbid = (json['release_mbid'] ?? '').toString().trim();
    final title = (json['track_name'] ?? 'Unknown recording').toString().trim();
    final artist = (json['artist_name'] ?? 'Unknown artist').toString().trim();
    final album = (json['release_name'] ?? '').toString().trim();
    final rawLength = json['length'];
    final duration = rawLength is num
        ? rawLength.round()
        : int.tryParse(rawLength?.toString() ?? '') ?? 0;
    final validReleaseMbid = _isValidMusicBrainzId(releaseMbid);
    final validRecordingMbid = _isValidMusicBrainzId(recordingMbid);
    final artworkUrl = validReleaseMbid
        ? 'https://coverartarchive.org/release/$releaseMbid/front-250'
        : '';
    final sourceUrl = validRecordingMbid
        ? 'https://musicbrainz.org/recording/$recordingMbid'
        : '';
    final stableKey = validRecordingMbid
        ? recordingMbid
        : '${artist.toLowerCase()}::${title.toLowerCase()}';

    return Track(
      id: 'listenbrainz-$stableKey',
      title: title.isEmpty ? 'Unknown recording' : title,
      artist: artist.isEmpty ? 'Unknown artist' : artist,
      album: album,
      artworkUrl: artworkUrl,
      durationMs: duration,
      providerId: 'listenbrainz',
      providerName: 'ListenBrainz',
      sourceUrl: sourceUrl,
      // A MusicBrainz recording MBID is not an ISRC.
      recordingMbid: validRecordingMbid ? recordingMbid : '',
      isPlayable: false,
      isMetadataOnly: true,
    );
  }

  factory Track.fromJson(Map<String, dynamic> json) {
    final providerId = (json['providerId'] ?? 'jamendo').toString();
    final id = (json['id'] ?? '').toString();
    final recordingId = (json['recordingId'] ?? '').toString();
    final rawRecordingIsrcs = json['recordingIsrcs'];
    final recordingIsrcs = rawRecordingIsrcs is List
        ? rawRecordingIsrcs
              .map((value) => value.toString().trim())
              .where((value) => value.isNotEmpty)
              .toList(growable: false)
        : recordingId.trim().isEmpty
        ? const <String>[]
        : <String>[recordingId.trim()];

    if (json['isDeviceTrack'] == true ||
        providerId == 'device' ||
        id.startsWith('device-')) {
      throw const FormatException(
        'Tracks indexed from the device library are no longer supported.',
      );
    }

    return Track(
      id: id,
      title: (json['title'] ?? '').toString(),
      artist: (json['artist'] ?? '').toString(),
      album: (json['album'] ?? '').toString(),
      artworkUrl: (json['artworkUrl'] ?? '').toString(),
      streamUrl: (json['streamUrl'] ?? '').toString(),
      downloadUrl: (json['downloadUrl'] ?? '').toString(),
      licenseUrl: (json['licenseUrl'] ?? '').toString(),
      durationMs: (json['durationMs'] as num?)?.round() ?? 0,
      popularityScore: (json['popularityScore'] as num?)?.toDouble() ?? 0,
      popularityTier: (json['popularityTier'] as num?)?.toInt() ?? 0,
      popularityRank: (json['popularityRank'] as num?)?.toInt() ?? 0,
      popularitySource: (json['popularitySource'] ?? '').toString(),
      popularityChart: (json['popularityChart'] ?? '').toString(),
      popularityScope: (json['popularityScope'] ?? '').toString(),
      downloadAllowed: json['downloadAllowed'] == true,
      isDownloaded: false,
      localPath: null,
      providerId: providerId,
      providerName: (json['providerName'] ?? 'Jamendo').toString(),
      sourceUrl: (json['sourceUrl'] ?? '').toString(),
      recordingId: recordingId,
      recordingIsrcs: recordingIsrcs,
      recordingMbid: (json['recordingMbid'] ?? '').toString(),
      licenseName: (json['licenseName'] ?? '').toString(),
      attribution: (json['attribution'] ?? '').toString(),
      isPlayable: json['isPlayable'] != false,
      isPreviewOnly: json['isPreviewOnly'] == true,
      isMetadataOnly: json['isMetadataOnly'] == true,
      matchedSources:
          (json['matchedSources'] as List?)
              ?.map((value) => value.toString())
              .toList(growable: false) ??
          const [],
      alternatives:
          (json['alternatives'] as List?)
              ?.whereType<Map>()
              .map((value) {
                try {
                  return Track.fromJson(
                    Map<String, dynamic>.from(value),
                  ).copyWith(alternatives: const []);
                } on FormatException {
                  return null;
                }
              })
              .whereType<Track>()
              .toList(growable: false) ??
          const [],
    );
  }

  /// Parses a saved personal-library entry, migrating old AUREL-managed
  /// offline records to metadata-only entries. Explicit legacy downloads are
  /// never reinterpreted as online streams after their local files are removed.
  factory Track.fromLibraryJson(Map<String, dynamic> json) {
    final normalized = Map<String, dynamic>.from(json);
    if (normalized['isDownloaded'] == true) {
      normalized['streamUrl'] = '';
      normalized['downloadUrl'] = '';
      normalized['downloadAllowed'] = false;
      normalized['isPlayable'] = false;
    }
    return Track.fromJson(normalized);
  }

  factory Track.fromDownloadedJson(Map<String, dynamic> json) {
    if (json['isDownloaded'] != true) {
      throw const FormatException(
        'Only AUREL-managed downloaded recordings can enter the offline library.',
      );
    }

    final track = Track.fromJson(json);
    if (!track.canDownloadDirectly) {
      throw const FormatException(
        'The saved recording has no verified offline-download permission.',
      );
    }
    final path = (json['localPath'] ?? '').toString().trim();
    if (path.isEmpty) {
      throw const FormatException(
        'The saved AUREL download does not have a local file path.',
      );
    }

    return track.copyWith(isDownloaded: true, localPath: path);
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'album': album,
    'artworkUrl': artworkUrl,
    'streamUrl': streamUrl,
    'downloadUrl': downloadUrl,
    'licenseUrl': licenseUrl,
    'durationMs': durationMs,
    'popularityScore': popularityScore,
    'popularityTier': popularityTier,
    'popularityRank': popularityRank,
    'popularitySource': popularitySource,
    'popularityChart': popularityChart,
    'popularityScope': popularityScope,
    'downloadAllowed': downloadAllowed,
    'isDownloaded': isDownloaded,
    'localPath': localPath,
    'providerId': providerId,
    'providerName': providerName,
    'sourceUrl': sourceUrl,
    'recordingId': recordingId,
    'recordingIsrcs': recordingIsrcs,
    'recordingMbid': recordingMbid,
    'licenseName': licenseName,
    'attribution': attribution,
    'isPlayable': isPlayable,
    'isPreviewOnly': isPreviewOnly,
    'isMetadataOnly': isMetadataOnly,
    'matchedSources': matchedSources,
    'alternatives': alternatives
        .map((track) => track.copyWith(alternatives: const []).toJson())
        .toList(growable: false),
  };

  Track copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    String? artworkUrl,
    String? localPath,
    bool? isDownloaded,
    String? streamUrl,
    int? durationMs,
    double? popularityScore,
    int? popularityTier,
    int? popularityRank,
    String? popularitySource,
    String? popularityChart,
    String? popularityScope,
    String? recordingId,
    List<String>? recordingIsrcs,
    String? recordingMbid,
    List<String>? matchedSources,
    List<Track>? alternatives,
    Map<String, String>? playbackHeaders,
  }) => Track(
    id: id ?? this.id,
    title: title ?? this.title,
    artist: artist ?? this.artist,
    album: album ?? this.album,
    artworkUrl: artworkUrl ?? this.artworkUrl,
    streamUrl: streamUrl ?? this.streamUrl,
    downloadUrl: downloadUrl,
    licenseUrl: licenseUrl,
    durationMs: durationMs ?? this.durationMs,
    popularityScore: popularityScore ?? this.popularityScore,
    popularityTier: popularityTier ?? this.popularityTier,
    popularityRank: popularityRank ?? this.popularityRank,
    popularitySource: popularitySource ?? this.popularitySource,
    popularityChart: popularityChart ?? this.popularityChart,
    popularityScope: popularityScope ?? this.popularityScope,
    downloadAllowed: downloadAllowed,
    isDownloaded: isDownloaded ?? this.isDownloaded,
    localPath: localPath ?? this.localPath,
    providerId: providerId,
    providerName: providerName,
    sourceUrl: sourceUrl,
    recordingId: recordingId ?? this.recordingId,
    recordingIsrcs: recordingIsrcs ?? this.recordingIsrcs,
    recordingMbid: recordingMbid ?? this.recordingMbid,
    licenseName: licenseName,
    attribution: attribution,
    isPlayable: isPlayable,
    isPreviewOnly: isPreviewOnly,
    isMetadataOnly: isMetadataOnly,
    matchedSources: matchedSources ?? this.matchedSources,
    alternatives: alternatives ?? this.alternatives,
    playbackHeaders: playbackHeaders ?? this.playbackHeaders,
  );
}

bool _isValidMusicBrainzId(String value) {
  final normalized = value.trim();
  return normalized.length == 36 &&
      RegExp(
        r'^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}',
      ).hasMatch(normalized);
}

bool _isSecureHttpsUrl(String value) {
  final uri = Uri.tryParse(value.trim());
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      (!uri.hasPort || uri.port == 443);
}

/// Full playback URLs must be served by the approved provider's own media
/// infrastructure, not an unrelated HTTPS host attached to a valid licence.
bool _isApprovedProviderMediaUrl(String providerId, String value) {
  final uri = Uri.tryParse(value.trim());
  if (uri == null || !_isSecureHttpsUrl(value)) return false;

  final host = uri.host.toLowerCase();
  switch (providerId.toLowerCase()) {
    case 'internet_archive':
      return host == 'archive.org' ||
          host == 'www.archive.org' ||
          host.endsWith('.archive.org');
    case 'wikimedia_commons':
      return host == 'upload.wikimedia.org';
    default:
      return false;
  }
}

/// Licences that permit redistribution when their attribution/share-alike
/// obligations are followed. Non-commercial and no-derivatives licences fail.
String _normalizeWikimediaFileName(String value) =>
    value.replaceAll('_', ' ').trim().toLowerCase();

bool _isReusableCreativeCommonsLicense(String name, String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null ||
      uri.scheme != 'https' ||
      uri.host.toLowerCase() != 'creativecommons.org' ||
      uri.userInfo.isNotEmpty ||
      uri.hasQuery ||
      uri.hasFragment ||
      (uri.hasPort && uri.port != 443)) {
    return false;
  }

  final segments = uri.pathSegments
      .where((part) => part.isNotEmpty)
      .toList(growable: false);
  final normalizedName = name.trim().toLowerCase();
  if (segments.length != 3 || !RegExp(r'^[0-9]+(?:\.[0-9]+)*$').hasMatch(segments[2])) {
    return false;
  }

  final version = segments[2];

  if (segments[0] == 'licenses') {
    final expectedCode = segments[1];
    if (expectedCode != 'by' && expectedCode != 'by-sa') return false;

    final match = RegExp(
      r'^(?:cc )?(by(?:-sa)?)(?: ([0-9]+(?:\.[0-9]+)*))?$',
    ).firstMatch(normalizedName);
    if (match == null || match.group(1) != expectedCode) return false;

    final declaredVersion = match.group(2);
    return declaredVersion == null || declaredVersion == version;
  }

  if (segments[0] == 'publicdomain') {
    if (segments[1] == 'zero') {
      final match = RegExp(
        r'^cc0(?: ([0-9]+(?:\.[0-9]+)*))?$',
      ).firstMatch(normalizedName);
      return match != null &&
          (match.group(1) == null || match.group(1) == version);
    }
    if (segments[1] == 'mark') {
      return normalizedName == 'pdm' ||
          normalizedName == 'public domain mark' ||
          normalizedName == 'public domain';
    }
  }

  return false;
}

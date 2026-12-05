import 'dart:io';
import 'dart:typed_data';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:just_audio/just_audio.dart';
import 'package:provider/provider.dart';

import '../data/app_controller.dart';
import '../data/local_track.dart';
import '../theme/aurel_theme.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int _tab = 0;
  int _libraryView = 0;
  bool _searching = false;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AurelController>();
    final palette = app.theme;
    final titles = ['Your music', 'Favourites', 'Playlists', 'Settings'];

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        titleSpacing: 20,
        title: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Image.asset(
                'assets/branding/aurel_app_icon.jpg',
                width: 42,
                height: 42,
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(width: 11),
            const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('AUREL', style: TextStyle(
                  fontSize: 19, fontWeight: FontWeight.w800, letterSpacing: 3,
                )),
                Text('FEEL THE MUSIC', style: TextStyle(
                  fontSize: 8, letterSpacing: 2, color: Colors.white60,
                )),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Search',
            onPressed: () => setState(() {
              _searching = !_searching;
              if (!_searching) {
                _search.clear();
                app.setSearchQuery('');
              }
            }),
            icon: Icon(_searching ? Icons.close_rounded : Icons.search_rounded),
          ),
          IconButton(
            tooltip: 'Rescan music',
            onPressed: app.isScanning ? null : app.refreshLibrary,
            icon: app.isScanning
                ? const SizedBox(
                    width: 20, height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.refresh_rounded),
          ),
          const SizedBox(width: 5),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            if (_searching)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
                child: TextField(
                  controller: _search,
                  autofocus: true,
                  onChanged: app.setSearchQuery,
                  decoration: InputDecoration(
                    hintText: 'Search songs, artists or albums',
                    prefixIcon: const Icon(Icons.search),
                    filled: true,
                    fillColor: palette.surface,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(16),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Text(titles[_tab], style: const TextStyle(
                      fontSize: 27, fontWeight: FontWeight.w700,
                    )),
                  ),
                  if (_tab == 0)
                    Text(
                      '${app.visibleTracks.length} tracks',
                      style: const TextStyle(color: Colors.white54, fontSize: 12),
                    ),
                  if (_tab == 2)
                    IconButton(
                      tooltip: 'Create playlist',
                      onPressed: () => _createPlaylist(context),
                      icon: Icon(Icons.add_circle_outline, color: palette.accent),
                    ),
                ],
              ),
            ),
            if (_tab == 0)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 12),
                child: _LibrarySelector(
                  selectedIndex: _libraryView,
                  accent: palette.accent,
                  surface: palette.surface,
                  onChanged: (index) => setState(() => _libraryView = index),
                ),
              ),
            if (app.errorMessage != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Card(
                  color: palette.accent.withValues(alpha: .12),
                  child: ListTile(
                    dense: true,
                    title: Text(app.errorMessage!, style: const TextStyle(fontSize: 12)),
                    trailing: TextButton(
                      onPressed: app.refreshLibrary,
                      child: const Text('Retry'),
                    ),
                  ),
                ),
              ),
            Expanded(child: _tabContent(app)),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: palette.background.withValues(alpha: .97),
            border: Border(top: BorderSide(
              color: palette.accent.withValues(alpha: .18),
            )),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (app.currentTrack != null)
                _MiniPlayer(onOpen: () => _openPlayer(context)),
              NavigationBar(
                height: 64,
                backgroundColor: Colors.transparent,
                selectedIndex: _tab,
                onDestinationSelected: (index) => setState(() => _tab = index),
                destinations: const [
                  NavigationDestination(
                    icon: Icon(Icons.library_music_outlined),
                    selectedIcon: Icon(Icons.library_music),
                    label: 'Music',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.favorite_border),
                    selectedIcon: Icon(Icons.favorite),
                    label: 'Liked',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.queue_music_outlined),
                    selectedIcon: Icon(Icons.queue_music),
                    label: 'Playlists',
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.tune_rounded),
                    selectedIcon: Icon(Icons.tune),
                    label: 'Settings',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tabContent(AurelController app) {
    switch (_tab) {
      case 1:
        return _trackList(app, app.favoriteTracks(), emptyTitle: 'No favourites yet');
      case 2:
        return _PlaylistList(
          onOpen: (name) => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => PlaylistScreen(name: name)),
          ),
          onCreate: () => _createPlaylist(context),
        );
      case 3:
        return const _SettingsScreen();
      default:
        if (_libraryView != 0) {
          final collections = _libraryView == 1
              ? groupTracksByArtist(app.visibleTracks)
              : groupTracksByAlbum(app.visibleTracks);
          return _CollectionsList(
            collections: collections,
            collectionType: _libraryView == 1 ? 'artist' : 'album',
            onOpen: (collection) => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => _CollectionScreen(collection: collection),
              ),
            ),
          );
        }
        if (app.isScanning && app.tracks.isEmpty) {
          return const Center(child: CircularProgressIndicator());
        }
        final featuredTrack = app.currentTrack ??
            (app.tracks.isEmpty ? null : app.tracks.first);
        final featuredPlaying = featuredTrack != null &&
            app.currentTrack?.id == featuredTrack.id &&
            app.player.playing;
        return Column(
          children: [
            if (featuredTrack != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 0, 18, 14),
                child: _HomeHero(
                  track: featuredTrack,
                  isPlaying: featuredPlaying,
                  onAction: () {
                    if (app.currentTrack?.id == featuredTrack.id) {
                      if (app.player.playing) {
                        app.player.pause();
                      } else {
                        app.player.play();
                      }
                    } else {
                      app.playTrack(featuredTrack);
                    }
                  },
                ),
              ),
            Expanded(
              child: _trackList(
                app,
                app.visibleTracks,
                emptyTitle: 'Your music lives here',
                showScan: true,
              ),
            ),
          ],
        );
    }
  }

  Widget _trackList(
    AurelController app,
    List<LocalTrack> tracks, {
    required String emptyTitle,
    bool showScan = false,
  }) {
    if (tracks.isEmpty) {
      return _EmptyLibrary(
        title: emptyTitle,
        onScan: showScan ? app.refreshLibrary : null,
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 22),
      itemCount: tracks.length,
      separatorBuilder: (_, _) => const SizedBox(height: 2),
      itemBuilder: (context, index) {
        final track = tracks[index];
        return _TrackTile(
          track: track,
          playing: app.currentTrack?.id == track.id,
          liked: app.favorites.contains(track.id),
          onPlay: () => app.playTrack(track, source: tracks),
          onLike: () => app.toggleFavorite(track),
          onMore: () => _trackMenu(context, track),
        );
      },
    );
  }

  Future<void> _trackMenu(BuildContext context, LocalTrack track) async {
    final app = context.read<AurelController>();
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: app.theme.surface,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.play_arrow_rounded),
              title: const Text('Play now'),
              onTap: () async {
                Navigator.pop(sheetContext);
                await app.playTrack(track);
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_play_rounded),
              title: const Text('Play next'),
              onTap: () async {
                Navigator.pop(sheetContext);
                await app.playNext(track);
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add_rounded),
              title: const Text('Add to playlist'),
              onTap: () {
                Navigator.pop(sheetContext);
                _addToPlaylist(context, track);
              },
            ),
            ListTile(
              leading: Icon(
                app.favorites.contains(track.id)
                    ? Icons.favorite
                    : Icons.favorite_border,
              ),
              title: Text(
                app.favorites.contains(track.id)
                    ? 'Remove from favourites'
                    : 'Add to favourites',
              ),
              onTap: () {
                Navigator.pop(sheetContext);
                app.toggleFavorite(track);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _addToPlaylist(BuildContext context, LocalTrack track) async {
    final app = context.read<AurelController>();
    if (app.playlists.isEmpty) {
      final name = await _askName(context, 'Create a playlist');
      if (!context.mounted) return;
      if (name != null && name.trim().isNotEmpty) {
        final created = await app.createPlaylist(name);
        if (!context.mounted) return;
        if (created) {
          await app.addToPlaylist(name.trim(), track);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('A playlist with that name already exists.')),
          );
        }
      }
      return;
    }
    final selected = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: app.theme.surface,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Choose playlist')),
            for (final name in app.playlists.keys)
              ListTile(
                leading: const Icon(Icons.queue_music),
                title: Text(name),
                onTap: () => Navigator.pop(context, name),
              ),
            ListTile(
              leading: const Icon(Icons.add),
              title: const Text('New playlist'),
              onTap: () => Navigator.pop(context, '__create__'),
            ),
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    if (selected == '__create__') {
      final name = await _askName(context, 'New playlist');
      if (!context.mounted) return;
      if (name != null && name.trim().isNotEmpty) {
        final created = await app.createPlaylist(name);
        if (!context.mounted) return;
        if (created) {
          await app.addToPlaylist(name.trim(), track);
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('A playlist with that name already exists.')),
          );
        }
      }
    } else if (selected != null) {
      await app.addToPlaylist(selected, track);
    }
  }

  Future<void> _createPlaylist(BuildContext context) async {
    final name = await _askName(context, 'New playlist');
    if (!context.mounted) return;
    if (name != null && name.trim().isNotEmpty) {
      final created = await context.read<AurelController>().createPlaylist(name);
      if (!created && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('A playlist with that name already exists.')),
        );
      }
    }
  }

  Future<String?> _askName(BuildContext context, String title) async {
    final input = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: input,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          maxLength: 48,
          decoration: const InputDecoration(hintText: 'Playlist name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, input.text),
            child: const Text('Create'),
          ),
        ],
      ),
    );
    input.dispose();
    return result;
  }

  void _openPlayer(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
    );
  }
}

class _LibrarySelector extends StatelessWidget {
  const _LibrarySelector({
    required this.selectedIndex,
    required this.accent,
    required this.surface,
    required this.onChanged,
  });

  final int selectedIndex;
  final Color accent;
  final Color surface;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    const labels = ['Songs', 'Artists', 'Albums'];
    return Row(
      children: [
        for (var index = 0; index < labels.length; index++)
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(right: index == labels.length - 1 ? 0 : 8),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(13),
                  onTap: () => onChanged(index),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    decoration: BoxDecoration(
                      color: selectedIndex == index
                          ? accent.withValues(alpha: 0.14)
                          : surface.withValues(alpha: 0.72),
                      borderRadius: BorderRadius.circular(13),
                      border: Border.all(
                        color: selectedIndex == index
                            ? accent.withValues(alpha: 0.34)
                            : Colors.white.withValues(alpha: 0.045),
                      ),
                    ),
                    child: Text(
                      labels[index],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: selectedIndex == index ? accent : Colors.white60,
                        fontSize: 12,
                        fontWeight: selectedIndex == index
                            ? FontWeight.w700
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _CollectionsList extends StatelessWidget {
  const _CollectionsList({
    required this.collections,
    required this.collectionType,
    required this.onOpen,
  });

  final List<TrackCollection> collections;
  final String collectionType;
  final ValueChanged<TrackCollection> onOpen;

  @override
  Widget build(BuildContext context) {
    if (collections.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Text(
            'No $collectionType collections found yet',
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white60),
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 22),
      itemCount: collections.length,
      separatorBuilder: (_, _) => const SizedBox(height: 2),
      itemBuilder: (context, index) {
        final collection = collections[index];
        final track = collection.tracks.first;
        final subtitle = collectionType == 'album'
            ? '${collection.subtitle}  ·  ${collection.tracks.length} songs'
            : '${collection.tracks.length} songs';
        return ListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
          leading: _Artwork(track: track, size: 52),
          title: Text(
            collection.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(color: Colors.white60, fontSize: 12),
          ),
          trailing: const Icon(Icons.chevron_right_rounded, size: 21),
          onTap: () => onOpen(collection),
        );
      },
    );
  }
}

class _CollectionScreen extends StatelessWidget {
  const _CollectionScreen({required this.collection});

  final TrackCollection collection;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AurelController>();
    final firstTrack = collection.tracks.first;

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(title: Text(collection.name)),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(18, 10, 18, 12),
              child: Row(
                children: [
                  _Artwork(track: firstTrack, size: 104),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          collection.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          collection.subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: Colors.white60),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${collection.tracks.length} songs',
                          style: TextStyle(
                            color: app.theme.accent,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 18),
              leading: Icon(Icons.play_circle_fill_rounded,
                  color: app.theme.accent, size: 34),
              title: const Text('Play all'),
              subtitle: const Text('Start this collection from the beginning'),
              onTap: () => app.playTrack(firstTrack, source: collection.tracks),
            ),
          ),
          SliverList(
            delegate: SliverChildBuilderDelegate(
              (context, index) {
                final track = collection.tracks[index];
                final liked = app.favorites.contains(track.id);
                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 18),
                  leading: _Artwork(track: track, size: 46),
                  title: Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white60, fontSize: 12),
                  ),
                  trailing: IconButton(
                    tooltip: liked ? 'Remove from favourites' : 'Add to favourites',
                    onPressed: () => app.toggleFavorite(track),
                    icon: Icon(
                      liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                      color: liked ? app.theme.accent : Colors.white54,
                    ),
                  ),
                  onTap: () => app.playTrack(track, source: collection.tracks),
                );
              },
              childCount: collection.tracks.length,
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 20)),
        ],
      ),
    );
  }
}

class _HomeHero extends StatelessWidget {
  const _HomeHero({
    required this.track,
    required this.isPlaying,
    required this.onAction,
  });

  final LocalTrack track;
  final bool isPlaying;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final palette = context.watch<AurelController>().theme;
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(19),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            palette.surface,
            Color.lerp(palette.surface, palette.background, 0.32)!,
          ],
        ),
        border: Border.all(
          color: palette.accent.withValues(alpha: 0.16),
        ),
        boxShadow: [
          BoxShadow(
            color: palette.accent.withValues(alpha: 0.035),
            blurRadius: 24,
            offset: const Offset(0, 9),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(19),
        child: Stack(
          children: [
            Positioned(
              top: -68,
              right: -38,
              child: Container(
                width: 176,
                height: 176,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      palette.accent.withValues(alpha: 0.16),
                      palette.accent.withValues(alpha: 0),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 17),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(17),
                    child: SizedBox(
                      width: 72,
                      height: 72,
                      child: _Artwork(track: track, size: 72),
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          isPlaying ? 'NOW PLAYING' : 'READY WHEN YOU ARE',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.accent,
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.55,
                          ),
                        ),
                        const SizedBox(height: 7),
                        Text(
                          track.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            height: 1.15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: palette.accent,
                    shape: const CircleBorder(),
                    child: IconButton(
                      tooltip: isPlaying ? 'Pause' : 'Play',
                      onPressed: onAction,
                      icon: Icon(
                        isPlaying
                            ? Icons.pause_rounded
                            : Icons.play_arrow_rounded,
                        color: palette.background,
                        size: 24,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _TrackTile extends StatelessWidget {
  const _TrackTile({
    required this.track,
    required this.playing,
    required this.liked,
    required this.onPlay,
    required this.onLike,
    required this.onMore,
  });

  final LocalTrack track;
  final bool playing;
  final bool liked;
  final VoidCallback onPlay;
  final VoidCallback onLike;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final accent = context.watch<AurelController>().theme.accent;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      onTap: onPlay,
      leading: _Artwork(track: track, size: 52),
      title: Text(
        track.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontWeight: FontWeight.w600,
          color: playing ? accent : Colors.white,
        ),
      ),
      subtitle: Text(
        '${track.artist}  •  ${track.album}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(color: Colors.white60, fontSize: 12),
      ),
      trailing: SizedBox(
        width: 88,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: onLike,
              icon: Icon(
                liked ? Icons.favorite : Icons.favorite_border,
                color: liked ? accent : Colors.white54,
                size: 20,
              ),
            ),
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: onMore,
              icon: const Icon(Icons.more_vert, size: 20),
            ),
          ],
        ),
      ),
    );
  }
}

class _Artwork extends StatelessWidget {
  const _Artwork({required this.track, this.size = 56});

  final LocalTrack track;
  final double size;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AurelController>();
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: size,
        height: size,
        child: ColoredBox(
          color: app.theme.surface,
          child: track.artworkUri == null
              ? const Icon(Icons.music_note_rounded, color: Colors.white38)
              : FutureBuilder<Uint8List?>(
                  future: app.getArtwork(track.artworkUri),
                  builder: (context, snapshot) => snapshot.data == null
                      ? const Icon(Icons.music_note_rounded, color: Colors.white38)
                      : Image.memory(
                          snapshot.data!,
                          fit: BoxFit.cover,
                          cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
                          cacheHeight: (size * MediaQuery.devicePixelRatioOf(context)).round(),
                        ),
                ),
        ),
      ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.title, this.onScan});

  final String title;
  final VoidCallback? onScan;

  @override
  Widget build(BuildContext context) {
    final accent = context.watch<AurelController>().theme.accent;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(21),
                border: Border.all(
                  color: accent.withValues(alpha: 0.28),
                ),
                boxShadow: [
                  BoxShadow(
                    color: accent.withValues(alpha: 0.08),
                    blurRadius: 22,
                  ),
                ],
              ),
              clipBehavior: Clip.antiAlias,
              child: Image.asset(
                'assets/branding/aurel_app_icon.jpg',
                fit: BoxFit.cover,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 8),
            const Text(
              'AUREL organises the audio files already stored on your phone. Nothing is uploaded.',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white60, height: 1.5),
            ),
            if (onScan != null) ...[
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: onScan,
                icon: const Icon(Icons.folder_open_rounded),
                label: const Text('Scan my music'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MiniPlayer extends StatelessWidget {
  const _MiniPlayer({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AurelController>();
    final track = app.currentTrack!;
    final palette = app.theme;
    return Container(
      decoration: BoxDecoration(
        color: palette.surface.withValues(alpha: 0.82),
        border: Border(
          top: BorderSide(color: palette.accent.withValues(alpha: 0.16)),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: onOpen,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 9, 12, 7),
              child: Row(
                children: [
                  _Artwork(track: track, size: 43),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          track.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          track.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white60,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Previous',
                    visualDensity: VisualDensity.compact,
                    onPressed: app.player.hasPrevious
                        ? app.player.seekToPrevious
                        : null,
                    icon: const Icon(Icons.skip_previous_rounded, size: 23),
                  ),
                  IconButton(
                    tooltip: app.player.playing ? 'Pause' : 'Play',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => app.player.playing
                        ? app.player.pause()
                        : app.player.play(),
                    icon: Icon(
                      app.player.playing
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: palette.accent,
                      size: 29,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next',
                    visualDensity: VisualDensity.compact,
                    onPressed:
                        app.player.hasNext ? app.player.seekToNext : null,
                    icon: const Icon(Icons.skip_next_rounded, size: 23),
                  ),
                ],
              ),
            ),
          ),
          StreamBuilder<Duration>(
            stream: app.player.positionStream,
            builder: (context, snapshot) {
              final duration = app.player.duration ??
                  Duration(milliseconds: track.durationMs);
              final total = duration.inMilliseconds;
              final position = snapshot.data?.inMilliseconds ?? 0;
              final progress = total <= 0
                  ? 0.0
                  : (position / total).clamp(0.0, 1.0);
              return SizedBox(
                height: 2,
                child: LinearProgressIndicator(
                  value: progress,
                  backgroundColor: Colors.white.withValues(alpha: 0.08),
                  valueColor: AlwaysStoppedAnimation<Color>(palette.accent),
                  minHeight: 2,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class _PlaylistList extends StatelessWidget {
  const _PlaylistList({required this.onOpen, required this.onCreate});

  final ValueChanged<String> onOpen;
  final VoidCallback onCreate;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AurelController>();
    if (app.playlists.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 82,
                height: 82,
                decoration: BoxDecoration(
                  color: app.theme.surface,
                  borderRadius: BorderRadius.circular(23),
                  border: Border.all(
                    color: app.theme.accent.withValues(alpha: 0.24),
                  ),
                ),
                child: Icon(
                  Icons.queue_music_rounded,
                  size: 38,
                  color: app.theme.accent,
                ),
              ),
              const SizedBox(height: 18),
              const Text(
                'Your playlists',
                style: TextStyle(fontSize: 21, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 7),
              const Text(
                'Bring your favourite songs together in one place.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white60, height: 1.45),
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onCreate,
                icon: const Icon(Icons.add_rounded),
                label: const Text('Create playlist'),
              ),
            ],
          ),
        ),
      );
    }

    final names = app.playlists.keys.toList(growable: false);
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(18, 2, 18, 24),
      itemCount: names.length,
      separatorBuilder: (_, _) => const SizedBox(height: 5),
      itemBuilder: (context, index) {
        final name = names[index];
        final tracks = app.tracksForPlaylist(name);
        return Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(17),
            onTap: () => onOpen(name),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
              child: Row(
                children: [
                  if (tracks.isNotEmpty)
                    _Artwork(track: tracks.first, size: 58)
                  else
                    Container(
                      width: 58,
                      height: 58,
                      decoration: BoxDecoration(
                        color: app.theme.surface,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(
                          color: app.theme.accent.withValues(alpha: 0.14),
                        ),
                      ),
                      child: Icon(
                        Icons.queue_music_rounded,
                        color: app.theme.accent,
                        size: 27,
                      ),
                    ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 5),
                        Text(
                          '${tracks.length} ${tracks.length == 1 ? 'song' : 'songs'}',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Playlist options',
                    icon: const Icon(Icons.more_horiz_rounded),
                    onSelected: (action) async {
                      if (action == 'rename') {
                        await _renamePlaylist(context, app, name);
                      } else if (action == 'delete') {
                        await _confirmDeletePlaylist(context, app, name);
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(
                        value: 'rename',
                        child: Row(
                          children: [
                            Icon(Icons.edit_outlined, size: 19),
                            SizedBox(width: 10),
                            Text('Rename'),
                          ],
                        ),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Row(
                          children: [
                            Icon(Icons.delete_outline, size: 19),
                            SizedBox(width: 10),
                            Text('Delete playlist'),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.white38,
                    size: 20,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

Future<bool> _renamePlaylist(
  BuildContext context,
  AurelController app,
  String oldName,
) async {
  final input = TextEditingController(text: oldName);
  final value = await showDialog<String>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Rename playlist'),
      content: TextField(
        controller: input,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        maxLength: 48,
        decoration: const InputDecoration(hintText: 'Playlist name'),
        onSubmitted: (value) => Navigator.pop(dialogContext, value),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, input.text),
          child: const Text('Save'),
        ),
      ],
    ),
  );
  input.dispose();
  if (value == null || !context.mounted) return false;
  final renamed = await app.renamePlaylist(oldName, value);
  if (!renamed && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('That playlist name is already in use.')),
    );
  }
  return renamed;
}

Future<bool> _confirmDeletePlaylist(
  BuildContext context,
  AurelController app,
  String name,
) async {
  final confirmed = await showDialog<bool>(
    context: context,
    builder: (dialogContext) => AlertDialog(
      title: const Text('Delete playlist?'),
      content: Text(
        'Remove "$name" from your playlists? Your music files will stay on your phone.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(dialogContext, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(dialogContext, true),
          child: const Text('Delete'),
        ),
      ],
    ),
  );
  if (confirmed != true) return false;
  await app.deletePlaylist(name);
  return true;
}

class PlaylistScreen extends StatelessWidget {
  const PlaylistScreen({super.key, required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AurelController>();
    final tracks = app.tracksForPlaylist(name);
    final palette = app.theme;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(name),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'Playlist options',
            onSelected: (action) async {
              if (action == 'rename') {
                final renamed = await _renamePlaylist(context, app, name);
                if (renamed && context.mounted && Navigator.canPop(context)) {
                  Navigator.pop(context);
                }
              } else if (action == 'delete') {
                final deleted = await _confirmDeletePlaylist(context, app, name);
                if (deleted && context.mounted && Navigator.canPop(context)) {
                  Navigator.pop(context);
                }
              }
            },
            itemBuilder: (context) => const [
              PopupMenuItem(
                value: 'rename',
                child: Row(
                  children: [
                    Icon(Icons.edit_outlined, size: 19),
                    SizedBox(width: 10),
                    Text('Rename'),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(Icons.delete_outline, size: 19),
                    SizedBox(width: 10),
                    Text('Delete playlist'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: ListView.separated(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 26),
        itemCount: tracks.length + 1,
        separatorBuilder: (_, index) =>
            index == 0 ? const SizedBox(height: 18) : const SizedBox(height: 2),
        itemBuilder: (context, index) {
          if (index == 0) {
            return Column(
              children: [
                Row(
                  children: [
                    if (tracks.isNotEmpty)
                      _Artwork(track: tracks.first, size: 86)
                    else
                      Container(
                        width: 86,
                        height: 86,
                        decoration: BoxDecoration(
                          color: palette.surface,
                          borderRadius: BorderRadius.circular(19),
                        ),
                        child: Icon(
                          Icons.queue_music_rounded,
                          size: 38,
                          color: palette.accent,
                        ),
                      ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            '${tracks.length} ${tracks.length == 1 ? 'song' : 'songs'}',
                            style: TextStyle(
                              color: palette.secondary,
                              fontSize: 12,
                            ),
                          ),
                          if (tracks.isEmpty) ...[
                            const SizedBox(height: 5),
                            const Text(
                              'Add songs from your music library.',
                              style: TextStyle(
                                color: Colors.white54,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                if (tracks.isNotEmpty) ...[
                  const SizedBox(height: 19),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () async {
                            await app.setShuffle(false);
                            await app.playTrack(tracks.first, source: tracks);
                          },
                          icon: const Icon(Icons.play_arrow_rounded),
                          label: const Text('Play all'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            await app.setShuffle(true);
                            await app.playTrack(tracks.first, source: tracks);
                          },
                          icon: const Icon(Icons.shuffle_rounded),
                          label: const Text('Shuffle'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: palette.secondary,
                            side: BorderSide(
                              color: palette.accent.withValues(alpha: 0.35),
                            ),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(15),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 7),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'TRACKS',
                      style: TextStyle(
                        color: palette.accent,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.7,
                      ),
                    ),
                  ),
                ],
              ],
            );
          }

          final track = tracks[index - 1];
          return _TrackTile(
            track: track,
            playing: app.currentTrack?.id == track.id,
            liked: app.favorites.contains(track.id),
            onPlay: () => app.playTrack(track, source: tracks),
            onLike: () => app.toggleFavorite(track),
            onMore: () => _showPlaylistTrackOptions(context, app, name, track),
          );
        },
      ),
    );
  }
}

Future<void> _showPlaylistTrackOptions(
  BuildContext context,
  AurelController app,
  String playlistName,
  LocalTrack track,
) async {
  await showModalBottomSheet<void>(
    context: context,
    backgroundColor: app.theme.surface,
    showDragHandle: true,
    builder: (sheetContext) => SafeArea(
      child: Wrap(
        children: [
          ListTile(
            leading: const Icon(Icons.play_arrow_rounded),
            title: const Text('Play now'),
            onTap: () async {
              Navigator.pop(sheetContext);
              final source = app.tracksForPlaylist(playlistName);
              await app.playTrack(track, source: source);
            },
          ),
          ListTile(
            leading: const Icon(Icons.playlist_play_rounded),
            title: const Text('Play next'),
            onTap: () async {
              Navigator.pop(sheetContext);
              await app.playNext(track);
            },
          ),
          ListTile(
            leading: const Icon(Icons.remove_circle_outline),
            title: const Text('Remove from this playlist'),
            onTap: () async {
              Navigator.pop(sheetContext);
              await app.removeFromPlaylist(playlistName, track);
            },
          ),
        ],
      ),
    ),
  );
}

class _SettingsScreen extends StatelessWidget {
  const _SettingsScreen();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AurelController>();
    final palette = app.theme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(18, 0, 18, 24),
      children: [
        const Text('Appearance', style: TextStyle(
          fontSize: 19, fontWeight: FontWeight.w700,
        )),
        const SizedBox(height: 10),
        if (app.selectedTheme == 'custom')
          Card(color: palette.surface, child: ListTile(
            leading: CircleAvatar(backgroundColor: Colors.transparent, child: Icon(Icons.auto_awesome, color: palette.accent)),
            title: const Text('AUREL · Wallpaper'),
            subtitle: const Text('Your photo gently shapes dark surfaces while champagne gold stays AUREL'),
            trailing: Icon(Icons.check_circle, color: palette.accent),
          )),
        for (final theme in AurelThemeData.presets.values)
          Card(
            color: theme.surface,
            child: ListTile(
              onTap: () => app.selectTheme(theme.id),
              leading: CircleAvatar(
                backgroundColor: theme.background,
                child: Icon(Icons.palette_outlined, color: theme.accent),
              ),
              title: Text(theme.name),
              trailing: app.selectedTheme == theme.id
                  ? Icon(Icons.check_circle, color: theme.accent)
                  : null,
            ),
          ),
        const SizedBox(height: 10),
        if (app.wallpaperPath != null)
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Image.file(
              File(app.wallpaperPath!),
              height: 150,
              fit: BoxFit.cover,
            ),
          ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: app.chooseWallpaper,
          icon: const Icon(Icons.image_outlined),
          label: const Text('Choose a photo from my phone'),
        ),
        if (app.wallpaperPath != null)
          TextButton.icon(
            onPressed: app.clearWallpaper,
            icon: const Icon(Icons.wallpaper_outlined),
            label: const Text('Remove wallpaper'),
          ),
        const Divider(height: 30),
        const Text('Playback', style: TextStyle(
          fontSize: 19, fontWeight: FontWeight.w700,
        )),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.timer_outlined),
          title: const Text('Sleep timer'),
          subtitle: Text(app.sleepTimerActive ? 'Timer is active' : 'Stop playback after a while'),
          onTap: () => _showSleepTimer(context, app),
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.timer_off_outlined),
          title: const Text('Cancel sleep timer'),
          onTap: app.cancelSleepTimer,
        ),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: const Icon(Icons.library_music_outlined),
          title: const Text('Rescan device music'),
          subtitle: Text('${app.tracks.length} songs found'),
          trailing: app.isScanning
              ? const SizedBox(
                  width: 18, height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : null,
          onTap: app.isScanning ? null : app.refreshLibrary,
        ),
        const Divider(height: 30),
        ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.shield_outlined, color: palette.accent),
          title: const Text('Private by design'),
          subtitle: const Text(
            'No account, no cloud upload. Your music, playlists and preferences stay on this device.',
          ),
        ),
        const ListTile(
          contentPadding: EdgeInsets.zero,
          leading: Icon(Icons.info_outline),
          title: Text('AUREL · Feel the Music'),
          subtitle: Text('Offline-first local music player'),
        ),
      ],
    );
  }

  Future<void> _showSleepTimer(
    BuildContext context,
    AurelController app,
  ) async {
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: app.theme.surface,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(title: Text('Stop playback after')),
            for (final minutes in [15, 30, 45, 60, 90])
              ListTile(
                leading: const Icon(Icons.timer_outlined),
                title: Text('$minutes minutes'),
                onTap: () {
                  app.setSleepTimer(Duration(minutes: minutes));
                  Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
    );
  }
}

class NowPlayingScreen extends StatelessWidget {
  const NowPlayingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AurelController>();
    final track = app.currentTrack;
    final palette = app.theme;
    if (track == null) {
      return const Scaffold(body: Center(child: Text('Nothing is playing')));
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: const Text('NOW PLAYING', style: TextStyle(
          fontSize: 12, letterSpacing: 2,
        )),
        centerTitle: true,
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(26, 8, 26, 20),
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight - 28),
              child: IntrinsicHeight(
                child: Column(
                  children: [
                    const Spacer(),
                    Hero(
                      tag: 'aurel-current-artwork',
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(26),
                        child: SizedBox(
                          width: math.min(constraints.maxWidth - 52, 340).toDouble(),
                          height: math.min(constraints.maxWidth - 52, 340).toDouble(),
                          child: _LargeArtwork(track: track),
                        ),
                      ),
                    ),
                    const SizedBox(height: 26),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                track.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 22, fontWeight: FontWeight.bold,
                                ),
                              ),
                              const SizedBox(height: 5),
                              Text(track.artist, style: const TextStyle(
                                color: Colors.white60,
                              )),
                            ],
                          ),
                        ),
                        IconButton(
                          onPressed: () => app.toggleFavorite(track),
                          icon: Icon(
                            app.favorites.contains(track.id)
                                ? Icons.favorite
                                : Icons.favorite_border,
                            color: palette.accent,
                            size: 28,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    StreamBuilder<Duration>(
                      stream: app.player.positionStream,
                      builder: (context, snapshot) {
                        final position = snapshot.data ?? Duration.zero;
                        final duration = app.player.duration ??
                            Duration(milliseconds: track.durationMs);
                        final totalMs = math.max(1, duration.inMilliseconds);
                        final progress = (position.inMilliseconds / totalMs)
                            .clamp(0.0, 1.0);
                        return Column(
                          children: [
                            _HarmonySeekBar(
                              progress: progress,
                              accent: palette.accent,
                              phase: position.inMilliseconds / 1000,
                              isPlaying: app.player.playing,
                              onSeek: (value) => app.player.seek(
                                Duration(milliseconds: (value * totalMs).round()),
                              ),
                            ),
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(_formatTime(position), style: const TextStyle(
                                  color: Colors.white54, fontSize: 11,
                                )),
                                Text(_formatTime(duration), style: const TextStyle(
                                  color: Colors.white54, fontSize: 11,
                                )),
                              ],
                            ),
                          ],
                        );
                      },
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                      children: [
                        IconButton(
                          onPressed: () => app.setShuffle(
                            !app.player.shuffleModeEnabled,
                          ),
                          icon: Icon(
                            Icons.shuffle,
                            color: app.player.shuffleModeEnabled
                                ? palette.accent
                                : Colors.white54,
                          ),
                        ),
                        IconButton(
                          onPressed: app.player.hasPrevious
                              ? app.player.seekToPrevious
                              : null,
                          icon: const Icon(Icons.skip_previous_rounded, size: 42),
                        ),
                        Container(
                          decoration: BoxDecoration(
                            color: palette.accent,
                            shape: BoxShape.circle,
                          ),
                          child: IconButton(
                            iconSize: 38,
                            color: palette.background,
                            onPressed: () => app.player.playing
                                ? app.player.pause()
                                : app.player.play(),
                            icon: Icon(
                              app.player.playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                            ),
                          ),
                        ),
                        IconButton(
                          onPressed: app.player.hasNext
                              ? app.player.seekToNext
                              : null,
                          icon: const Icon(Icons.skip_next_rounded, size: 42),
                        ),
                        IconButton(
                          onPressed: app.cycleRepeatMode,
                          icon: Icon(
                            app.player.loopMode == LoopMode.one
                                ? Icons.repeat_one
                                : Icons.repeat,
                            color: app.player.loopMode == LoopMode.off
                                ? Colors.white54
                                : palette.accent,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    DropdownButton<double>(
                      value: app.player.speed,
                      underline: const SizedBox.shrink(),
                      items: const [0.75, 1.0, 1.25, 1.5, 2.0]
                          .map((speed) => DropdownMenuItem(
                                value: speed,
                                child: Text('Playback speed  ${speed}x'),
                              ))
                          .toList(),
                      onChanged: (speed) {
                        if (speed != null) app.setSpeed(speed);
                      },
                    ),
                    const Spacer(),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  static String _formatTime(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    return value.inHours > 0
        ? '${value.inHours}:$minutes:$seconds'
        : '$minutes:$seconds';
  }
}

class _LargeArtwork extends StatelessWidget {
  const _LargeArtwork({required this.track});

  final LocalTrack track;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AurelController>();
    if (track.artworkUri == null) {
      return ColoredBox(
        color: app.theme.surface,
        child: Icon(Icons.music_note, size: 100, color: app.theme.accent),
      );
    }
    return FutureBuilder<Uint8List?>(
      future: app.getArtwork(track.artworkUri),
      builder: (context, snapshot) => snapshot.data == null
          ? ColoredBox(
              color: app.theme.surface,
              child: Icon(Icons.music_note, size: 100, color: app.theme.accent),
            )
          : Image.memory(
              snapshot.data!,
              fit: BoxFit.cover,
              cacheWidth: (340 * MediaQuery.devicePixelRatioOf(context)).round(),
              cacheHeight: (340 * MediaQuery.devicePixelRatioOf(context)).round(),
            ),
    );
  }
}

class _HarmonySeekBar extends StatelessWidget {
  const _HarmonySeekBar({
    required this.progress,
    required this.accent,
    required this.phase,
    required this.isPlaying,
    required this.onSeek,
  });

  final double progress;
  final Color accent;
  final double phase;
  final bool isPlaying;
  final ValueChanged<double> onSeek;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) => GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (details) => onSeek(
          (details.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0),
        ),
        onHorizontalDragUpdate: (details) => onSeek(
          (details.localPosition.dx / constraints.maxWidth).clamp(0.0, 1.0),
        ),
        child: SizedBox(
          height: 38,
          width: double.infinity,
          child: CustomPaint(
            painter: _HarmonyPainter(
              progress: progress,
              accent: accent,
              phase: phase,
              isPlaying: isPlaying,
            ),
          ),
        ),
      ),
    );
  }
}

class _HarmonyPainter extends CustomPainter {
  const _HarmonyPainter({
    required this.progress,
    required this.accent,
    required this.phase,
    required this.isPlaying,
  });

  final double progress;
  final Color accent;
  final double phase;
  final bool isPlaying;

  @override
  void paint(Canvas canvas, Size size) {
    const count = 64;
    const gap = 2.2;
    final barWidth = (size.width - gap * (count - 1)) / count;
    final center = size.height / 2;
    final motion = isPlaying ? phase * 2.2 : 0.0;

    for (var index = 0; index < count; index++) {
      final wavePhase = index / (count - 1);
      final wave = math.sin(wavePhase * math.pi * 8) * 0.5 + 0.5;
      final envelope = 0.2 + wave * 0.72;
      final pulse = isPlaying
          ? 0.84 +
              0.16 *
                  ((math.sin(motion + wavePhase * math.pi * 5) + 1) / 2)
          : 0.92;
      final height = 4 + (size.height - 8) * envelope * pulse;
      final x = index * (barWidth + gap);
      final paint = Paint()
        ..color = wavePhase <= progress ? accent : Colors.white24;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x + barWidth / 2, center),
            width: barWidth,
            height: height,
          ),
          const Radius.circular(3),
        ),
        paint,
      );
    }
    canvas.drawCircle(
      Offset(size.width * progress, center),
      4,
      Paint()..color = accent,
    );
  }

  @override
  bool shouldRepaint(covariant _HarmonyPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.accent != accent ||
      oldDelegate.phase != phase ||
      oldDelegate.isPlaying != isPlaying;
}

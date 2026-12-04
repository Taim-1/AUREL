import 'dart:io';
import 'dart:typed_data';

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
    final accent = palette.accent;
    final tracks = _tab == 1 ? app.favoriteTracks() : app.visibleTracks;

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
              child: Row(
                children: [
                  Container(
                    width: 43,
                    height: 43,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: accent.withValues(alpha: .5)),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Image.asset(
                      'assets/branding/aurel_app_icon.jpg',
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 12),
                  const Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'AUREL',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 3,
                          ),
                        ),
                        Text(
                          'FEEL THE MUSIC',
                          style: TextStyle(
                            fontSize: 9,
                            letterSpacing: 2,
                            color: Colors.white60,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Refresh music library',
                    onPressed: app.isScanning ? null : app.refreshLibrary,
                    icon: app.isScanning
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh_rounded),
                  ),
                  IconButton(
                    tooltip: 'Appearance',
                    onPressed: () => _openAppearance(context),
                    icon: const Icon(Icons.palette_outlined),
                  ),
                ],
              ),
            ),
            if (_searching)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
                child: TextField(
                  controller: _search,
                  autofocus: true,
                  onChanged: (value) => context
                      .read<AurelController>()
                      .searchQuery = value,
                  decoration: InputDecoration(
                    hintText: 'Search songs, artists, albums',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: IconButton(
                      onPressed: () {
                        _search.clear();
                        app.searchQuery = '';
                        setState(() => _searching = false);
                      },
                      icon: const Icon(Icons.close),
                    ),
                    filled: true,
                    fillColor: palette.surface.withValues(alpha: .88),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(18),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _tab == 1 ? 'Your favourites' : 'Your music',
                      style: const TextStyle(
                        fontSize: 27,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => setState(() => _searching = !_searching),
                    icon: const Icon(Icons.search_rounded),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_horiz_rounded),
                    onSelected: (value) {
                      if (value == 'themes') {
                        _openAppearance(context);
                      }
                      if (value == 'timer') {
                        _openSleepTimer(context);
                      }
                      if (value == 'scan') {
                        app.refreshLibrary();
                      }
                    },
                    itemBuilder: (context) => const [
                      PopupMenuItem(value: 'themes', child: Text('Themes & wallpaper')),
                      PopupMenuItem(value: 'timer', child: Text('Sleep timer')),
                      PopupMenuItem(value: 'scan', child: Text('Rescan music')),
                    ],
                  ),
                ],
              ),
            ),
            if (app.errorMessage != null)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: _Notice(
                  text: app.errorMessage!,
                  action: 'Allow access',
                  onTap: app.refreshLibrary,
                ),
              ),
            Expanded(
              child: app.isScanning && app.tracks.isEmpty
                  ? const Center(child: CircularProgressIndicator())
                  : tracks.isEmpty
                      ? _EmptyLibrary(
                          onScan: app.refreshLibrary,
                          scanning: app.isScanning,
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 130),
                          itemCount: tracks.length,
                          separatorBuilder: (context, index) =>
                              const SizedBox(height: 3),
                          itemBuilder: (context, index) => _TrackTile(
                            track: tracks[index],
                            playing: app.currentTrack?.id == tracks[index].id &&
                                app.player.playing,
                            onTap: () => app.playTrack(
                              tracks[index],
                              source: tracks,
                            ),
                            onFavorite: () => app.toggleFavorite(tracks[index]),
                            onMore: () => _trackMenu(context, tracks[index]),
                          ),
                        ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          decoration: BoxDecoration(
            color: palette.background.withValues(alpha: .96),
            border: Border(top: BorderSide(color: accent.withValues(alpha: .2))),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (app.currentTrack != null) _MiniPlayer(onOpen: () => _openPlayer(context)),
              NavigationBar(
                height: 66,
                backgroundColor: Colors.transparent,
                selectedIndex: _tab,
                onDestinationSelected: (value) => setState(() => _tab = value),
                destinations: const [
                  NavigationDestination(icon: Icon(Icons.music_note), label: 'Songs'),
                  NavigationDestination(icon: Icon(Icons.favorite_border), label: 'Liked'),
                  NavigationDestination(icon: Icon(Icons.palette_outlined), label: 'Themes'),
                  NavigationDestination(icon: Icon(Icons.tune), label: 'Settings'),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openAppearance(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const AppearanceScreen()),
    );
  }

  void _openPlayer(BuildContext context) {
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => const NowPlayingScreen()),
    );
  }

  void _openSleepTimer(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: context.read<AurelController>().theme.surface,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Sleep timer', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold)),
              const SizedBox(height: 12),
              for (final minutes in [15, 30, 45, 60, 90])
                ListTile(
                  title: Text('$minutes minutes'),
                  onTap: () {
                    context.read<AurelController>().setSleepTimer(Duration(minutes: minutes));
                    Navigator.pop(context);
                  },
                ),
              TextButton(
                onPressed: () {
                  context.read<AurelController>().cancelSleepTimer();
                  Navigator.pop(context);
                },
                child: const Text('Cancel timer'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _trackMenu(BuildContext context, LocalTrack track) {
    final app = context.read<AurelController>();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: app.theme.surface,
      builder: (context) => SafeArea(
        child: Wrap(
          children: [
            ListTile(
              leading: const Icon(Icons.play_arrow),
              title: const Text('Play next'),
              onTap: () async {
                final current = app.queue;
                final next = [...current];
                final index = app.currentIndex.clamp(0, next.length);
                next.insert(index + 1, track);
                await app.playTrack(next.first, source: next);
                Navigator.pop(context);
              },
            ),
            ListTile(
              leading: const Icon(Icons.playlist_add),
              title: const Text('Create playlist'),
              onTap: () async {
                final name = await _askName(context, 'New playlist');
                if (!context.mounted) return;
                Navigator.pop(context);
                if (name != null) {
                  await app.createPlaylist(name);
                  await app.addToPlaylist(name, track);
                }
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<String?> _askName(BuildContext context, String title) async {
    final input = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: TextField(controller: input, autofocus: true),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, input.text), child: const Text('Save')),
        ],
      ),
    );
  }
}

class _TrackTile extends StatelessWidget {
  const _TrackTile({
    required this.track,
    required this.playing,
    required this.onTap,
    required this.onFavorite,
    required this.onMore,
  });

  final LocalTrack track;
  final bool playing;
  final VoidCallback onTap;
  final VoidCallback onFavorite;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AurelController>();
    final accent = app.theme.accent;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 5, vertical: 3),
      onTap: onTap,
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
        width: 92,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            IconButton(
              visualDensity: VisualDensity.compact,
              onPressed: onFavorite,
              icon: Icon(
                app.favorites.contains(track.id)
                    ? Icons.favorite
                    : Icons.favorite_border,
                color: app.favorites.contains(track.id) ? accent : Colors.white54,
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
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: size,
        height: size,
        color: context.watch<AurelController>().theme.surface,
        child: track.artworkUri == null
            ? const Icon(Icons.music_note_rounded, color: Colors.white38)
            : FutureBuilder<Uint8List?>(
                future: context.read<AurelController>().getArtwork(track.artworkUri),
                builder: (context, snapshot) => snapshot.data == null
                    ? const Icon(Icons.music_note_rounded, color: Colors.white38)
                    : Image.memory(snapshot.data!, fit: BoxFit.cover),
              ),
      ),
    );
  }
}

class _EmptyLibrary extends StatelessWidget {
  const _EmptyLibrary({required this.onScan, required this.scanning});
  final VoidCallback onScan;
  final bool scanning;

  @override
  Widget build(BuildContext context) {
    final accent = context.watch<AurelController>().theme.accent;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(34),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.library_music_outlined, size: 68, color: accent),
            const SizedBox(height: 18),
            const Text('Your music, beautifully organised', textAlign: TextAlign.center, style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            const Text('AUREL scans audio files on this device. Your music stays on your phone.', textAlign: TextAlign.center, style: TextStyle(color: Colors.white60, height: 1.5)),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: scanning ? null : onScan,
              icon: const Icon(Icons.folder_open),
              label: const Text('Scan my music'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice({required this.text, required this.action, required this.onTap});
  final String text;
  final String action;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        color: Colors.orange.withValues(alpha: .12),
        child: ListTile(
          title: Text(text, style: const TextStyle(fontSize: 12)),
          trailing: TextButton(onPressed: onTap, child: Text(action)),
        ),
      );
}

class _MiniPlayer extends StatelessWidget {
  const _MiniPlayer({required this.onOpen});
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AurelController>();
    final track = app.currentTrack!;
    final accent = app.theme.accent;
    return InkWell(
      onTap: onOpen,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 14, 7),
        child: Row(
          children: [
            _Artwork(track: track, size: 42),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(track.artist, maxLines: 1, style: const TextStyle(color: Colors.white60, fontSize: 11)),
                ],
              ),
            ),
            IconButton(
              onPressed: app.player.hasPrevious ? app.player.seekToPrevious : null,
              icon: const Icon(Icons.skip_previous),
            ),
            IconButton(
              onPressed: () => app.player.playing ? app.player.pause() : app.player.play(),
              icon: Icon(app.player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded, color: accent, size: 29),
            ),
            IconButton(
              onPressed: app.player.hasNext ? app.player.seekToNext : null,
              icon: const Icon(Icons.skip_next),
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
    if (track == null) return const Scaffold(body: Center(child: Text('Nothing is playing')));
    final accent = app.theme.accent;
    return Scaffold(
      backgroundColor: app.theme.background,
      appBar: AppBar(
        title: const Text('NOW PLAYING', style: TextStyle(fontSize: 12, letterSpacing: 2)),
        centerTitle: true,
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(28, 12, 28, 20),
          child: Column(
            children: [
              const Spacer(),
              Hero(
                tag: 'now-playing-art',
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(26),
                  child: Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(maxHeight: 340),
                    color: app.theme.surface,
                    child: track.artworkUri == null
                        ? const AspectRatio(aspectRatio: 1, child: Icon(Icons.music_note, size: 100))
                        : FutureBuilder<Uint8List?>(
                            future: app.getArtwork(track.artworkUri),
                            builder: (context, snapshot) => snapshot.data == null
                                ? const AspectRatio(aspectRatio: 1, child: Icon(Icons.music_note, size: 100))
                                : Image.memory(snapshot.data!, fit: BoxFit.cover),
                          ),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(track.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 5),
                        Text(track.artist, style: const TextStyle(color: Colors.white60)),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => app.toggleFavorite(track),
                    icon: Icon(app.favorites.contains(track.id) ? Icons.favorite : Icons.favorite_border, color: accent, size: 28),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              StreamBuilder<Duration>(
                stream: app.player.positionStream,
                builder: (context, snapshot) {
                  final position = snapshot.data ?? Duration.zero;
                  final total = app.player.duration ?? Duration(milliseconds: track.durationMs);
                  final max = total.inMilliseconds.toDouble().clamp(1, double.infinity).toDouble();
                  return Column(
                    children: [
                      Slider(
                        value: position.inMilliseconds.toDouble().clamp(0, max).toDouble(),
                        max: max,
                        onChanged: (value) => app.player.seek(Duration(milliseconds: value.round())),
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(_time(position), style: const TextStyle(color: Colors.white54, fontSize: 11)),
                          Text(_time(total), style: const TextStyle(color: Colors.white54, fontSize: 11)),
                        ],
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  IconButton(
                    onPressed: () => app.setShuffle(!app.player.shuffleModeEnabled),
                    icon: Icon(Icons.shuffle, color: app.player.shuffleModeEnabled ? accent : Colors.white54),
                  ),
                  IconButton(
                    onPressed: app.player.hasPrevious ? app.player.seekToPrevious : null,
                    icon: const Icon(Icons.skip_previous_rounded, size: 42),
                  ),
                  Container(
                    decoration: BoxDecoration(color: accent, shape: BoxShape.circle),
                    child: IconButton(
                      iconSize: 38,
                      color: app.theme.background,
                      onPressed: () => app.player.playing ? app.player.pause() : app.player.play(),
                      icon: Icon(app.player.playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                    ),
                  ),
                  IconButton(
                    onPressed: app.player.hasNext ? app.player.seekToNext : null,
                    icon: const Icon(Icons.skip_next_rounded, size: 42),
                  ),
                  IconButton(
                    onPressed: app.cycleRepeatMode,
                    icon: Icon(
                      app.player.loopMode == LoopMode.one ? Icons.repeat_one : Icons.repeat,
                      color: app.player.loopMode == LoopMode.off ? Colors.white54 : accent,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(Icons.speed, size: 18, color: Colors.white60),
                  const SizedBox(width: 8),
                  DropdownButton<double>(
                    value: app.player.speed,
                    underline: const SizedBox.shrink(),
                    items: const <double>[0.75, 1.0, 1.25, 1.5, 2.0]
                        .map((speed) => DropdownMenuItem(value: speed, child: Text('${speed}x')))
                        .toList(),
                    onChanged: (speed) {
                      if (speed != null) {
                        app.setSpeed(speed);
                      }
                    },
                  ),
                ],
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }

  static String _time(Duration value) {
    final minutes = value.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = value.inSeconds.remainder(60).toString().padLeft(2, '0');
    final hours = value.inHours;
    return hours > 0 ? '$hours:$minutes:$seconds' : '$minutes:$seconds';
  }
}

class AppearanceScreen extends StatelessWidget {
  const AppearanceScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AurelController>();
    final palette = app.theme;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(title: const Text('Themes & wallpaper')),
      body: ListView(
        padding: const EdgeInsets.all(18),
        children: [
          const Text('Choose your atmosphere', style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          const Text('Personalise AUREL with a colour palette or your own photo.', style: TextStyle(color: Colors.white60)),
          const SizedBox(height: 18),
          for (final theme in AurelThemeData.presets.values)
            Card(
              color: theme.surface,
              clipBehavior: Clip.antiAlias,
              child: ListTile(
                onTap: () => app.selectTheme(theme.id),
                leading: CircleAvatar(backgroundColor: theme.background, child: Icon(Icons.palette, color: theme.accent)),
                title: Text(theme.name),
                subtitle: const Text('Colour palette'),
                trailing: app.selectedTheme == theme.id ? Icon(Icons.check_circle, color: theme.accent) : null,
              ),
            ),
          const SizedBox(height: 18),
          if (app.wallpaperPath != null)
            ClipRRect(
              borderRadius: BorderRadius.circular(18),
              child: Image.file(File(app.wallpaperPath!), height: 180, fit: BoxFit.cover),
            ),
          const SizedBox(height: 10),
          FilledButton.icon(
            onPressed: app.chooseWallpaper,
            icon: const Icon(Icons.image_outlined),
            label: const Text('Choose photo from my phone'),
          ),
          if (app.wallpaperPath != null)
            TextButton.icon(
              onPressed: app.clearWallpaper,
              icon: const Icon(Icons.delete_outline),
              label: const Text('Remove wallpaper'),
            ),
        ],
      ),
    );
  }
}

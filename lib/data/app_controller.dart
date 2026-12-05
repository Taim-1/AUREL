import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart' show Color, FileImage;
import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:path_provider/path_provider.dart';
import 'package:palette_generator_plus/palette_generator_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../theme/aurel_theme.dart';
import 'local_track.dart';

class AurelController extends ChangeNotifier {
  static const _media = MethodChannel('com.aurel.aurel/media');
  static const _favoritesKey = 'aurel.v2.favorites';
  static const _themeKey = 'aurel.v2.theme';
  static const _wallpaperKey = 'aurel.v2.wallpaper';
  static const _wallpaperDominantKey = 'aurel.v2.wallpaper.dominant';
  static const _wallpaperAccentKey = 'aurel.v2.wallpaper.accent';
  static const _wallpaperSecondaryKey = 'aurel.v2.wallpaper.secondary';
  static const _playlistsKey = 'aurel.v2.playlists';
  static const _notificationPromptedKey = 'aurel.v2.notification_prompted';

  final AudioPlayer player = AudioPlayer();
  final ImagePicker _picker = ImagePicker();
  final List<LocalTrack> tracks = [];
  final Set<String> favorites = {};
  final Map<String, List<String>> playlists = {};
  final Map<String, Future<Uint8List?>> _artworkRequests = {};

  List<LocalTrack> queue = [];
  int currentIndex = -1;
  String selectedTheme = 'champagne';
  AurelThemeData? _wallpaperTheme;
  String? wallpaperPath;
  String? errorMessage;
  bool isScanning = false;
  bool permissionGranted = false;
  String searchQuery = '';
  Timer? _sleepTimer;
  StreamSubscription<int?>? _indexSubscription;
  StreamSubscription<PlayerState>? _stateSubscription;

  LocalTrack? get currentTrack =>
      currentIndex >= 0 && currentIndex < queue.length
          ? queue[currentIndex]
          : null;

  bool get sleepTimerActive => _sleepTimer?.isActive ?? false;

  AurelThemeData get theme => selectedTheme == 'custom' && _wallpaperTheme != null ? _wallpaperTheme! : AurelThemeData.presets[selectedTheme] ?? AurelThemeData.presets['champagne']!;

  List<LocalTrack> get visibleTracks {
    final query = searchQuery.trim().toLowerCase();
    if (query.isEmpty) return tracks;
    return tracks.where((track) {
      return track.title.toLowerCase().contains(query) ||
          track.artist.toLowerCase().contains(query) ||
          track.album.toLowerCase().contains(query);
    }).toList(growable: false);
  }

  Future<void> initialize() async {
    final prefs = await SharedPreferences.getInstance();
    favorites.addAll(prefs.getStringList(_favoritesKey) ?? const []);
    selectedTheme = prefs.getString(_themeKey) ?? 'champagne';
    if (selectedTheme != 'champagne' && selectedTheme != 'custom') {
      selectedTheme = 'champagne';
      await prefs.setString(_themeKey, selectedTheme);
    }
    wallpaperPath = prefs.getString(_wallpaperKey);
    final d = prefs.getInt(_wallpaperDominantKey);
    final a = prefs.getInt(_wallpaperAccentKey);
    final s = prefs.getInt(_wallpaperSecondaryKey);
    if (d != null && a != null && s != null) {
      _wallpaperTheme = AurelThemeData.fromWallpaper(dominant: Color(d), accent: Color(a), secondary: Color(s));
    }
    if (selectedTheme == 'custom' && (_wallpaperTheme == null || wallpaperPath == null)) {
      selectedTheme = 'champagne';
      await prefs.setString(_themeKey, selectedTheme);
    }
    if (wallpaperPath != null && !await File(wallpaperPath!).exists()) {
      wallpaperPath = null;
      await prefs.remove(_wallpaperKey);
      if (selectedTheme == 'custom') {
        selectedTheme = 'champagne';
        await prefs.setString(_themeKey, selectedTheme);
      }
    }

    final rawPlaylists = prefs.getString(_playlistsKey);
    if (rawPlaylists != null) {
      try {
        final decoded = jsonDecode(rawPlaylists) as Map<String, dynamic>;
        for (final entry in decoded.entries) {
          final values = entry.value;
          if (values is List) {
            playlists[entry.key] =
                values.map((value) => value.toString()).toList();
          }
        }
      } on FormatException {
        playlists.clear();
      } on TypeError {
        playlists.clear();
      }
    }

    _indexSubscription = player.currentIndexStream.listen((index) {
      currentIndex = index ?? -1;
      notifyListeners();
    });
    _stateSubscription =
        player.playerStateStream.listen((_) => notifyListeners());
    notifyListeners();
  }

  void setSearchQuery(String value) {
    searchQuery = value;
    notifyListeners();
  }

  Future<void> refreshLibrary() async {
    if (isScanning) return;
    isScanning = true;
    errorMessage = null;
    notifyListeners();

    try {
      final prefs = await SharedPreferences.getInstance();
      permissionGranted =
          await _media.invokeMethod<bool>('requestAudioPermission') ?? false;
      if (!permissionGranted) {
        tracks.clear();
        errorMessage = 'Allow audio access to scan music on this device.';
      } else {
        if (!(prefs.getBool(_notificationPromptedKey) ?? false)) {
          try {
            await _media.invokeMethod<bool>('requestNotificationPermission');
          } on PlatformException {
            // Notification access is optional and can be changed in Android settings.
          } finally {
            await prefs.setBool(_notificationPromptedKey, true);
          }
        }
        final result =
            await _media.invokeMethod<List<dynamic>>('queryAudio') ?? [];
        // MediaStore can surface the same item through multiple collections.
        // Keep one stable entry per MediaStore ID and ignore malformed rows.
        final uniqueTracks = <String, LocalTrack>{};
        for (final item in result.whereType<Map<dynamic, dynamic>>()) {
          final track = LocalTrack.fromMap(item);
          if (track.id.isEmpty || track.uri.isEmpty || track.durationMs <= 0) {
            continue;
          }
          uniqueTracks.putIfAbsent(track.id, () => track);
        }
        final found = uniqueTracks.values.toList()
          ..sort((a, b) =>
              a.title.toLowerCase().compareTo(b.title.toLowerCase()));
        tracks
          ..clear()
          ..addAll(found);
      }
    } on PlatformException catch (error) {
      errorMessage = error.message ?? 'Could not read the music library.';
    } catch (_) {
      errorMessage = 'Could not read the music library. Please try again.';
    } finally {
      isScanning = false;
      notifyListeners();
    }
  }

  Future<Uint8List?> getArtwork(String? uri) {
    if (uri == null || uri.isEmpty) return Future.value(null);
    final existingRequest = _artworkRequests[uri];
    if (existingRequest != null) return existingRequest;

    // Retain completed Futures for stable FutureBuilder rendering, but keep
    // the cache bounded so browsing a huge library cannot grow memory forever.
    if (_artworkRequests.length >= 96) {
      _artworkRequests.remove(_artworkRequests.keys.first);
    }
    final request = _loadArtwork(uri);
    _artworkRequests[uri] = request;
    return request;
  }

  Future<Uint8List?> _loadArtwork(String uri) async {
    try {
      return await _media.invokeMethod<Uint8List>('getArtwork', {'uri': uri});
    } on PlatformException {
      _artworkRequests.remove(uri);
      return null;
    } on MissingPluginException {
      _artworkRequests.remove(uri);
      return null;
    } catch (_) {
      // Artwork is optional: a failed thumbnail must never break playback/UI.
      _artworkRequests.remove(uri);
      return null;
    }
  }

  Future<void> playTrack(LocalTrack track, {List<LocalTrack>? source}) async {
    final items = source ?? tracks;
    if (items.isEmpty) return;
    final index = items.indexWhere((item) => item.id == track.id);
    if (index < 0) return;
    queue = List<LocalTrack>.of(items);
    currentIndex = index;
    errorMessage = null;
    notifyListeners();
    try {
      await player.setAudioSources(
        queue.map(_audioSource).toList(growable: false),
        initialIndex: currentIndex,
        initialPosition: Duration.zero,
      );
      await player.play();
    } catch (_) {
      errorMessage = 'This audio file could not be played.';
      notifyListeners();
    }
  }

  Future<void> playNext(LocalTrack track) async {
    if (queue.isEmpty || currentIndex < 0) {
      await playTrack(track);
      return;
    }
    final insertionIndex = currentIndex + 1;
    await player.insertAudioSource(insertionIndex, _audioSource(track));
    queue = [
      ...queue.take(insertionIndex),
      track,
      ...queue.skip(insertionIndex),
    ];
    notifyListeners();
  }

  AudioSource _audioSource(LocalTrack track) => AudioSource.uri(
        Uri.parse(track.uri),
        tag: MediaItem(
          id: track.id,
          title: track.title,
          artist: track.artist,
          album: track.album,
          artUri:
              track.artworkUri == null ? null : Uri.parse(track.artworkUri!),
        ),
      );

  Future<void> toggleFavorite(LocalTrack track) async {
    if (!favorites.add(track.id)) favorites.remove(track.id);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(_favoritesKey, favorites.toList());
    notifyListeners();
  }

  Future<void> selectTheme(String id) async {
    if (id != 'champagne') return;
    selectedTheme = id;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_themeKey, id);
    notifyListeners();
  }

  Future<void> chooseWallpaper() async {
    final image = await _picker.pickImage(
      source: ImageSource.gallery,
      imageQuality: 88,
      maxWidth: 2200,
    );
    if (image == null) return;

    final previousWallpaperPath = wallpaperPath;
    final directory = await getApplicationSupportDirectory();
    final extension = image.path.contains('.')
        ? image.path.split('.').last.toLowerCase()
        : 'jpg';
    final destination = File('${directory.path}/aurel_wallpaper.$extension');
    await File(image.path).copy(destination.path);
    Color dominant = const Color(0xFF25252A);
    Color accent = const Color(0xFFD9BC91);
    Color secondary = const Color(0xFFF1DEC1);
    try {
      final palette = await PaletteGenerator.fromImageProvider(
        FileImage(destination),
        maximumColorCount: 16,
        timeout: const Duration(seconds: 15),
      );
      dominant = palette.dominantColor?.color ?? dominant;
      accent = palette.vibrantColor?.color ??
          palette.lightVibrantColor?.color ??
          palette.mutedColor?.color ??
          dominant;
      secondary = palette.lightMutedColor?.color ??
          palette.darkVibrantColor?.color ??
          palette.mutedColor?.color ??
          accent;
    } catch (_) {
      // Keep wallpaper selection reliable even if color sampling fails.
    }
    _wallpaperTheme = AurelThemeData.fromWallpaper(dominant: dominant, accent: accent, secondary: secondary);
    wallpaperPath = destination.path;
    selectedTheme = 'custom';
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_wallpaperKey, wallpaperPath!);
    await prefs.setString(_themeKey, selectedTheme);
    await prefs.setInt(_wallpaperDominantKey, dominant.toARGB32());
    await prefs.setInt(_wallpaperAccentKey, accent.toARGB32());
    await prefs.setInt(_wallpaperSecondaryKey, secondary.toARGB32());
    if (previousWallpaperPath != null && previousWallpaperPath != destination.path) {
      try {
        final previousFile = File(previousWallpaperPath);
        if (await previousFile.exists()) await previousFile.delete();
      } on FileSystemException {
        // A stale wallpaper must never prevent the new selection from applying.
      }
    }
    notifyListeners();
  }

  Future<void> clearWallpaper() async {
    final path = wallpaperPath;
    wallpaperPath = null;
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_wallpaperKey);
    await prefs.remove(_wallpaperDominantKey);
    await prefs.remove(_wallpaperAccentKey);
    await prefs.remove(_wallpaperSecondaryKey);
    _wallpaperTheme = null;
    if (selectedTheme == 'custom') {
      selectedTheme = 'champagne';
      await prefs.setString(_themeKey, selectedTheme);
    }
    if (path != null) {
      final file = File(path);
      if (await file.exists()) await file.delete();
    }
    notifyListeners();
  }

  Future<bool> createPlaylist(String name) async {
    final value = name.trim();
    if (value.isEmpty ||
        playlists.keys.any(
          (existing) => existing.toLowerCase() == value.toLowerCase(),
        )) {
      return false;
    }
    playlists[value] = [];
    await _savePlaylists();
    notifyListeners();
    return true;
  }

  Future<bool> renamePlaylist(String oldName, String newName) async {
    final value = newName.trim();
    if (value.isEmpty || !playlists.containsKey(oldName)) return false;
    if (value == oldName) return true;
    final duplicate = playlists.keys.any(
      (existing) =>
          existing != oldName && existing.toLowerCase() == value.toLowerCase(),
    );
    if (duplicate) return false;

    final updated = <String, List<String>>{};
    for (final entry in playlists.entries) {
      updated[entry.key == oldName ? value : entry.key] = entry.value;
    }
    playlists
      ..clear()
      ..addAll(updated);
    await _savePlaylists();
    notifyListeners();
    return true;
  }

  Future<void> deletePlaylist(String name) async {
    playlists.remove(name);
    await _savePlaylists();
    notifyListeners();
  }

  Future<void> addToPlaylist(String name, LocalTrack track) async {
    final list = playlists[name];
    if (list == null || list.contains(track.id)) return;
    list.add(track.id);
    await _savePlaylists();
    notifyListeners();
  }

  Future<void> removeFromPlaylist(String name, LocalTrack track) async {
    playlists[name]?.remove(track.id);
    await _savePlaylists();
    notifyListeners();
  }

  Future<void> _savePlaylists() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_playlistsKey, jsonEncode(playlists));
  }

  List<LocalTrack> favoriteTracks() =>
      tracks.where((track) => favorites.contains(track.id)).toList();

  List<LocalTrack> tracksForPlaylist(String name) {
    final ids = playlists[name] ?? const <String>[];
    final byId = {for (final track in tracks) track.id: track};
    return ids.map((id) => byId[id]).whereType<LocalTrack>().toList();
  }

  Future<void> setShuffle(bool enabled) async {
    await player.setShuffleModeEnabled(enabled);
    notifyListeners();
  }

  Future<void> cycleRepeatMode() async {
    final next = switch (player.loopMode) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => LoopMode.one,
      LoopMode.one => LoopMode.off,
    };
    await player.setLoopMode(next);
    notifyListeners();
  }

  Future<void> setSpeed(double speed) => player.setSpeed(speed);

  void setSleepTimer(Duration duration) {
    _sleepTimer?.cancel();
    _sleepTimer = Timer(duration, () {
      unawaited(player.pause());
      _sleepTimer = null;
      notifyListeners();
    });
    notifyListeners();
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _sleepTimer?.cancel();
    _indexSubscription?.cancel();
    _stateSubscription?.cancel();
    unawaited(player.dispose());
    super.dispose();
  }
}

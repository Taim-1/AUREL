import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:on_audio_query/on_audio_query.dart';

import '../../app/aurel_theme.dart';
import '../../app/providers.dart';
import 'music_library_controller.dart';

class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(musicLibraryProvider.notifier).scan(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final library = ref.watch(musicLibraryProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Your music'),
        actions: [
          IconButton(
            tooltip: 'Scan again',
            onPressed: () => ref.read(musicLibraryProvider.notifier).scan(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: library.when(
        loading: () => const Center(
          child: CircularProgressIndicator(color: AurelColors.champagne),
        ),
        error: (error, _) => _LibraryMessage(
          title: 'Music access needed',
          message: error.toString(),
          actionLabel: 'Try again',
          onAction: () => ref.read(musicLibraryProvider.notifier).scan(),
        ),
        data: (songs) {
          if (songs.isEmpty) {
            return _LibraryMessage(
              title: 'No music found yet',
              message:
                  'AUREL looks for music tracks on this device. Voice recordings are filtered out where Android provides enough information.',
              actionLabel: 'Scan again',
              onAction: () => ref.read(musicLibraryProvider.notifier).scan(),
            );
          }
          return ListView.separated(
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(18, 8, 18, 28),
            itemCount: songs.length,
            separatorBuilder: (_, __) => const Divider(height: 1, indent: 66),
            itemBuilder: (context, index) {
              final song = songs[index];
              final artist = song.artist?.trim();
              final album = song.album?.trim();
              final subtitle = (artist != null && artist.isNotEmpty)
                  ? artist
                  : ((album != null && album.isNotEmpty)
                      ? album
                      : 'Unknown artist');
              return ListTile(
                contentPadding: const EdgeInsets.symmetric(vertical: 5),
                leading: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: QueryArtworkWidget(
                    id: song.id,
                    type: ArtworkType.AUDIO,
                    artworkBorder: BorderRadius.zero,
                    artworkWidth: 52,
                    artworkHeight: 52,
                    nullArtworkWidget: Container(
                      width: 52,
                      height: 52,
                      color: AurelColors.surfaceRaised,
                      child: const Icon(
                        Icons.music_note_rounded,
                        color: AurelColors.champagne,
                      ),
                    ),
                  ),
                ),
                title: Text(
                  song.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: const Icon(Icons.more_horiz_rounded),
                onTap: () async {
                  await ref.read(audioHandlerProvider).playSongs(songs, index);
                },
              );
            },
          );
        },
      ),
    );
  }
}

class _LibraryMessage extends StatelessWidget {
  const _LibraryMessage({
    required this.title,
    required this.message,
    required this.actionLabel,
    required this.onAction,
  });

  final String title;
  final String message;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.library_music_rounded,
              color: AurelColors.champagne,
              size: 44,
            ),
            const SizedBox(height: 18),
            Text(
              title,
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 9),
            Text(
              message,
              style: const TextStyle(
                color: AurelColors.textSecondary,
                height: 1.5,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: onAction,
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}

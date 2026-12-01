import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/aurel_theme.dart';
import '../../data/models/track.dart';
import '../../data/services/aurel_controller.dart';
import 'album_art.dart';

class TrackTile extends StatelessWidget {
  const TrackTile({
    super.key,
    required this.track,
    this.queue,
    this.compact = false,
    this.downloadOnly = false,
  });

  final Track track;
  final List<Track>? queue;
  final bool compact;
  final bool downloadOnly;

  Future<void> _openReference(
    BuildContext context,
    String rawUrl,
    String label,
  ) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        (uri.hasPort && uri.port != 443)) {
      return;
    }

    try {
      final opened = await launchUrl(
        uri,
        mode: LaunchMode.externalApplication,
      );
      if (!opened && context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open the $label.')),
        );
      }
    } catch (_) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open the $label.')),
        );
      }
    }
  }

  void _showTrackInformation(BuildContext context) {
    final details = <String>[
      if (track.providerId == 'openverse')
        'Metadata provided by Openverse. AUREL is independent and is not endorsed or certified by Openverse.',
      'Artist: ${track.artist}',
      if (track.album.isNotEmpty) 'Album: ${track.album}',
      if (track.durationMs > 0)
        'Duration: ${Duration(milliseconds: track.durationMs).inMinutes}:'
            '${(Duration(milliseconds: track.durationMs).inSeconds % 60).toString().padLeft(2, '0')}',
      if (track.licenseName.isNotEmpty) 'Usage license: ${track.licenseName}',
      if (track.licenseUrl.isNotEmpty) 'Licence reference: ${track.licenseUrl}',
      if (track.attribution.isNotEmpty) 'Required credit: ${track.attribution}',
      if (track.sourceUrl.isNotEmpty) 'Source page: ${track.sourceUrl}',
      if (track.providerId == 'lastfm') 'Catalogue source: Last.fm',
      'Playback: AUREL only plays recordings that pass its source and downloadable-licence checks.',
      'Download: The full file is saved in AUREL private app storage when the source permits it.',
      'Audio storage: AUREL private app storage',
      if (track.providerId == 'internet_archive')
        'Rights notice: Internet Archive says rights information is often supplied by the uploader and it cannot guarantee an item’s copyright status. Review the item page and creator information before reuse.',
      if (track.providerId == 'wikimedia_commons')
        'Rights notice: The licence and author details are shown on the individual Commons file page. Review that page and follow its attribution and ShareAlike requirements.',
      if (track.canDownloadDirectly)
        'Download eligibility: The source URL and listed licence pass AUREL’s current technical policy checks. This is not a legal certification of the uploader’s ownership.',
      if (track.sourceUrl.isNotEmpty) 'Original source: ${track.sourceUrl}',
    ];

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: AurelColors.surfaceRaised,
        title: Text(track.title, maxLines: 2, overflow: TextOverflow.ellipsis),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SelectableText(
                details.join('\n\n'),
                style: const TextStyle(
                  color: AurelColors.muted,
                  fontSize: 12,
                  height: 1.5,
                ),
              ),
              if (track.licenseUrl.isNotEmpty || track.sourceUrl.isNotEmpty) ...[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 9,
                  runSpacing: 8,
                  children: [
                    if (track.licenseUrl.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () => _openReference(
                          context,
                          track.licenseUrl,
                          'licence page',
                        ),
                        icon: const Icon(Icons.policy_outlined, size: 16),
                        label: const Text('View licence'),
                      ),
                    if (track.sourceUrl.isNotEmpty)
                      OutlinedButton.icon(
                        onPressed: () => _openReference(
                          context,
                          track.sourceUrl,
                          'source page',
                        ),
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: const Text('View source'),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Future<void> _handlePlaylistAction(BuildContext context, String value) async {
    final controller = context.read<AurelController>();

    if (value == '__track_info__') {
      _showTrackInformation(context);
      return;
    }
    if (value == '__download__') {
      if (controller.isDownloading(track)) return;
      final error = await controller.downloadTrack(track);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error ?? 'Downloaded to AUREL',
            ),
          ),
        );
      }
      return;
    }
    if (value == '__remove_download__') {
      await controller.removeDownload(track);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Removed from AUREL Downloads')),
        );
      }
      return;
    }
    if (value == '__play_next__' || value == '__queue__') {
      try {
        if (value == '__play_next__') {
          await controller.playNext(track);
        } else {
          await controller.addToQueue(track);
        }
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                value == '__play_next__'
                    ? 'Added to play next'
                    : 'Added to the queue',
              ),
            ),
          );
        }
      } catch (error) {
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(error.toString())));
        }
      }
      return;
    }
    if (value == '__create__') {
      final nameController = TextEditingController();
      final name = await showDialog<String>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          backgroundColor: AurelColors.surfaceRaised,
          title: const Text('New playlist'),
          content: TextField(
            controller: nameController,
            autofocus: true,
            maxLength: 32,
            decoration: const InputDecoration(hintText: 'Playlist name'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () =>
                  Navigator.pop(dialogContext, nameController.text.trim()),
              child: const Text('Create'),
            ),
          ],
        ),
      );
      nameController.dispose();
      if (name != null && name.trim().isNotEmpty) {
        await controller.createPlaylist(name, initialTrack: track);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Playlist created and track added')),
          );
        }
      }
      return;
    }

    await controller.addTrackToPlaylist(value, track);
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Added to playlist')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AurelController>();
    final favorite = controller.isFavorite(track);
    final isDownloading = controller.isDownloading(track);
    final downloadProgress = controller.downloadProgressFor(track);

    return InkWell(
      borderRadius: BorderRadius.circular(17),
      onTap: () async {
        if (isDownloading) return;
        final canDownload = controller.hasDownloadableSource(track);
        final canPlay = controller.hasPlayableSource(track);
        if (downloadOnly || (!canPlay && canDownload)) {
          final error = await controller.downloadTrack(track);
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text(error ?? 'Downloaded to AUREL')),
            );
          }
          return;
        }
        if (!canPlay) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text(
                'This recording is listed in the AUREL catalogue, but '
                'an authorized in-app audio stream is not available.',
              ),
            ),
          );
          return;
        }
        try {
          await context.read<AurelController>().playTrack(track, queue: queue);
        } catch (error) {
          if (context.mounted) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(error.toString())));
          }
        }
      },
      child: Padding(
        padding: EdgeInsets.symmetric(vertical: compact ? 7 : 9),
        child: Row(
          children: [
            AlbumArt(
              imageUrl: track.artworkUrl,
              size: compact ? 48 : 54,
              radius: 13,
            ),
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    track.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    track.artist,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: AurelColors.muted,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: favorite ? 'Remove from favorites' : 'Add to favorites',
              onPressed: () =>
                  context.read<AurelController>().toggleFavorite(track),
              icon: Icon(
                favorite
                    ? Icons.favorite_rounded
                    : Icons.favorite_border_rounded,
                color: favorite ? const Color(0xFFE58A9C) : AurelColors.muted,
                size: 20,
              ),
            ),
            if (isDownloading)
              IconButton(
                tooltip: downloadProgress != null && downloadProgress >= 1
                    ? 'Saving download'
                    : 'Cancel download',
                onPressed: downloadProgress != null && downloadProgress >= 1
                    ? null
                    : () => controller.cancelDownload(track),
                icon: SizedBox(
                  width: 21,
                  height: 21,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      CircularProgressIndicator(
                        value: downloadProgress,
                        strokeWidth: 2.2,
                        color: AurelColors.champagne,
                        backgroundColor: AurelColors.divider,
                      ),
                      if (downloadProgress == null || downloadProgress < 1)
                        const Icon(
                          Icons.close_rounded,
                          size: 10,
                          color: AurelColors.champagneLight,
                        )
                      else
                        const Icon(
                          Icons.check_rounded,
                          size: 11,
                          color: AurelColors.champagneLight,
                        ),
                    ],
                  ),
                ),
              )
            else if (!controller.hasDownloadedCopy(track) &&
                controller.hasDownloadableSource(track))
              IconButton(
                tooltip: 'Download for offline',
                onPressed: () async {
                  final error = await controller.downloadTrack(track);
                  if (!context.mounted) return;
                  if (error != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text(error)),
                    );
                  }
                },
                icon: const Icon(
                  Icons.download_for_offline_rounded,
                  color: AurelColors.champagne,
                  size: 20,
                ),
              )
            else if (controller.hasDownloadedCopy(track))
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 9),
                child: Icon(
                  Icons.offline_pin_rounded,
                  color: AurelColors.champagne,
                  size: 20,
                ),
              ),
            PopupMenuButton<String>(
              tooltip: 'Track actions',
              icon: const Icon(
                Icons.playlist_add_rounded,
                color: AurelColors.champagne,
                size: 21,
              ),
              onSelected: (value) => _handlePlaylistAction(context, value),
              itemBuilder: (_) => [
                if (controller.hasPlayableSource(track)) ...[
                  const PopupMenuItem<String>(
                    value: '__play_next__',
                    child: Text('Play next'),
                  ),
                  const PopupMenuItem<String>(
                    value: '__queue__',
                    child: Text('Add to queue'),
                  ),
                  const PopupMenuDivider(),
                ],
                const PopupMenuItem<String>(
                  value: '__create__',
                  child: Text('Create new playlist'),
                ),
                const PopupMenuDivider(),
                if (controller.hasDownloadedCopy(track))
                  const PopupMenuItem<String>(
                    value: '__remove_download__',
                    child: Text('Remove download'),
                  )
                else if (!isDownloading && controller.hasDownloadableSource(track))
                  const PopupMenuItem<String>(
                    value: '__download__',
                    child: Text('Download for offline'),
                  ),
                const PopupMenuItem<String>(
                  value: '__track_info__',
                  child: Text('Track information'),
                ),
                if (controller.playlists.isNotEmpty) const PopupMenuDivider(),
                ...controller.playlists.map(
                  (playlist) => PopupMenuItem<String>(
                    value: playlist.id,
                    child: Text(
                      playlist.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ),
              ],
            ),
            Icon(
              downloadOnly && !isDownloading
                  ? Icons.download_for_offline_rounded
                  : Icons.chevron_right_rounded,
              color: downloadOnly && !isDownloading
                  ? AurelColors.champagne
                  : AurelColors.muted,
            ),
          ],
        ),
      ),
    );
  }
}

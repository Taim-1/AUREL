import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/aurel_theme.dart';
import '../../data/services/aurel_controller.dart';
import '../widgets/track_tile.dart';

class DownloadsScreen extends StatelessWidget {
  const DownloadsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AurelController>();
    final tracks = controller.downloadedTracks;
    final activeDownloads = controller.activeDownloads;
    final redownloadHistory = controller.previouslyDownloadedTracks
        .where(
          (track) =>
              !controller.hasDownloadedCopy(track) &&
              !controller.isDownloading(track) &&
              controller.hasDownloadableSource(track),
        )
        .toList(growable: false);

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 25, 20, 30),
      children: [
        Row(
          children: [
            const Expanded(
              child: Text(
                'Downloads',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  letterSpacing: -0.7,
                ),
              ),
            ),
            Text(
              '${tracks.length} saved',
              style: const TextStyle(
                color: AurelColors.muted,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        const Text(
          'Full recordings saved inside AUREL and ready to play offline.',
          style: TextStyle(
            color: AurelColors.muted,
            fontSize: 12,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 20),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 15, vertical: 13),
          decoration: BoxDecoration(
            color: AurelColors.surface,
            borderRadius: BorderRadius.circular(17),
            border: Border.all(color: AurelColors.divider),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.offline_bolt_rounded,
                color: AurelColors.champagne,
                size: 22,
              ),
              const SizedBox(width: 11),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Offline mode',
                      style: TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                    SizedBox(height: 3),
                    Text(
                      'Play only validated files saved on this device',
                      style: TextStyle(
                        color: AurelColors.muted,
                        fontSize: 10,
                        height: 1.4,
                      ),
                    ),
                  ],
                ),
              ),
              Switch.adaptive(
                value: controller.offlineMode,
                onChanged: tracks.isEmpty ? null : controller.setOfflineMode,
                activeTrackColor: AurelColors.champagne,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        if (activeDownloads.isNotEmpty) ...[
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Downloading now',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${activeDownloads.length} active',
                style: const TextStyle(
                  color: AurelColors.champagne,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          const Text(
            'Your downloads are checked before they enter the offline library. You can cancel any active transfer.',
            style: TextStyle(
              color: AurelColors.muted,
              fontSize: 11,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 8),
          ...activeDownloads.values.map(
            (track) => TrackTile(
              key: ValueKey('active-download-${track.id}'),
              track: track,
              downloadOnly: true,
            ),
          ),
          const SizedBox(height: 18),
        ],
        if (tracks.isEmpty && redownloadHistory.isEmpty && activeDownloads.isEmpty)
          Container(
            padding: const EdgeInsets.fromLTRB(22, 30, 22, 28),
            decoration: BoxDecoration(
              color: AurelColors.surface,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AurelColors.divider),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.download_for_offline_rounded,
                  color: AurelColors.champagneLight,
                  size: 39,
                ),
                const SizedBox(height: 13),
                const Text(
                  'No downloads yet',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'Choose Download when a recording passes AUREL’s source and listed-licence checks. Stream-only and unlisted recordings cannot play. A source’s licence declaration is not proof that its uploader owns every right.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AurelColors.muted,
                    fontSize: 11,
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 17),
                FilledButton.icon(
                  onPressed: () => controller.selectTab(1),
                  icon: const Icon(Icons.search_rounded, size: 17),
                  label: const Text('Find downloadable music'),
                ),
              ],
            ),
          ),
        if (tracks.isNotEmpty) ...[
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Saved on this device',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${tracks.length} tracks',
                style: const TextStyle(
                  color: AurelColors.muted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...tracks.map((track) => TrackTile(track: track, queue: tracks)),
        ],
        if (redownloadHistory.isNotEmpty) ...[
          if (tracks.isNotEmpty) const SizedBox(height: 25),
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Download again',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '${redownloadHistory.length} available',
                style: const TextStyle(
                  color: AurelColors.muted,
                  fontSize: 11,
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          const Text(
            'Your account remembers these downloads. Tap a track to save it on this device again.',
            style: TextStyle(
              color: AurelColors.muted,
              fontSize: 11,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 8),
          ...redownloadHistory.map(
            (track) => TrackTile(track: track, downloadOnly: true),
          ),
        ],
      ],
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:provider/provider.dart';

import '../../core/theme/aurel_theme.dart';
import '../../data/services/aurel_controller.dart';
import '../widgets/track_tile.dart';

class ListeningHistoryScreen extends StatelessWidget {
  const ListeningHistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final controller = context.watch<AurelController>();
    final tracks = controller.recentlyPlayed;

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(20, 25, 20, 30),
      children: [
        const Text(
          'Recently Played',
          style: TextStyle(
            color: Colors.white,
            fontSize: 29,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.7,
          ),
        ),
        const SizedBox(height: 7),
        const Text(
          'Your listening history. Audio streams directly from its authorized source.',
          style: TextStyle(
            color: AurelColors.muted,
            fontSize: 12,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 22),
        if (tracks.isEmpty)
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
                  Icons.history_rounded,
                  color: AurelColors.champagneLight,
                  size: 38,
                ),
                const SizedBox(height: 13),
                const Text(
                  'Nothing played yet',
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 7),
                const Text(
                  'Songs you stream in AUREL will appear here. The app does not save audio files.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: AurelColors.muted,
                    fontSize: 11,
                    height: 1.5,
                  ),
                ),
                const SizedBox(height: 17),
                FilledButton.icon(
                  onPressed: () => controller.selectTab(0),
                  icon: const Icon(Icons.explore_rounded, size: 17),
                  label: const Text('Explore music'),
                ),
              ],
            ),
          )
        else ...[
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Your history',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Text(
                '\${tracks.length} tracks',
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
        const SizedBox(height: 22),
        const Text(
          'Streaming-only mode is enabled. AUREL keeps track information and playlists, not downloaded song files.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: AurelColors.muted,
            fontSize: 10,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

import 'package:flutter/material.dart';

import '../../app/aurel_theme.dart';
import '../library/library_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: CustomScrollView(
          physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics(),
          ),
          slivers: [
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(22, 18, 22, 28),
              sliver: SliverList(
                delegate: SliverChildListDelegate([
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          gradient: const LinearGradient(
                            colors: [
                              AurelColors.champagneLight,
                              AurelColors.champagne,
                              Color(0xFF8F7042),
                            ],
                          ),
                        ),
                        child: const Center(
                          child: Text(
                            'A',
                            style: TextStyle(
                              color: AurelColors.background,
                              fontSize: 25,
                              fontWeight: FontWeight.w300,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'AUREL',
                            style: TextStyle(
                              color: AurelColors.textPrimary,
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 3.2,
                            ),
                          ),
                          Text(
                            'FEEL THE MUSIC',
                            style: TextStyle(
                              color: AurelColors.champagne,
                              fontSize: 8,
                              letterSpacing: 2.1,
                            ),
                          ),
                        ],
                      ),
                      const Spacer(),
                      IconButton(
                        tooltip: 'Search',
                        onPressed: () {},
                        icon: const Icon(Icons.search_rounded),
                      ),
                    ],
                  ),
                  const SizedBox(height: 34),
                  Text(
                    'Your sound,\nyour space.',
                    style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                          fontSize: 34,
                          height: 1.12,
                        ),
                  ),
                  const SizedBox(height: 10),
                  const Text(
                    'A quieter way to enjoy your music.',
                    style: TextStyle(
                      color: AurelColors.textSecondary,
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 28),
                  Container(
                    padding: const EdgeInsets.all(22),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(24),
                      gradient: const LinearGradient(
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                        colors: [Color(0xFF24211B), Color(0xFF151719)],
                      ),
                      border: Border.all(color: const Color(0xFF51432E)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(
                          Icons.album_rounded,
                          color: AurelColors.champagne,
                          size: 28,
                        ),
                        const SizedBox(height: 16),
                        const Text(
                          'Your library starts here',
                          style: TextStyle(
                            fontSize: 19,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 7),
                        const Text(
                          'Scan your phone for music. Your files stay on your device.',
                          style: TextStyle(
                            color: AurelColors.textSecondary,
                            height: 1.45,
                          ),
                        ),
                        const SizedBox(height: 18),
                        FilledButton.icon(
                          onPressed: () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => const LibraryScreen(),
                              ),
                            );
                          },
                          icon: const Icon(Icons.folder_open_rounded),
                          label: const Text('Scan music library'),
                          style: FilledButton.styleFrom(
                            backgroundColor: AurelColors.champagne,
                            foregroundColor: AurelColors.background,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 30),
                  const _SectionHeading(title: 'Your library', action: 'Browse'),
                  const SizedBox(height: 14),
                  const Row(
                    children: [
                      Expanded(
                        child: _LibraryTile(
                          icon: Icons.music_note_rounded,
                          title: 'Songs',
                          subtitle: 'All your music',
                        ),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: _LibraryTile(
                          icon: Icons.person_rounded,
                          title: 'Artists',
                          subtitle: 'By performer',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Row(
                    children: [
                      Expanded(
                        child: _LibraryTile(
                          icon: Icons.library_music_rounded,
                          title: 'Albums',
                          subtitle: 'Album collection',
                        ),
                      ),
                      SizedBox(width: 12),
                      Expanded(
                        child: _LibraryTile(
                          icon: Icons.queue_music_rounded,
                          title: 'Playlists',
                          subtitle: 'Made by you',
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 30),
                  const _SectionHeading(
                    title: 'Made for your moments',
                    action: 'Create',
                  ),
                  const SizedBox(height: 12),
                  const _EmptyPlaylistCard(),
                ]),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        backgroundColor: AurelColors.surface,
        indicatorColor: AurelColors.champagne.withValues(alpha: 0.14),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_rounded),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.library_music_outlined),
            label: 'Library',
          ),
          NavigationDestination(
            icon: Icon(Icons.queue_music_rounded),
            label: 'Playlists',
          ),
          NavigationDestination(
            icon: Icon(Icons.settings_outlined),
            label: 'Settings',
          ),
        ],
      ),
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.action});

  final String title;
  final String action;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            title,
            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
          ),
        ),
        Text(
          action,
          style: const TextStyle(
            color: AurelColors.champagne,
            fontSize: 12,
          ),
        ),
      ],
    );
  }
}

class _LibraryTile extends StatelessWidget {
  const _LibraryTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  final IconData icon;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AurelColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AurelColors.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: AurelColors.champagne, size: 22),
          const SizedBox(height: 18),
          Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          Text(
            subtitle,
            style: const TextStyle(
              color: AurelColors.textSecondary,
              fontSize: 11,
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyPlaylistCard extends StatelessWidget {
  const _EmptyPlaylistCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AurelColors.surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AurelColors.divider),
      ),
      child: const Row(
        children: [
          Icon(Icons.add_circle_outline, color: AurelColors.champagne, size: 28),
          SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Create your first playlist',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                SizedBox(height: 4),
                Text(
                  'Collect the songs that feel like you.',
                  style: TextStyle(
                    color: AurelColors.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

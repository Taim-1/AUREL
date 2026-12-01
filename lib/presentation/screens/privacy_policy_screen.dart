import 'package:material_ui/material_ui.dart';

import '../../core/theme/aurel_theme.dart';

class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const _sections = <({String title, String body})>[
    (
      title: 'Using AUREL without an account',
      body:
          'You can use AUREL without signing in. Favourites, playlists, listening history and app preferences are stored on this device. They are not uploaded to an AUREL account unless you choose to sign in and use sync.',
    ),
    (
      title: 'Account information',
      body:
          'When you create or connect an account, Firebase Authentication manages your sign-in identity. AUREL stores your chosen username and syncs your favourites, playlists, a limited listening history and download-reference metadata through Firestore. AUREL does not upload downloaded audio files or local file paths to Firestore.',
    ),
    (
      title: 'Music downloads',
      body:
          'AUREL downloads only full recordings that pass its current provider and item-level licence checks. Completed files are stored in the private app storage on this device. Downloads are not included in cloud sync. Signing out or deleting your account does not remove files already saved on this device; remove them from Downloads separately.',
    ),
    (
      title: 'Music catalogue requests',
      body:
          'When you search or browse, AUREL sends the relevant query to the catalogue services currently enabled in the build. These can include Internet Archive, Wikimedia Commons, Openverse, MusicBrainz, ListenBrainz and optional Last.fm metadata. Those services may receive ordinary request information such as your IP address, request time and search terms under their own privacy policies. AUREL does not send your Firebase password or downloaded audio to catalogue providers.',
    ),
    (
      title: 'Lyrics',
      body:
          'Licensed lyrics are an optional feature. When you add your own lyrics-service API key, AUREL stores it in Android secure storage on this device and sends track-matching requests to the configured lyrics provider. Lyrics are cached in memory for the current app session; they are not included in account sync.',
    ),
    (
      title: 'Credentials and security',
      body:
          'Firebase sign-in credentials are handled by Firebase Authentication. Optional lyrics credentials are stored using Android secure storage. AUREL does not intentionally place private API keys or passwords in the Git repository or cloud music catalogue.',
    ),
    (
      title: 'Account deletion',
      body:
          'Use Account & Sync → Delete AUREL account. AUREL asks you to re-authenticate, removes the account profile and known library documents from Firestore, then requests deletion of the Firebase Authentication account. Device-owned downloads remain on the phone. If the sign-in provider cannot complete deletion, AUREL explains that the cloud library has already been removed and lets you retry the account deletion.',
    ),
    (
      title: 'Retention and your choices',
      body:
          'Device-only library data remains until you remove it, clear app data or uninstall AUREL. Account data remains associated with your account until you delete it. Firebase and catalogue providers may retain operational records or backups according to their own published policies. You can use AUREL without account sync, remove optional credentials in Settings, remove downloads in the Downloads screen, or delete your account.',
    ),
    (
      title: 'Third-party services',
      body:
          'AUREL is independent of the music catalogue providers and is not endorsed by them. Each provider has its own terms, licence rules and privacy policy. Source and creator attribution is shown in track information when required. AUREL only enables playback when the same full recording also passes its download eligibility checks.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AurelColors.background,
      appBar: AppBar(title: const Text('Privacy & Data')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AurelColors.surface,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AurelColors.divider),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'AUREL privacy summary',
                  style: TextStyle(
                    color: AurelColors.champagneLight,
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                SizedBox(height: 7),
                Text(
                  'Last updated: 1 December 2026',
                  style: TextStyle(color: AurelColors.muted, fontSize: 11),
                ),
                SizedBox(height: 10),
                Text(
                  'This page describes the current app behaviour. Before public release, the project owner must publish a permanent web copy and add a privacy contact address.',
                  style: TextStyle(
                    color: AurelColors.muted,
                    fontSize: 12,
                    height: 1.55,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 13),
          for (final section in _sections) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 9),
              padding: const EdgeInsets.fromLTRB(15, 14, 15, 15),
              decoration: BoxDecoration(
                color: AurelColors.surface,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AurelColors.divider),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    section.title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 7),
                  SelectableText(
                    section.body,
                    style: const TextStyle(
                      color: AurelColors.muted,
                      fontSize: 11,
                      height: 1.55,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

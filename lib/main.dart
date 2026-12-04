import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:material_ui/material_ui.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:provider/provider.dart';

import 'app.dart';
import 'data/app_controller.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.aurel.aurel.playback',
    androidNotificationChannelName: 'AUREL Playback',
    androidNotificationChannelDescription: 'Music playback controls',
    androidNotificationOngoing: true,
  );

  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.music());

  final controller = AurelController();
  await controller.initialize();

  runApp(
    ChangeNotifierProvider.value(
      value: controller,
      child: const AurelApp(),
    ),
  );

  unawaited(controller.refreshLibrary());
}

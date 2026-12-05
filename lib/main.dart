import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app/aurel_app.dart';
import 'app/providers.dart';
import 'features/player/aurel_audio_handler.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final audioHandler = await AudioService.init(
    builder: AurelAudioHandler.new,
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.aurel.aurel.playback',
      androidNotificationChannelName: 'AUREL playback',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
    ),
  );

  runApp(
    ProviderScope(
      overrides: [
        audioHandlerProvider.overrideWithValue(audioHandler),
      ],
      child: const AurelApp(),
    ),
  );
}

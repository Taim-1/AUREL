import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/player/aurel_audio_handler.dart';

final audioHandlerProvider = Provider<AurelAudioHandler>((ref) {
  throw StateError('AurelAudioHandler must be initialized before the app.');
});

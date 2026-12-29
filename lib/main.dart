import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'app.dart';
import 'core/audio/gostune_audio_handler.dart';
import 'core/providers.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  final prefs = await SharedPreferences.getInstance();
  final container = ProviderContainer(
    overrides: [sharedPrefsProvider.overrideWithValue(prefs)],
  );

  final innerTube = container.read(innerTubeProvider);
  final audioHandler = await AudioService.init(
    builder: () => GosTuneAudioHandler(
      innerTube,
      onTrackPlayed: (song) => container.read(localLibraryProvider.notifier).recordPlay(song),
    ),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'com.gostune.app.channel.audio',
      androidNotificationChannelName: 'GosTune Playback',
      androidNotificationOngoing: true,
      androidStopForegroundOnPause: true,
      fastForwardInterval: Duration(seconds: 10),
      rewindInterval: Duration(seconds: 10),
    ),
  );

  runApp(
    UncontrolledProviderScope(
      container: ProviderContainer(
        parent: container,
        overrides: [audioHandlerProvider.overrideWithValue(audioHandler)],
      ),
      child: const GosTuneApp(),
    ),
  );
}

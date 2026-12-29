import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'audio/gostune_audio_handler.dart';
import 'innertube/innertube_models.dart';
import 'innertube/innertube_service.dart';
import 'storage/local_library.dart';

const _darkThemeKey = 'gostune_dark_theme_v1';

final sharedPrefsProvider = Provider<SharedPreferences>((ref) {
  throw UnimplementedError('sharedPrefsProvider must be overridden in main()');
});

final innerTubeProvider = Provider<InnerTubeService>((ref) => InnerTubeService());

final localLibraryProvider =
    StateNotifierProvider<LocalLibraryNotifier, LocalLibraryState>((ref) {
  return LocalLibraryNotifier(ref.watch(sharedPrefsProvider));
});

final audioHandlerProvider = Provider<GosTuneAudioHandler>((ref) {
  throw UnimplementedError('audioHandlerProvider must be overridden in main()');
});

final homeFeedProvider = FutureProvider<List<ShelfSection>>((ref) {
  return ref.watch(innerTubeProvider).getHomeFeed();
});

final moodsProvider = FutureProvider<List<MoodItem>>((ref) {
  return ref.watch(innerTubeProvider).getMoodsAndGenres();
});

class ThemeModeNotifier extends StateNotifier<bool> {
  ThemeModeNotifier(this._prefs) : super(_prefs.getBool(_darkThemeKey) ?? true);

  final SharedPreferences _prefs;

  void toggle() {
    state = !state;
    _prefs.setBool(_darkThemeKey, state);
  }
}

final darkThemeProvider = StateNotifierProvider<ThemeModeNotifier, bool>((ref) {
  return ThemeModeNotifier(ref.watch(sharedPrefsProvider));
});

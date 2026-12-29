import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../innertube/innertube_models.dart';

const _likedKey = 'gostune_liked_v1';
const _historyKey = 'gostune_history_v1';
const _searchHistoryKey = 'gostune_search_v1';

class LocalLibraryState {
  final List<SongItem> liked;
  final List<SongItem> history;
  final List<String> searches;

  const LocalLibraryState({
    this.liked = const [],
    this.history = const [],
    this.searches = const [],
  });

  bool isLiked(String videoId) => liked.any((s) => s.id == videoId);

  LocalLibraryState copyWith({
    List<SongItem>? liked,
    List<SongItem>? history,
    List<String>? searches,
  }) =>
      LocalLibraryState(
        liked: liked ?? this.liked,
        history: history ?? this.history,
        searches: searches ?? this.searches,
      );
}

class LocalLibraryNotifier extends StateNotifier<LocalLibraryState> {
  LocalLibraryNotifier(this._prefs) : super(_load(_prefs));

  final SharedPreferences _prefs;

  static LocalLibraryState _load(SharedPreferences prefs) {
    List<SongItem> decodeSongs(String key) {
      try {
        final raw = prefs.getString(key);
        if (raw == null) return [];
        final list = jsonDecode(raw) as List;
        return list.map((e) => SongItem.fromJson(e as Map<String, dynamic>)).toList();
      } catch (_) {
        return [];
      }
    }

    return LocalLibraryState(
      liked: decodeSongs(_likedKey),
      history: decodeSongs(_historyKey),
      searches: prefs.getStringList(_searchHistoryKey) ?? const [],
    );
  }

  void toggleLike(SongItem song) {
    final exists = state.isLiked(song.id);
    final next = exists
        ? state.liked.where((s) => s.id != song.id).toList()
        : [song, ...state.liked];
    state = state.copyWith(liked: next);
    _prefs.setString(_likedKey, jsonEncode(next.map((e) => e.toJson()).toList()));
  }

  void recordPlay(SongItem song) {
    if (song.id.isEmpty) return;
    final next = [song, ...state.history.where((s) => s.id != song.id)].take(50).toList();
    state = state.copyWith(history: next);
    _prefs.setString(_historyKey, jsonEncode(next.map((e) => e.toJson()).toList()));
  }

  void clearHistory() {
    state = state.copyWith(history: const []);
    _prefs.remove(_historyKey);
  }

  void recordSearch(String query) {
    final clean = query.trim();
    if (clean.isEmpty) return;
    final next = [clean, ...state.searches.where((q) => q.toLowerCase() != clean.toLowerCase())]
        .take(15)
        .toList();
    state = state.copyWith(searches: next);
    _prefs.setStringList(_searchHistoryKey, next);
  }

  void removeSearch(String query) {
    final next = state.searches.where((q) => q != query).toList();
    state = state.copyWith(searches: next);
    _prefs.setStringList(_searchHistoryKey, next);
  }
}

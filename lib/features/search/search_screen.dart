import 'dart:async';
import 'package:audio_service/audio_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/innertube/innertube_models.dart';
import '../../core/providers.dart';

class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  List<String> _suggestions = [];
  List<SongItem> _results = [];
  bool _loading = false;
  bool _submitted = false;
  String? _error;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _suggestions = [];
        _results = [];
        _submitted = false;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 260), () async {
      try {
        final list = await ref.read(innerTubeProvider).getSearchSuggestions(value);
        if (mounted && !_submitted) {
          setState(() => _suggestions = list);
        }
      } catch (_) {
        // Ignore transient suggestion error
      }
    });
  }

  Future<void> _submitSearch(String query) async {
    final clean = query.trim();
    if (clean.isEmpty) return;
    _controller.text = clean;
    _controller.selection = TextSelection.collapsed(offset: clean.length);
    FocusScope.of(context).unfocus();
    ref.read(localLibraryProvider.notifier).recordSearch(clean);

    setState(() {
      _loading = true;
      _submitted = true;
      _suggestions = [];
      _error = null;
    });

    try {
      final songs = await ref.read(innerTubeProvider).searchSongs(clean);
      if (mounted) setState(() => _results = songs);
    } catch (_) {
      if (mounted) setState(() => _error = 'Search failed. Check your connection.');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recentSearches = ref.watch(localLibraryProvider.select((s) => s.searches));
    final handler = ref.watch(audioHandlerProvider);
    final theme = Theme.of(context);

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: SearchBar(
              controller: _controller,
              hintText: 'Search songs, artists, or lyrics…',
              elevation: const WidgetStatePropertyAll(0),
              leading: const Icon(Icons.search_rounded),
              trailing: [
                if (_controller.text.isNotEmpty)
                  IconButton(
                    icon: const Icon(Icons.close_rounded),
                    onPressed: () {
                      _controller.clear();
                      _onChanged('');
                    },
                  ),
              ],
              onChanged: (v) {
                setState(() => _submitted = false);
                _onChanged(v);
              },
              onSubmitted: _submitSearch,
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!),
                            const SizedBox(height: 12),
                            FilledButton(
                              onPressed: () => _submitSearch(_controller.text),
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      )
                    : _submitted
                        ? _results.isEmpty
                            ? const Center(child: Text('No songs found'))
                            : StreamBuilder<MediaItem?>(
                                stream: handler.mediaItem,
                                builder: (context, mediaSnap) {
                                  final activeId = mediaSnap.data?.id;
                                  return ListView.builder(
                                    itemCount: _results.length,
                                    itemBuilder: (context, idx) {
                                      final song = _results[idx];
                                      final active = song.id == activeId;
                                      return ListTile(
                                        selected: active,
                                        selectedTileColor: theme.colorScheme.primary.withAlpha(24),
                                        leading: ClipRRect(
                                          borderRadius: BorderRadius.circular(8),
                                          child: CachedNetworkImage(
                                            imageUrl: song.thumbnail,
                                            width: 48,
                                            height: 48,
                                            memCacheWidth: 128,
                                            memCacheHeight: 128,
                                            fit: BoxFit.cover,
                                            errorWidget: (_, __, ___) =>
                                                const Icon(Icons.music_note_rounded),
                                          ),
                                        ),
                                        title: Text(
                                          song.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                          ),
                                        ),
                                        subtitle: Text(
                                          song.artist,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: theme.textTheme.bodySmall?.color?.withAlpha(185),
                                          ),
                                        ),
                                        trailing: active
                                            ? Icon(Icons.graphic_eq_rounded,
                                                color: theme.colorScheme.primary)
                                            : null,
                                        onTap: () {
                                          HapticFeedback.lightImpact();
                                          handler.playSongWithRadio(song);
                                        },
                                      );
                                    },
                                  );
                                },
                              )
                        : _suggestions.isNotEmpty
                            ? ListView.builder(
                                itemCount: _suggestions.length,
                                itemBuilder: (context, idx) {
                                  final sug = _suggestions[idx];
                                  return ListTile(
                                    leading: const Icon(Icons.search_rounded, size: 20),
                                    title: Text(sug),
                                    onTap: () => _submitSearch(sug),
                                  );
                                },
                              )
                            : ListView.builder(
                                itemCount: recentSearches.length,
                                itemBuilder: (context, idx) {
                                  final term = recentSearches[idx];
                                  return ListTile(
                                    leading: const Icon(Icons.history_rounded, size: 20),
                                    title: Text(term),
                                    trailing: IconButton(
                                      icon: const Icon(Icons.close_rounded, size: 18),
                                      onPressed: () =>
                                          ref.read(localLibraryProvider.notifier).removeSearch(term),
                                    ),
                                    onTap: () => _submitSearch(term),
                                  );
                                },
                              ),
          ),
        ],
      ),
    );
  }
}

import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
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
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 260), () async {
      final list = await ref.read(innerTubeProvider).getSearchSuggestions(value);
      if (mounted && !_submitted) {
        setState(() => _suggestions = list);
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
    });

    try {
      final songs = await ref.read(innerTubeProvider).searchSongs(clean);
      if (mounted) setState(() => _results = songs);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final recentSearches = ref.watch(localLibraryProvider.select((s) => s.searches));
    final theme = Theme.of(context);

    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
            child: SearchBar(
              controller: _controller,
              hintText: 'Search songs, artists, or lyrics…',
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
                : _submitted
                    ? _results.isEmpty
                        ? const Center(child: Text('No songs found'))
                        : ListView.builder(
                            itemCount: _results.length,
                            itemBuilder: (context, idx) {
                              final song = _results[idx];
                              return ListTile(
                                leading: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: CachedNetworkImage(
                                    imageUrl: song.thumbnail,
                                    width: 48,
                                    height: 48,
                                    fit: BoxFit.cover,
                                    errorWidget: (_, __, ___) => const Icon(Icons.music_note_rounded),
                                  ),
                                ),
                                title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                                subtitle: Text(
                                  song.artist,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(color: theme.textTheme.bodySmall?.color?.withOpacity(0.75)),
                                ),
                                onTap: () => ref.read(audioHandlerProvider).playSongWithRadio(song),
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

import 'package:audio_service/audio_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/innertube/innertube_models.dart';
import '../../core/providers.dart';

class LibraryScreen extends ConsumerWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final library = ref.watch(localLibraryProvider);

    return DefaultTabController(
      length: 2,
      child: SafeArea(
        top: false,
        child: Column(
          children: [
            AppBar(
              title: const Text('Library', style: TextStyle(fontWeight: FontWeight.w800)),
              actions: [
                if (library.history.isNotEmpty)
                  IconButton(
                    tooltip: 'Clear history',
                    icon: const Icon(Icons.delete_sweep_outlined),
                    onPressed: () {
                      HapticFeedback.selectionClick();
                      ref.read(localLibraryProvider.notifier).clearHistory();
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text('Playback history cleared'),
                          behavior: SnackBarBehavior.floating,
                        ),
                      );
                    },
                  ),
              ],
              bottom: const TabBar(
                tabs: [
                  Tab(text: 'Liked Songs'),
                  Tab(text: 'History'),
                ],
              ),
            ),
            Expanded(
              child: TabBarView(
                children: [
                  _SongListTab(
                    songs: library.liked,
                    emptyText: 'Songs you like will appear here.',
                    isHistory: false,
                  ),
                  _SongListTab(
                    songs: library.history,
                    emptyText: 'Your recently played tracks appear here.',
                    isHistory: true,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SongListTab extends ConsumerWidget {
  const _SongListTab({
    required this.songs,
    required this.emptyText,
    required this.isHistory,
  });

  final List<SongItem> songs;
  final String emptyText;
  final bool isHistory;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (songs.isEmpty) {
      return Center(child: Text(emptyText));
    }
    final handler = ref.watch(audioHandlerProvider);
    final theme = Theme.of(context);

    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      builder: (context, mediaSnap) {
        final activeId = mediaSnap.data?.id;
        return ListView.builder(
          padding: const EdgeInsets.symmetric(vertical: 8),
          itemCount: songs.length + 1,
          itemBuilder: (context, idx) {
            if (idx == 0) {
              return Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: Row(
                  children: [
                    FilledButton.icon(
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: const Text('Play all'),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        handler.playQueue(songs, recordHistory: !isHistory);
                      },
                    ),
                    const SizedBox(width: 8),
                    OutlinedButton.icon(
                      icon: const Icon(Icons.shuffle_rounded, size: 18),
                      label: const Text('Shuffle'),
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        final shuffled = [...songs]..shuffle();
                        handler.playQueue(shuffled, recordHistory: !isHistory);
                      },
                    ),
                  ],
                ),
              );
            }
            final song = songs[idx - 1];
            final active = song.id == activeId;
            return ListTile(
              key: ValueKey('${isHistory ? "hist" : "liked"}_${song.id}'),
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
                  errorWidget: (_, __, ___) => const Icon(Icons.music_note_rounded),
                ),
              ),
              title: Text(
                song.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontWeight: active ? FontWeight.w700 : FontWeight.w500),
              ),
              subtitle: Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: isHistory
                  ? (active
                      ? Icon(Icons.graphic_eq_rounded, color: theme.colorScheme.primary)
                      : null)
                  : IconButton(
                      icon: const Icon(Icons.favorite_rounded, color: Colors.pinkAccent, size: 20),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        ref.read(localLibraryProvider.notifier).toggleLike(song);
                      },
                    ),
              onTap: () {
                HapticFeedback.lightImpact();
                // Keep History list stable without reordering rows while playing from History
                handler.playQueue(
                  songs,
                  initialIndex: idx - 1,
                  recordHistory: !isHistory,
                );
              },
            );
          },
        );
      },
    );
  }
}

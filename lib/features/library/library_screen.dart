import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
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
        child: Column(
          children: [
            AppBar(
              title: const Text('Library', style: TextStyle(fontWeight: FontWeight.w700)),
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
                  ),
                  _SongListTab(
                    songs: library.history,
                    emptyText: 'Your recently played tracks appear here.',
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
  const _SongListTab({required this.songs, required this.emptyText});

  final List<SongItem> songs;
  final String emptyText;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (songs.isEmpty) {
      return Center(child: Text(emptyText));
    }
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
                  onPressed: () => ref.read(audioHandlerProvider).playQueue(songs),
                ),
                const SizedBox(width: 8),
                OutlinedButton.icon(
                  icon: const Icon(Icons.shuffle_rounded, size: 18),
                  label: const Text('Shuffle'),
                  onPressed: () {
                    final shuffled = [...songs]..shuffle();
                    ref.read(audioHandlerProvider).playQueue(shuffled);
                  },
                ),
              ],
            ),
          );
        }
        final song = songs[idx - 1];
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
          subtitle: Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
          onTap: () => ref.read(audioHandlerProvider).playQueue(songs, initialIndex: idx - 1),
        );
      },
    );
  }
}

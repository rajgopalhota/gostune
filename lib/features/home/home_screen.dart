import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/innertube/innertube_models.dart';
import '../../core/providers.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final homeAsync = ref.watch(homeFeedProvider);
    final moodsAsync = ref.watch(moodsProvider);
    final history = ref.watch(localLibraryProvider.select((s) => s.history));
    final isDark = ref.watch(darkThemeProvider);
    final theme = Theme.of(context);

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(homeFeedProvider);
          ref.invalidate(moodsProvider);
        },
        child: CustomScrollView(
          slivers: [
            SliverAppBar(
              floating: true,
              backgroundColor: theme.scaffoldBackgroundColor,
              title: const Text(
                'GosTune',
                style: TextStyle(fontWeight: FontWeight.w700, letterSpacing: -0.4),
              ),
              actions: [
                IconButton(
                  tooltip: isDark ? 'Switch to Warm Frost' : 'Switch to Midnight Glass',
                  icon: Icon(isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
                  onPressed: () => ref.read(darkThemeProvider.notifier).state = !isDark,
                ),
              ],
            ),
            if (history.isNotEmpty) ...[
              const _SectionHeader(title: 'Quick Picks'),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 158,
                  child: ListView.separated(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    scrollDirection: Axis.horizontal,
                    itemCount: history.take(12).length,
                    separatorBuilder: (_, __) => const SizedBox(width: 12),
                    itemBuilder: (context, idx) => _SongCard(song: history[idx]),
                  ),
                ),
              ),
            ],
            moodsAsync.when(
              data: (moods) {
                if (moods.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
                return SliverToBoxAdapter(
                  child: SizedBox(
                    height: 48,
                    child: ListView.separated(
                      padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                      scrollDirection: Axis.horizontal,
                      itemCount: moods.take(16).length,
                      separatorBuilder: (_, __) => const SizedBox(width: 8),
                      itemBuilder: (context, idx) {
                        final m = moods[idx];
                        return ActionChip(
                          label: Text(m.title, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                          avatar: Container(
                            width: 6,
                            height: 16,
                            decoration: BoxDecoration(
                              color: Color(m.stripeColor).withOpacity(0.95),
                              borderRadius: BorderRadius.circular(4),
                            ),
                          ),
                          onPressed: () => _openMoodSheet(context, ref, m),
                        );
                      },
                    ),
                  ),
                );
              },
              loading: () => const SliverToBoxAdapter(child: SizedBox.shrink()),
              error: (_, __) => const SliverToBoxAdapter(child: SizedBox.shrink()),
            ),
            homeAsync.when(
              data: (shelves) {
                if (shelves.isEmpty) {
                  return const SliverFillRemaining(
                    child: Center(child: Text('Pull to refresh recommendations')),
                  );
                }
                return SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, idx) {
                      final shelf = shelves[idx];
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 18, 16, 10),
                            child: Text(
                              shelf.title,
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                            ),
                          ),
                          SizedBox(
                            height: 162,
                            child: ListView.separated(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              scrollDirection: Axis.horizontal,
                              itemCount: shelf.items.length,
                              separatorBuilder: (_, __) => const SizedBox(width: 12),
                              itemBuilder: (context, itemIdx) => _SongCard(song: shelf.items[itemIdx]),
                            ),
                          ),
                        ],
                      );
                    },
                    childCount: shelves.length,
                  ),
                );
              },
              loading: () => const SliverFillRemaining(
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (err, _) => SliverFillRemaining(
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Could not load YouTube Music feed'),
                        const SizedBox(height: 12),
                        FilledButton(
                          onPressed: () => ref.invalidate(homeFeedProvider),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }

  void _openMoodSheet(BuildContext context, WidgetRef ref, MoodItem mood) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        builder: (_, scrollController) => FutureBuilder<List<ShelfSection>>(
          future: ref.read(innerTubeProvider).browseMoodOrCategory(mood.browseId, params: mood.params),
          builder: (context, snap) {
            if (!snap.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final shelves = snap.data!;
            return ListView(
              controller: scrollController,
              padding: const EdgeInsets.all(16),
              children: [
                Text(mood.title, style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 12),
                for (final shelf in shelves) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(shelf.title, style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
                  ),
                  for (final song in shelf.items)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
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
                      onTap: () {
                        Navigator.of(ctx).pop();
                        ref.read(audioHandlerProvider).playSongWithRadio(song);
                      },
                    ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({required this.title});
  final String title;

  @override
  Widget build(BuildContext context) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
        child: Text(
          title,
          style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

class _SongCard extends ConsumerWidget {
  const _SongCard({required this.song});
  final SongItem song;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () => ref.read(audioHandlerProvider).playSongWithRadio(song),
      child: SizedBox(
        width: 116,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: CachedNetworkImage(
                imageUrl: song.thumbnail,
                width: 116,
                height: 116,
                fit: BoxFit.cover,
                placeholder: (_, __) => Container(
                  width: 116,
                  height: 116,
                  color: theme.colorScheme.surfaceContainerHighest,
                ),
                errorWidget: (_, __, ___) => Container(
                  width: 116,
                  height: 116,
                  color: theme.colorScheme.surfaceContainerHighest,
                  child: const Icon(Icons.music_note_rounded),
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              song.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
            Text(
              song.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: theme.textTheme.bodySmall?.color?.withOpacity(0.75)),
            ),
          ],
        ),
      ),
    );
  }
}

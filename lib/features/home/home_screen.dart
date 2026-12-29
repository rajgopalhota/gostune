import 'package:audio_service/audio_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
    final handler = ref.watch(audioHandlerProvider);
    final theme = Theme.of(context);

    return SafeArea(
      top: false,
      child: RefreshIndicator(
        onRefresh: () async {
          await Future.wait([
            ref.refresh(homeFeedProvider.future),
            ref.refresh(moodsProvider.future),
          ]);
        },
        child: StreamBuilder<MediaItem?>(
          stream: handler.mediaItem,
          builder: (context, mediaSnap) {
            final activeId = mediaSnap.data?.id;
            return CustomScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              slivers: [
                SliverAppBar(
                  floating: true,
                  backgroundColor: Colors.transparent,
                  titleSpacing: 16,
                  title: Row(
                    children: [
                      Container(
                        width: 32,
                        height: 32,
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withAlpha(38),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: theme.colorScheme.primary.withAlpha(90),
                          ),
                        ),
                        child: Icon(
                          Icons.graphic_eq_rounded,
                          size: 18,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      const Text(
                        'GosTune',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          letterSpacing: -0.5,
                        ),
                      ),
                    ],
                  ),
                  actions: [
                    IconButton(
                      tooltip: isDark ? 'Switch to Warm Frost' : 'Switch to Midnight Glass',
                      icon: Icon(isDark ? Icons.light_mode_rounded : Icons.dark_mode_rounded),
                      onPressed: () {
                        HapticFeedback.selectionClick();
                        ref.read(darkThemeProvider.notifier).toggle();
                      },
                    ),
                    const SizedBox(width: 4),
                  ],
                ),
                moodsAsync.when(
                  data: (moods) {
                    if (moods.isEmpty) return const SliverToBoxAdapter(child: SizedBox.shrink());
                    return SliverToBoxAdapter(
                      child: SizedBox(
                        height: 50,
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                          scrollDirection: Axis.horizontal,
                          itemCount: moods.take(16).length,
                          separatorBuilder: (_, __) => const SizedBox(width: 8),
                          itemBuilder: (context, idx) {
                            final m = moods[idx];
                            return ActionChip(
                              elevation: 0,
                              backgroundColor: theme.colorScheme.surface,
                              side: BorderSide(color: theme.dividerColor.withAlpha(32)),
                              label: Text(
                                m.title,
                                style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
                              ),
                              avatar: Container(
                                width: 6,
                                height: 16,
                                decoration: BoxDecoration(
                                  color: Color(m.stripeColor).withAlpha(240),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              onPressed: () {
                                HapticFeedback.selectionClick();
                                _openMoodSheet(context, m);
                              },
                            );
                          },
                        ),
                      ),
                    );
                  },
                  loading: () => const SliverToBoxAdapter(child: SizedBox.shrink()),
                  error: (_, __) => const SliverToBoxAdapter(child: SizedBox.shrink()),
                ),
                if (history.isNotEmpty) ...[
                  const _SectionHeader(title: 'Jump Back In'),
                  SliverToBoxAdapter(
                    child: SizedBox(
                      height: 164,
                      child: ListView.separated(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        scrollDirection: Axis.horizontal,
                        itemCount: history.take(12).length,
                        separatorBuilder: (_, __) => const SizedBox(width: 12),
                        itemBuilder: (context, idx) {
                          final song = history[idx];
                          return _SongCard(
                            key: ValueKey('recent_${song.id}'),
                            song: song,
                            isActive: song.id == activeId,
                            onTap: () {
                              HapticFeedback.lightImpact();
                              // Do not reorder Jump Back In while user taps inside it
                              handler.playSongWithRadio(song, recordHistory: false);
                            },
                          );
                        },
                      ),
                    ),
                  ),
                ],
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
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -0.2,
                                  ),
                                ),
                              ),
                              SizedBox(
                                height: 164,
                                child: ListView.separated(
                                  padding: const EdgeInsets.symmetric(horizontal: 16),
                                  scrollDirection: Axis.horizontal,
                                  itemCount: shelf.items.length,
                                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                                  itemBuilder: (context, itemIdx) {
                                    final item = shelf.items[itemIdx];
                                    final isCollection = item.id.isEmpty && item.playlistId != null;
                                    return _SongCard(
                                      key: ValueKey('shelf_${idx}_${item.id}_${item.playlistId}'),
                                      song: item,
                                      isActive: item.id.isNotEmpty && item.id == activeId,
                                      isCollection: isCollection,
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        if (isCollection) {
                                          _openPlaylistSheet(context, item);
                                        } else {
                                          handler.playSongWithRadio(item);
                                        }
                                      },
                                    );
                                  },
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
                  error: (_, __) => SliverFillRemaining(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.wifi_off_rounded, size: 42),
                            const SizedBox(height: 12),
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
            );
          },
        ),
      ),
    );
  }

  void _openMoodSheet(BuildContext context, MoodItem mood) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _MoodBrowseSheet(mood: mood),
    );
  }

  void _openPlaylistSheet(BuildContext context, SongItem item) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _PlaylistDetailSheet(item: item),
    );
  }
}

class _MoodBrowseSheet extends ConsumerStatefulWidget {
  const _MoodBrowseSheet({required this.mood});
  final MoodItem mood;

  @override
  ConsumerState<_MoodBrowseSheet> createState() => _MoodBrowseSheetState();
}

class _MoodBrowseSheetState extends ConsumerState<_MoodBrowseSheet> {
  late final Future<List<ShelfSection>> _future;

  @override
  void initState() {
    super.initState();
    _future = ref
        .read(innerTubeProvider)
        .browseMoodOrCategory(widget.mood.browseId, params: widget.mood.params);
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.75,
      maxChildSize: 0.94,
      builder: (ctx, scrollController) => FutureBuilder<List<ShelfSection>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError || !snap.hasData || snap.data!.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('No tracks available for ${widget.mood.title}'),
              ),
            );
          }
          final shelves = snap.data!;
          return ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Theme.of(context).dividerColor.withAlpha(90),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Text(
                widget.mood.title,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 12),
              for (final shelf in shelves) ...[
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text(
                    shelf.title,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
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
                        memCacheWidth: 128,
                        memCacheHeight: 128,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => const Icon(Icons.music_note_rounded),
                      ),
                    ),
                    title: Text(song.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(song.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                    trailing: Icon(
                      song.id.isEmpty && song.playlistId != null
                          ? Icons.chevron_right_rounded
                          : Icons.play_arrow_rounded,
                    ),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      if (song.id.isEmpty && song.playlistId != null) {
                        Navigator.of(context).pop();
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          useSafeArea: true,
                          builder: (_) => _PlaylistDetailSheet(item: song),
                        );
                      } else {
                        Navigator.of(context).pop();
                        ref.read(audioHandlerProvider).playSongWithRadio(song);
                      }
                    },
                  ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _PlaylistDetailSheet extends ConsumerStatefulWidget {
  const _PlaylistDetailSheet({required this.item});
  final SongItem item;

  @override
  ConsumerState<_PlaylistDetailSheet> createState() => _PlaylistDetailSheetState();
}

class _PlaylistDetailSheetState extends ConsumerState<_PlaylistDetailSheet> {
  late final Future<List<SongItem>> _future;

  @override
  void initState() {
    super.initState();
    _future = ref.read(innerTubeProvider).getPlaylistSongs(
          widget.item.playlistId!,
          fallbackThumbnail: widget.item.thumbnail,
        );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.78,
      maxChildSize: 0.94,
      builder: (ctx, scrollController) => FutureBuilder<List<SongItem>>(
        future: _future,
        builder: (context, snap) {
          final songs = snap.data ?? const <SongItem>[];
          return ListView(
            controller: scrollController,
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: theme.dividerColor.withAlpha(90),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ),
              Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: CachedNetworkImage(
                      imageUrl: widget.item.thumbnail,
                      width: 72,
                      height: 72,
                      memCacheWidth: 200,
                      memCacheHeight: 200,
                      fit: BoxFit.cover,
                      errorWidget: (_, __, ___) => Container(
                        width: 72,
                        height: 72,
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Icon(Icons.queue_music_rounded),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.item.title,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          widget.item.artist,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (snap.connectionState != ConnectionState.done)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (songs.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(vertical: 48),
                  child: Center(child: Text('No tracks found in this collection')),
                )
              else ...[
                Row(
                  children: [
                    Expanded(
                      child: FilledButton.icon(
                        icon: const Icon(Icons.play_arrow_rounded, size: 20),
                        label: const Text('Play all'),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          Navigator.of(context).pop();
                          ref.read(audioHandlerProvider).playQueue(songs);
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: OutlinedButton.icon(
                        icon: const Icon(Icons.shuffle_rounded, size: 18),
                        label: const Text('Shuffle'),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          final shuffled = [...songs]..shuffle();
                          Navigator.of(context).pop();
                          ref.read(audioHandlerProvider).playQueue(shuffled);
                        },
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                for (var i = 0; i < songs.length; i++)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: CachedNetworkImage(
                        imageUrl: songs[i].thumbnail,
                        width: 46,
                        height: 46,
                        memCacheWidth: 128,
                        memCacheHeight: 128,
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => const Icon(Icons.music_note_rounded),
                      ),
                    ),
                    title: Text(songs[i].title, maxLines: 1, overflow: TextOverflow.ellipsis),
                    subtitle: Text(songs[i].artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                    onTap: () {
                      HapticFeedback.lightImpact();
                      Navigator.of(context).pop();
                      ref.read(audioHandlerProvider).playQueue(songs, initialIndex: i);
                    },
                  ),
              ],
            ],
          );
        },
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
          style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -0.2,
              ),
        ),
      ),
    );
  }
}

class _SongCard extends StatelessWidget {
  const _SongCard({
    super.key,
    required this.song,
    required this.onTap,
    this.isActive = false,
    this.isCollection = false,
  });

  final SongItem song;
  final VoidCallback onTap;
  final bool isActive;
  final bool isCollection;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: SizedBox(
        width: 118,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: isActive
                    ? Border.all(color: theme.colorScheme.primary, width: 2)
                    : null,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withAlpha(42),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(isActive ? 12 : 14),
                child: Stack(
                  children: [
                    CachedNetworkImage(
                      imageUrl: song.thumbnail,
                      width: 118,
                      height: 118,
                      memCacheWidth: 280,
                      memCacheHeight: 280,
                      fit: BoxFit.cover,
                      placeholder: (_, __) => Container(
                        width: 118,
                        height: 118,
                        color: theme.colorScheme.surfaceContainerHighest,
                      ),
                      errorWidget: (_, __, ___) => Container(
                        width: 118,
                        height: 118,
                        color: theme.colorScheme.surfaceContainerHighest,
                        child: const Icon(Icons.music_note_rounded),
                      ),
                    ),
                    if (isActive)
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            shape: BoxShape.circle,
                          ),
                          child: const Icon(Icons.graphic_eq_rounded, size: 14, color: Colors.white),
                        ),
                      )
                    else if (isCollection)
                      Positioned(
                        right: 6,
                        bottom: 6,
                        child: Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: Colors.black.withAlpha(165),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: const Icon(Icons.queue_music_rounded, size: 14, color: Colors.white),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              song.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: isActive ? theme.colorScheme.primary : null,
              ),
            ),
            Text(
              song.artist,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                color: theme.textTheme.bodySmall?.color?.withAlpha(185),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

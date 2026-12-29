import 'package:audio_service/audio_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:palette_generator/palette_generator.dart';
import '../../core/innertube/innertube_models.dart';
import '../../core/providers.dart';

class FullPlayerSheet extends ConsumerStatefulWidget {
  const FullPlayerSheet({super.key});

  @override
  ConsumerState<FullPlayerSheet> createState() => _FullPlayerSheetState();
}

class _FullPlayerSheetState extends ConsumerState<FullPlayerSheet> {
  Color? _accentColor;
  String? _lastArtUrl;
  Future<LyricsResult>? _lyricsFuture;
  String? _lastLyricsSongId;
  int _bottomTab = 0; // 0: Player, 1: Up Next, 2: Lyrics
  double? _dragValueMs;

  final ScrollController _lyricsScrollController = ScrollController();
  int _lastScrolledLyricIdx = -1;

  @override
  void dispose() {
    _lyricsScrollController.dispose();
    super.dispose();
  }

  void _scheduleArtAccent(String url) {
    if (url.isEmpty || url == _lastArtUrl) return;
    _lastArtUrl = url;
    PaletteGenerator.fromImageProvider(
      ResizeImage(CachedNetworkImageProvider(url), width: 64, height: 64),
      maximumColorCount: 6,
    ).then((palette) {
      if (mounted && _lastArtUrl == url) {
        setState(() {
          _accentColor = palette.vibrantColor?.color ?? palette.dominantColor?.color;
        });
      }
    }).catchError((_) {});
  }

  void _openSleepTimerSheet() {
    final handler = ref.read(audioHandlerProvider);
    showModalBottomSheet(
      context: context,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Sleep Timer',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              for (final mins in [15, 30, 45, 60])
                ListTile(
                  leading: const Icon(Icons.timer_outlined),
                  title: Text('$mins minutes'),
                  onTap: () {
                    HapticFeedback.selectionClick();
                    handler.setSleepTimer(Duration(minutes: mins));
                    Navigator.of(ctx).pop();
                  },
                ),
              ListTile(
                leading: const Icon(Icons.music_off_outlined),
                title: const Text('End of current track'),
                onTap: () {
                  HapticFeedback.selectionClick();
                  handler.setStopAfterCurrentTrack(true);
                  Navigator.of(ctx).pop();
                },
              ),
              ListTile(
                leading: const Icon(Icons.close_rounded),
                title: const Text('Turn off timer'),
                onTap: () {
                  HapticFeedback.selectionClick();
                  handler.setSleepTimer(null);
                  Navigator.of(ctx).pop();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final handler = ref.watch(audioHandlerProvider);
    final library = ref.watch(localLibraryProvider);
    final theme = Theme.of(context);

    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      builder: (context, mediaSnap) {
        final item = mediaSnap.data;
        if (item == null) return const SizedBox.shrink();
        final artUrl = item.artUri?.toString() ?? '';
        _scheduleArtAccent(artUrl);

        final song = handler.currentSong;
        if (song != null && _lastLyricsSongId != song.id) {
          _lastLyricsSongId = song.id;
          _lastScrolledLyricIdx = -1;
          _lyricsFuture = ref.read(innerTubeProvider).getLyrics(song);
        }

        final liked = library.isLiked(item.id);
        final glow = _accentColor ?? theme.colorScheme.primary;

        return ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  glow.withAlpha(88),
                  theme.scaffoldBackgroundColor,
                ],
                stops: const [0.0, 0.55],
              ),
            ),
            padding: const EdgeInsets.fromLTRB(20, 10, 20, 18),
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: theme.dividerColor.withAlpha(110),
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      tooltip: 'Close player',
                      icon: const Icon(Icons.keyboard_arrow_down_rounded, size: 28),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                    Expanded(
                      child: SegmentedButton<int>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(value: 0, label: Text('Player', style: TextStyle(fontSize: 12))),
                          ButtonSegment(value: 1, label: Text('Up Next', style: TextStyle(fontSize: 12))),
                          ButtonSegment(value: 2, label: Text('Lyrics', style: TextStyle(fontSize: 12))),
                        ],
                        selected: {_bottomTab},
                        onSelectionChanged: (s) {
                          HapticFeedback.selectionClick();
                          setState(() => _bottomTab = s.first);
                        },
                      ),
                    ),
                    ValueListenableBuilder<Duration?>(
                      valueListenable: handler.sleepRemaining,
                      builder: (context, remaining, _) {
                        return ValueListenableBuilder<bool>(
                          valueListenable: handler.stopAfterTrack,
                          builder: (context, stopAfter, _) {
                            final active = remaining != null || stopAfter;
                            return IconButton(
                              tooltip: 'Sleep timer',
                              icon: Icon(
                                active ? Icons.bedtime_rounded : Icons.bedtime_outlined,
                                color: active ? glow : null,
                              ),
                              onPressed: _openSleepTimerSheet,
                            );
                          },
                        );
                      },
                    ),
                  ],
                ),
                ValueListenableBuilder<Duration?>(
                  valueListenable: handler.sleepRemaining,
                  builder: (context, remaining, _) {
                    return ValueListenableBuilder<bool>(
                      valueListenable: handler.stopAfterTrack,
                      builder: (context, stopAfter, _) {
                        if (remaining == null && !stopAfter) return const SizedBox.shrink();
                        final label = stopAfter
                            ? 'Stops after this track'
                            : 'Sleep timer • ${_fmt(remaining!)}';
                        return Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                            decoration: BoxDecoration(
                              color: glow.withAlpha(42),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              label,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: glow,
                              ),
                            ),
                          ),
                        );
                      },
                    );
                  },
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: _bottomTab == 0
                      ? _buildPlayerTab(context, handler, item, song, artUrl, liked, glow)
                      : _bottomTab == 1
                          ? _buildUpNextTab(context, handler, glow)
                          : _buildLyricsTab(context, handler, glow),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPlayerTab(
    BuildContext context,
    dynamic handler,
    MediaItem item,
    SongItem? song,
    String artUrl,
    bool liked,
    Color glow,
  ) {
    final theme = Theme.of(context);
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        StreamBuilder<PlaybackState>(
          stream: handler.playbackState,
          builder: (context, stateSnap) {
            final playing = stateSnap.data?.playing ?? false;
            return AnimatedScale(
              scale: playing ? 1.0 : 0.94,
              duration: const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              child: Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: glow.withAlpha(90),
                      blurRadius: 32,
                      offset: const Offset(0, 14),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(22),
                  child: CachedNetworkImage(
                    imageUrl: artUrl,
                    width: 248,
                    height: 248,
                    memCacheWidth: 512,
                    memCacheHeight: 512,
                    fit: BoxFit.cover,
                    errorWidget: (_, __, ___) => Container(
                      width: 248,
                      height: 248,
                      color: theme.colorScheme.surfaceContainerHighest,
                      child: const Icon(Icons.music_note_rounded, size: 80),
                    ),
                  ),
                ),
              ),
            );
          },
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    item.artist ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.textTheme.bodySmall?.color?.withAlpha(190),
                    ),
                  ),
                ],
              ),
            ),
            if (song != null)
              IconButton(
                icon: Icon(
                  liked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                  color: liked ? Colors.pinkAccent : null,
                  size: 26,
                ),
                onPressed: () {
                  HapticFeedback.lightImpact();
                  ref.read(localLibraryProvider.notifier).toggleLike(song);
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        StreamBuilder<Duration?>(
          stream: handler.durationStream,
          builder: (context, durSnap) {
            return StreamBuilder<Duration>(
              stream: handler.positionStream,
              builder: (context, posSnap) {
                final pos = posSnap.data ?? Duration.zero;
                final total = durSnap.data ?? item.duration ?? const Duration(seconds: 1);
                final maxMs = total.inMilliseconds.toDouble().clamp(1.0, double.infinity);
                final curMs = (_dragValueMs ?? pos.inMilliseconds.toDouble()).clamp(0.0, maxMs);
                return Column(
                  children: [
                    SliderTheme(
                      data: SliderTheme.of(context).copyWith(
                        trackHeight: 3.5,
                        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                        activeTrackColor: glow,
                        thumbColor: glow,
                      ),
                      child: Slider(
                        value: curMs,
                        max: maxMs,
                        onChanged: (v) => setState(() => _dragValueMs = v),
                        onChangeEnd: (v) {
                          setState(() => _dragValueMs = null);
                          handler.seek(Duration(milliseconds: v.round()));
                        },
                      ),
                    ),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(_fmt(Duration(milliseconds: curMs.round())),
                              style: const TextStyle(fontSize: 11.5)),
                          Text(
                            'M4A • HQ',
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.5,
                              color: glow.withAlpha(200),
                            ),
                          ),
                          Text(_fmt(total), style: const TextStyle(fontSize: 11.5)),
                        ],
                      ),
                    ),
                  ],
                );
              },
            );
          },
        ),
        const SizedBox(height: 12),
        ValueListenableBuilder<bool>(
          valueListenable: handler.isResolving,
          builder: (context, resolving, _) {
            return StreamBuilder<PlaybackState>(
              stream: handler.playbackState,
              builder: (context, stateSnap) {
                final ps = stateSnap.data?.processingState;
                final busy = resolving ||
                    ps == AudioProcessingState.loading ||
                    ps == AudioProcessingState.buffering;
                final playing = stateSnap.data?.playing ?? false;
                return StreamBuilder<bool>(
                  stream: handler.modeChanges,
                  builder: (context, _) => Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: [
                      IconButton(
                        icon: Icon(
                          Icons.shuffle_rounded,
                          color: handler.shuffleEnabled ? glow : null,
                        ),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          handler.toggleShuffle();
                        },
                      ),
                      IconButton(
                        iconSize: 36,
                        icon: const Icon(Icons.skip_previous_rounded),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          handler.skipToPrevious();
                        },
                      ),
                      FilledButton(
                        style: FilledButton.styleFrom(
                          backgroundColor: glow,
                          foregroundColor: Colors.white,
                          shape: const CircleBorder(),
                          padding: const EdgeInsets.all(18),
                        ),
                        onPressed: busy
                            ? null
                            : () {
                                HapticFeedback.mediumImpact();
                                playing ? handler.pause() : handler.play();
                              },
                        child: busy
                            ? const SizedBox(
                                width: 32,
                                height: 32,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.6,
                                  color: Colors.white,
                                ),
                              )
                            : Icon(
                                playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                size: 34,
                              ),
                      ),
                      IconButton(
                        iconSize: 36,
                        icon: const Icon(Icons.skip_next_rounded),
                        onPressed: () {
                          HapticFeedback.lightImpact();
                          handler.skipToNext();
                        },
                      ),
                      IconButton(
                        icon: Icon(
                          Icons.repeat_one_rounded,
                          color: handler.repeatOneEnabled ? glow : null,
                        ),
                        onPressed: () {
                          HapticFeedback.selectionClick();
                          handler.toggleRepeatOne();
                        },
                      ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }

  Widget _buildUpNextTab(BuildContext context, dynamic handler, Color glow) {
    return StreamBuilder<List<MediaItem>>(
      stream: handler.queue,
      builder: (context, _) {
        return StreamBuilder<bool>(
          stream: handler.modeChanges,
          builder: (context, __) {
            return ValueListenableBuilder<bool>(
              valueListenable: handler.isResolving,
              builder: (context, resolving, ___) {
                final List<SongItem> songs = handler.songs;
                final int currentIdx = handler.currentIndex;
                if (songs.isEmpty) {
                  return const Center(child: Text('Queue is empty'));
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        '${songs.length} tracks in queue',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(
                              color: Theme.of(context).textTheme.bodySmall?.color?.withAlpha(180),
                            ),
                      ),
                    ),
                    Expanded(
                      child: ListView.builder(
                        itemCount: songs.length,
                        itemBuilder: (context, idx) {
                          final qSong = songs[idx];
                          final active = idx == currentIdx;
                          return ListTile(
                            key: ValueKey('queue_${idx}_${qSong.id}'),
                            selected: active,
                            selectedTileColor: glow.withAlpha(32),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                            leading: ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: CachedNetworkImage(
                                imageUrl: qSong.thumbnail,
                                width: 44,
                                height: 44,
                                memCacheWidth: 128,
                                memCacheHeight: 128,
                                fit: BoxFit.cover,
                                errorWidget: (_, __, ___) => const Icon(Icons.music_note_rounded),
                              ),
                            ),
                            title: Text(
                              qSong.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: active ? FontWeight.w700 : FontWeight.w500,
                                color: active ? glow : null,
                              ),
                            ),
                            subtitle: Text(
                              qSong.artist,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: active
                                ? (resolving
                                    ? const SizedBox(
                                        width: 18,
                                        height: 18,
                                        child: CircularProgressIndicator(strokeWidth: 2),
                                      )
                                    : Icon(Icons.graphic_eq_rounded, color: glow))
                                : null,
                            onTap: () {
                              HapticFeedback.lightImpact();
                              handler.jumpToIndex(idx);
                            },
                          );
                        },
                      ),
                    ),
                  ],
                );
              },
            );
          },
        );
      },
    );
  }

  Widget _buildLyricsTab(BuildContext context, dynamic handler, Color glow) {
    final theme = Theme.of(context);
    return FutureBuilder<LyricsResult>(
      future: _lyricsFuture,
      builder: (context, lyrSnap) {
        if (lyrSnap.connectionState != ConnectionState.done) {
          return const Center(child: CircularProgressIndicator());
        }
        final lyr = lyrSnap.data ?? const LyricsResult();
        if (lyr.synced.isNotEmpty) {
          return StreamBuilder<Duration>(
            stream: handler.positionStream,
            builder: (context, posSnap) {
              final pos = posSnap.data ?? Duration.zero;
              var activeIdx = 0;
              for (var i = 0; i < lyr.synced.length; i++) {
                if (lyr.synced[i].timestamp <= pos) activeIdx = i;
              }
              if (activeIdx != _lastScrolledLyricIdx && _lyricsScrollController.hasClients) {
                _lastScrolledLyricIdx = activeIdx;
                final target = (activeIdx * 42.0 - 120.0)
                    .clamp(0.0, _lyricsScrollController.position.maxScrollExtent);
                _lyricsScrollController.animateTo(
                  target,
                  duration: const Duration(milliseconds: 300),
                  curve: Curves.easeOut,
                );
              }
              return ListView.builder(
                controller: _lyricsScrollController,
                itemCount: lyr.synced.length,
                itemBuilder: (context, idx) {
                  final line = lyr.synced[idx];
                  final active = idx == activeIdx;
                  return InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: () {
                      HapticFeedback.selectionClick();
                      handler.seek(line.timestamp);
                    },
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 8),
                      child: Text(
                        line.text,
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: active ? 18 : 15,
                          fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                          color: active
                              ? glow
                              : theme.textTheme.bodyMedium?.color?.withAlpha(140),
                        ),
                      ),
                    ),
                  );
                },
              );
            },
          );
        }
        if (lyr.plainText != null && lyr.plainText!.isNotEmpty) {
          return SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 12),
            child: Text(
              lyr.plainText!,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 15, height: 1.65),
            ),
          );
        }
        return const Center(child: Text('No lyrics available for this track'));
      },
    );
  }

  String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

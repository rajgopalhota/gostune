import 'package:audio_service/audio_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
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
  int _bottomTab = 0; // 0: Controls, 1: Up Next, 2: Lyrics

  void _updateArtAccent(String url) {
    if (url.isEmpty || url == _lastArtUrl) return;
    _lastArtUrl = url;
    PaletteGenerator.fromImageProvider(CachedNetworkImageProvider(url), maximumColorCount: 8)
        .then((palette) {
      if (mounted && _lastArtUrl == url) {
        setState(() => _accentColor = palette.dominantColor?.color);
      }
    }).catchError((_) {});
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
        _updateArtAccent(artUrl);

        final song = handler.currentSong;
        if (song != null && _lastLyricsSongId != song.id) {
          _lastLyricsSongId = song.id;
          _lyricsFuture = ref.read(innerTubeProvider).getLyrics(song);
        }

        final liked = library.isLiked(item.id);
        final glow = _accentColor ?? theme.colorScheme.primary;

        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [glow.withOpacity(0.28), theme.scaffoldBackgroundColor],
            ),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
          child: Column(
            children: [
              Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 14),
                decoration: BoxDecoration(
                  color: theme.dividerColor.withOpacity(0.4),
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              SegmentedButton<int>(
                segments: const [
                  ButtonSegment(value: 0, label: Text('Player')),
                  ButtonSegment(value: 1, label: Text('Up Next')),
                  ButtonSegment(value: 2, label: Text('Lyrics')),
                ],
                selected: {_bottomTab},
                onSelectionChanged: (s) => setState(() => _bottomTab = s.first),
              ),
              const SizedBox(height: 16),
              Expanded(
                child: _bottomTab == 0
                    ? Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(18),
                            child: CachedNetworkImage(
                              imageUrl: artUrl,
                              width: 240,
                              height: 240,
                              fit: BoxFit.cover,
                              errorWidget: (_, __, ___) => const Icon(Icons.music_note_rounded, size: 80),
                            ),
                          ),
                          const SizedBox(height: 20),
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
                                      style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      item.artist ?? '',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: theme.textTheme.bodyMedium?.copyWith(
                                        color: theme.textTheme.bodySmall?.color?.withOpacity(0.75),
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
                                  ),
                                  onPressed: () =>
                                      ref.read(localLibraryProvider.notifier).toggleLike(song),
                                ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          StreamBuilder<Duration>(
                            stream: handler.positionStream,
                            builder: (context, posSnap) {
                              final pos = posSnap.data ?? Duration.zero;
                              final total = item.duration ?? const Duration(seconds: 1);
                              final maxMs = total.inMilliseconds.toDouble().clamp(1.0, double.infinity);
                              final curMs = pos.inMilliseconds.toDouble().clamp(0.0, maxMs);
                              return Column(
                                children: [
                                  Slider(
                                    value: curMs,
                                    max: maxMs,
                                    onChanged: (v) => handler.seek(Duration(milliseconds: v.round())),
                                  ),
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(_fmt(pos), style: const TextStyle(fontSize: 11)),
                                      Text(_fmt(total), style: const TextStyle(fontSize: 11)),
                                    ],
                                  ),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 10),
                          StreamBuilder<PlaybackState>(
                            stream: handler.playbackState,
                            builder: (context, stateSnap) {
                              final playing = stateSnap.data?.playing ?? false;
                              return StreamBuilder<bool>(
                                stream: handler.modeChanges,
                                builder: (context, _) => Row(
                                  mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                  children: [
                                    IconButton(
                                      icon: Icon(
                                        Icons.shuffle_rounded,
                                        color: handler.shuffleEnabled ? theme.colorScheme.primary : null,
                                      ),
                                      onPressed: handler.toggleShuffle,
                                    ),
                                    IconButton(
                                      iconSize: 34,
                                      icon: const Icon(Icons.skip_previous_rounded),
                                      onPressed: handler.skipToPrevious,
                                    ),
                                    FilledButton(
                                      style: FilledButton.styleFrom(
                                        shape: const CircleBorder(),
                                        padding: const EdgeInsets.all(16),
                                      ),
                                      onPressed: playing ? handler.pause : handler.play,
                                      child: Icon(
                                        playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
                                        size: 32,
                                      ),
                                    ),
                                    IconButton(
                                      iconSize: 34,
                                      icon: const Icon(Icons.skip_next_rounded),
                                      onPressed: handler.skipToNext,
                                    ),
                                    IconButton(
                                      icon: Icon(
                                        Icons.repeat_one_rounded,
                                        color: handler.repeatOneEnabled ? theme.colorScheme.primary : null,
                                      ),
                                      onPressed: handler.toggleRepeatOne,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      )
                    : _bottomTab == 1
                        ? ListView.builder(
                            itemCount: handler.songs.length,
                            itemBuilder: (context, idx) {
                              final qSong = handler.songs[idx];
                              final active = idx == handler.currentIndex;
                              return ListTile(
                                selected: active,
                                leading: ClipRRect(
                                  borderRadius: BorderRadius.circular(8),
                                  child: CachedNetworkImage(
                                    imageUrl: qSong.thumbnail,
                                    width: 44,
                                    height: 44,
                                    fit: BoxFit.cover,
                                    errorWidget: (_, __, ___) => const Icon(Icons.music_note_rounded),
                                  ),
                                ),
                                title: Text(qSong.title, maxLines: 1, overflow: TextOverflow.ellipsis),
                                subtitle: Text(qSong.artist, maxLines: 1, overflow: TextOverflow.ellipsis),
                                onTap: () => handler.jumpToIndex(idx),
                              );
                            },
                          )
                        : FutureBuilder<LyricsResult>(
                            future: _lyricsFuture,
                            builder: (context, lyrSnap) {
                              if (!lyrSnap.hasData) {
                                return const Center(child: CircularProgressIndicator());
                              }
                              final lyr = lyrSnap.data!;
                              if (lyr.synced.isNotEmpty) {
                                return StreamBuilder<Duration>(
                                  stream: handler.positionStream,
                                  builder: (context, posSnap) {
                                    final pos = posSnap.data ?? Duration.zero;
                                    var activeIdx = 0;
                                    for (var i = 0; i < lyr.synced.length; i++) {
                                      if (lyr.synced[i].timestamp <= pos) activeIdx = i;
                                    }
                                    return ListView.builder(
                                      itemCount: lyr.synced.length,
                                      itemBuilder: (context, idx) {
                                        final line = lyr.synced[idx];
                                        final active = idx == activeIdx;
                                        return Padding(
                                          padding: const EdgeInsets.symmetric(vertical: 6),
                                          child: Text(
                                            line.text,
                                            textAlign: TextAlign.center,
                                            style: TextStyle(
                                              fontSize: active ? 18 : 15,
                                              fontWeight: active ? FontWeight.w700 : FontWeight.w400,
                                              color: active
                                                  ? theme.colorScheme.primary
                                                  : theme.textTheme.bodyMedium?.color?.withOpacity(0.55),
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
                                  child: Text(
                                    lyr.plainText!,
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(fontSize: 15, height: 1.6),
                                  ),
                                );
                              }
                              return const Center(child: Text('No lyrics available for this track'));
                            },
                          ),
              ),
            ],
          ),
        );
      },
    );
  }

  String _fmt(Duration d) {
    final m = d.inMinutes;
    final s = d.inSeconds % 60;
    return '$m:${s.toString().padLeft(2, '0')}';
  }
}

import 'package:audio_service/audio_service.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/providers.dart';
import 'full_player_sheet.dart';

class MiniPlayerBar extends ConsumerWidget {
  const MiniPlayerBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final handler = ref.watch(audioHandlerProvider);
    final theme = Theme.of(context);

    return StreamBuilder<MediaItem?>(
      stream: handler.mediaItem,
      builder: (context, mediaSnap) {
        final item = mediaSnap.data;
        if (item == null) return const SizedBox.shrink();

        return GestureDetector(
          onHorizontalDragEnd: (details) {
            final v = details.primaryVelocity ?? 0;
            if (v < -300) {
              HapticFeedback.lightImpact();
              handler.skipToNext();
            } else if (v > 300) {
              HapticFeedback.lightImpact();
              handler.skipToPrevious();
            }
          },
          child: Material(
            color: theme.colorScheme.surface,
            child: InkWell(
              onTap: () {
                HapticFeedback.selectionClick();
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  useSafeArea: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => const FullPlayerSheet(),
                );
              },
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StreamBuilder<Duration>(
                    stream: handler.positionStream,
                    builder: (context, posSnap) {
                      final totalMs = (item.duration?.inMilliseconds ?? 0).toDouble();
                      final posMs = (posSnap.data?.inMilliseconds ?? 0).toDouble();
                      final progress = totalMs > 0 ? (posMs / totalMs).clamp(0.0, 1.0) : 0.0;
                      return LinearProgressIndicator(
                        value: progress,
                        minHeight: 2,
                        backgroundColor: theme.dividerColor.withAlpha(28),
                        valueColor: AlwaysStoppedAnimation<Color>(theme.colorScheme.primary),
                      );
                    },
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    child: Row(
                      children: [
                        ClipRRect(
                          borderRadius: BorderRadius.circular(10),
                          child: CachedNetworkImage(
                            imageUrl: item.artUri?.toString() ?? '',
                            width: 44,
                            height: 44,
                            memCacheWidth: 128,
                            memCacheHeight: 128,
                            fit: BoxFit.cover,
                            errorWidget: (_, __, ___) => Container(
                              width: 44,
                              height: 44,
                              color: theme.colorScheme.surfaceContainerHighest,
                              child: const Icon(Icons.music_note_rounded),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                item.title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                              ),
                              Text(
                                item.artist ?? '',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: theme.textTheme.bodySmall?.color?.withAlpha(185),
                                ),
                              ),
                            ],
                          ),
                        ),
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
                                if (busy) {
                                  return const Padding(
                                    padding: EdgeInsets.all(12),
                                    child: SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: CircularProgressIndicator(strokeWidth: 2.2),
                                    ),
                                  );
                                }
                                return IconButton(
                                  icon: Icon(playing ? Icons.pause_rounded : Icons.play_arrow_rounded),
                                  onPressed: () {
                                    HapticFeedback.lightImpact();
                                    playing ? handler.pause() : handler.play();
                                  },
                                );
                              },
                            );
                          },
                        ),
                        IconButton(
                          icon: const Icon(Icons.skip_next_rounded),
                          onPressed: () {
                            HapticFeedback.lightImpact();
                            handler.skipToNext();
                          },
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

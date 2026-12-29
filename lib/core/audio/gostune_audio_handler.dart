import 'dart:async';
import 'dart:math';
import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../innertube/innertube_models.dart';
import '../innertube/innertube_service.dart';

class GosTuneAudioHandler extends BaseAudioHandler with QueueHandler, SeekHandler {
  GosTuneAudioHandler(this._innerTube, {required this.onTrackPlayed}) {
    _player.playbackEventStream.listen(_broadcastState);
    _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed) {
        _handleTrackCompleted();
      }
    });
  }

  final InnerTubeService _innerTube;
  final void Function(SongItem song) onTrackPlayed;
  final AudioPlayer _player = AudioPlayer();

  final List<SongItem> _songs = [];
  int _currentIndex = -1;
  int _playRequestId = 0;
  bool _recordHistory = true;
  bool _hasLoadedSource = false;

  String? _continuation;
  String? _automixPlaylistId;
  bool _shuffle = false;
  bool _repeatOne = false;
  bool _fetchingRadio = false;
  bool _stopAfterTrack = false;

  Timer? _sleepTimer;
  DateTime? _sleepEndsAt;

  final ValueNotifier<bool> isResolving = ValueNotifier<bool>(false);
  final ValueNotifier<Duration?> sleepRemaining = ValueNotifier<Duration?>(null);
  final ValueNotifier<bool> stopAfterTrack = ValueNotifier<bool>(false);

  final StreamController<bool> _modeStream = StreamController<bool>.broadcast();
  final StreamController<String> _errorStream = StreamController<String>.broadcast();

  List<SongItem> get songs => List.unmodifiable(_songs);
  int get currentIndex => _currentIndex;
  SongItem? get currentSong =>
      (_currentIndex >= 0 && _currentIndex < _songs.length) ? _songs[_currentIndex] : null;
  bool get shuffleEnabled => _shuffle;
  bool get repeatOneEnabled => _repeatOne;
  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<bool> get modeChanges => _modeStream.stream;
  Stream<String> get errorStream => _errorStream.stream;

  Future<void> playSongWithRadio(SongItem seed, {bool recordHistory = true}) async {
    final reqId = ++_playRequestId;
    _recordHistory = recordHistory;

    if (seed.id.isEmpty && seed.playlistId != null) {
      isResolving.value = true;
      try {
        final list = await _innerTube.getPlaylistSongs(
          seed.playlistId!,
          fallbackThumbnail: seed.thumbnail,
        );
        if (reqId != _playRequestId) return;
        if (list.isEmpty) {
          isResolving.value = false;
          _errorStream.add('No playable tracks found in "${seed.title}".');
          return;
        }
        _songs
          ..clear()
          ..addAll(list);
        _currentIndex = 0;
        _continuation = null;
        _automixPlaylistId = seed.playlistId;
        _syncQueue();
        await _playIndex(0, reqId: reqId, allowAutoSkip: true, recordHistory: recordHistory);
      } catch (_) {
        if (reqId == _playRequestId) {
          isResolving.value = false;
          _errorStream.add('Could not load "${seed.title}".');
        }
      }
      return;
    }

    _songs
      ..clear()
      ..add(seed);
    _currentIndex = 0;
    _continuation = null;
    _automixPlaylistId = null;
    _syncQueue();
    await _playIndex(0, reqId: reqId, allowAutoSkip: true, recordHistory: recordHistory);

    if (reqId == _playRequestId) {
      unawaited(_loadRadioForSeed(seed, reqId));
    }
  }

  Future<void> playQueue(
    List<SongItem> items, {
    int initialIndex = 0,
    bool recordHistory = true,
  }) async {
    if (items.isEmpty) return;
    final reqId = ++_playRequestId;
    _recordHistory = recordHistory;
    _songs
      ..clear()
      ..addAll(items);
    _currentIndex = initialIndex.clamp(0, items.length - 1);
    _continuation = null;
    _automixPlaylistId = null;
    _syncQueue();
    await _playIndex(
      _currentIndex,
      reqId: reqId,
      allowAutoSkip: true,
      recordHistory: recordHistory,
    );
  }

  Future<void> _loadRadioForSeed(SongItem seed, int reqId) async {
    try {
      final nextRes = await _innerTube.getNext(videoId: seed.id);
      if (reqId != _playRequestId) return;
      final additions = nextRes.items.where((s) => !_songs.any((e) => e.id == s.id)).toList();
      if (additions.isNotEmpty) {
        _songs.addAll(additions);
        _continuation = nextRes.continuation;
        _automixPlaylistId = nextRes.automixPlaylistId;
        _syncQueue();
        _modeStream.add(true);
      }
    } catch (_) {
      // Keep playing seed track even if recommendations fail
    }
  }

  Future<void> _refillRadioIfNeeded() async {
    if (_fetchingRadio || _songs.length - _currentIndex > 4) return;
    if (_continuation == null && _automixPlaylistId == null) return;
    final activeReqId = _playRequestId;
    _fetchingRadio = true;
    try {
      final nextRes = await _innerTube.getNext(
        playlistId: _continuation == null ? _automixPlaylistId : null,
        continuation: _continuation,
      );
      if (activeReqId != _playRequestId) return;
      final additions = nextRes.items.where((s) => !_songs.any((e) => e.id == s.id)).toList();
      if (additions.isNotEmpty) {
        _songs.addAll(additions);
        _continuation = nextRes.continuation;
        _syncQueue();
        _modeStream.add(true);
      }
    } catch (_) {
      // Ignore transient radio refill error
    } finally {
      _fetchingRadio = false;
    }
  }

  Future<void> _playIndex(
    int index, {
    required int reqId,
    bool allowAutoSkip = true,
    bool recordHistory = true,
  }) async {
    if (index < 0 || index >= _songs.length || reqId != _playRequestId) return;
    _currentIndex = index;
    final song = _songs[index];
    _hasLoadedSource = false;
    isResolving.value = true;
    mediaItem.add(_toMediaItem(song));
    _modeStream.add(true);

    try {
      await _player.stop();
      if (reqId != _playRequestId) return;

      final stream = await _innerTube.resolveAudioStream(song.id);
      if (reqId != _playRequestId) return;

      await _player.setAudioSource(
        AudioSource.uri(
          Uri.parse(stream.url),
          headers: {'User-Agent': stream.userAgent},
        ),
      );
      if (reqId != _playRequestId) return;

      _hasLoadedSource = true;
      isResolving.value = false;
      if (recordHistory) {
        onTrackPlayed(song);
      }
      await _player.play();
      if (reqId != _playRequestId) return;
      unawaited(_refillRadioIfNeeded());
    } catch (_) {
      if (reqId != _playRequestId) return;
      _hasLoadedSource = false;
      isResolving.value = false;
      _errorStream.add('Could not play "${song.title}".');
      if (allowAutoSkip && _currentIndex + 1 < _songs.length) {
        await _playIndex(
          _currentIndex + 1,
          reqId: reqId,
          allowAutoSkip: false,
          recordHistory: recordHistory,
        );
      }
    }
  }

  Future<void> jumpToIndex(int index) {
    final reqId = ++_playRequestId;
    return _playIndex(
      index,
      reqId: reqId,
      allowAutoSkip: true,
      recordHistory: _recordHistory,
    );
  }

  void toggleShuffle() {
    _shuffle = !_shuffle;
    _modeStream.add(true);
  }

  void toggleRepeatOne() {
    _repeatOne = !_repeatOne;
    _modeStream.add(true);
  }

  void setSleepTimer(Duration? duration) {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepEndsAt = null;
    _stopAfterTrack = false;
    stopAfterTrack.value = false;

    if (duration == null) {
      sleepRemaining.value = null;
      return;
    }

    _sleepEndsAt = DateTime.now().add(duration);
    sleepRemaining.value = duration;
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final ends = _sleepEndsAt;
      if (ends == null) {
        timer.cancel();
        sleepRemaining.value = null;
        return;
      }
      final left = ends.difference(DateTime.now());
      if (left <= Duration.zero) {
        timer.cancel();
        _sleepTimer = null;
        _sleepEndsAt = null;
        sleepRemaining.value = null;
        unawaited(pause());
      } else {
        sleepRemaining.value = left;
      }
    });
  }

  void setStopAfterCurrentTrack(bool enabled) {
    if (enabled) {
      _sleepTimer?.cancel();
      _sleepTimer = null;
      _sleepEndsAt = null;
      sleepRemaining.value = null;
    }
    _stopAfterTrack = enabled;
    stopAfterTrack.value = enabled;
  }

  void _handleTrackCompleted() {
    if (_stopAfterTrack) {
      _stopAfterTrack = false;
      stopAfterTrack.value = false;
      unawaited(_player.seek(Duration.zero).then((_) => _player.pause()));
      return;
    }
    if (_repeatOne) {
      unawaited(_player.seek(Duration.zero).then((_) => _player.play()));
      return;
    }
    unawaited(skipToNext());
  }

  @override
  Future<void> play() async {
    if (!_hasLoadedSource && currentSong != null && !isResolving.value) {
      final reqId = ++_playRequestId;
      await _playIndex(
        _currentIndex,
        reqId: reqId,
        allowAutoSkip: false,
        recordHistory: _recordHistory,
      );
      return;
    }
    await _player.play();
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async {
    if (_songs.isEmpty) return;
    final reqId = ++_playRequestId;
    if (_shuffle && _songs.length > 1) {
      final next = Random().nextInt(_songs.length);
      final target = next == _currentIndex ? (_currentIndex + 1) % _songs.length : next;
      await _playIndex(
        target,
        reqId: reqId,
        allowAutoSkip: true,
        recordHistory: _recordHistory,
      );
      return;
    }
    if (_currentIndex + 1 < _songs.length) {
      await _playIndex(
        _currentIndex + 1,
        reqId: reqId,
        allowAutoSkip: true,
        recordHistory: _recordHistory,
      );
    }
  }

  @override
  Future<void> skipToPrevious() async {
    if (_songs.isEmpty) return;
    if (_player.position.inSeconds > 4) {
      await _player.seek(Duration.zero);
      return;
    }
    if (_currentIndex > 0) {
      final reqId = ++_playRequestId;
      await _playIndex(
        _currentIndex - 1,
        reqId: reqId,
        allowAutoSkip: true,
        recordHistory: _recordHistory,
      );
    }
  }

  @override
  Future<void> stop() async {
    _playRequestId++;
    isResolving.value = false;
    setSleepTimer(null);
    await _player.stop();
    await super.stop();
  }

  void _syncQueue() {
    queue.add(_songs.map(_toMediaItem).toList());
  }

  MediaItem _toMediaItem(SongItem s) => MediaItem(
        id: s.id,
        title: s.title,
        artist: s.artist,
        album: s.album,
        duration: s.durationSec > 0 ? Duration(seconds: s.durationSec) : null,
        artUri: s.thumbnail.isNotEmpty ? Uri.tryParse(s.thumbnail) : null,
      );

  void _broadcastState(PlaybackEvent event) {
    final playing = _player.playing;
    playbackState.add(playbackState.value.copyWith(
      controls: [
        MediaControl.skipToPrevious,
        if (playing) MediaControl.pause else MediaControl.play,
        MediaControl.skipToNext,
      ],
      systemActions: const {
        MediaAction.seek,
        MediaAction.seekForward,
        MediaAction.seekBackward,
      },
      androidCompactActionIndices: const [0, 1, 2],
      processingState: const {
        ProcessingState.idle: AudioProcessingState.idle,
        ProcessingState.loading: AudioProcessingState.loading,
        ProcessingState.buffering: AudioProcessingState.buffering,
        ProcessingState.ready: AudioProcessingState.ready,
        ProcessingState.completed: AudioProcessingState.completed,
      }[_player.processingState]!,
      playing: playing,
      updatePosition: _player.position,
      bufferedPosition: _player.bufferedPosition,
      speed: _player.speed,
      queueIndex: _currentIndex >= 0 ? _currentIndex : null,
    ));
  }
}

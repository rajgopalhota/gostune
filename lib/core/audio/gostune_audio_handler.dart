import 'dart:async';
import 'dart:math';
import 'package:audio_service/audio_service.dart';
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
  String? _continuation;
  String? _automixPlaylistId;
  bool _shuffle = false;
  bool _repeatOne = false;
  bool _fetchingRadio = false;
  final StreamController<bool> _modeStream = StreamController<bool>.broadcast();

  List<SongItem> get songs => List.unmodifiable(_songs);
  int get currentIndex => _currentIndex;
  SongItem? get currentSong =>
      (_currentIndex >= 0 && _currentIndex < _songs.length) ? _songs[_currentIndex] : null;
  bool get shuffleEnabled => _shuffle;
  bool get repeatOneEnabled => _repeatOne;
  Stream<Duration> get positionStream => _player.positionStream;
  Stream<Duration?> get durationStream => _player.durationStream;
  Stream<bool> get modeChanges => _modeStream.stream;

  Future<void> playSongWithRadio(SongItem seed) async {
    if (seed.id.isEmpty && seed.playlistId != null) {
      final list = await _innerTube.getPlaylistSongs(seed.playlistId!);
      if (list.isEmpty) return;
      _songs
        ..clear()
        ..addAll(list);
      _currentIndex = 0;
      _continuation = null;
      _automixPlaylistId = seed.playlistId;
      _syncQueue();
      await _playIndex(0);
      return;
    }

    _songs
      ..clear()
      ..add(seed);
    _currentIndex = 0;
    _continuation = null;
    _automixPlaylistId = null;
    _syncQueue();
    await _playIndex(0);

    // Fetch infinite Up-Next / Automix radio recommendations in the background
    unawaited(_loadRadioForSeed(seed));
  }

  Future<void> playQueue(List<SongItem> items, {int initialIndex = 0}) async {
    if (items.isEmpty) return;
    _songs
      ..clear()
      ..addAll(items);
    _currentIndex = initialIndex.clamp(0, items.length - 1);
    _continuation = null;
    _automixPlaylistId = null;
    _syncQueue();
    await _playIndex(_currentIndex);
  }

  Future<void> _loadRadioForSeed(SongItem seed) async {
    try {
      final nextRes = await _innerTube.getNext(videoId: seed.id);
      final additions = nextRes.items.where((s) => !_songs.any((e) => e.id == s.id)).toList();
      if (additions.isNotEmpty) {
        _songs.addAll(additions);
        _continuation = nextRes.continuation;
        _automixPlaylistId = nextRes.automixPlaylistId;
        _syncQueue();
      }
    } catch (_) {
      // Keep playing seed track even if recommendations fail
    }
  }

  Future<void> _refillRadioIfNeeded() async {
    if (_fetchingRadio || _songs.length - _currentIndex > 4) return;
    if (_continuation == null && _automixPlaylistId == null) return;
    _fetchingRadio = true;
    try {
      final nextRes = await _innerTube.getNext(
        playlistId: _continuation == null ? _automixPlaylistId : null,
        continuation: _continuation,
      );
      final additions = nextRes.items.where((s) => !_songs.any((e) => e.id == s.id)).toList();
      if (additions.isNotEmpty) {
        _songs.addAll(additions);
        _continuation = nextRes.continuation;
        _syncQueue();
      }
    } catch (_) {
      // Ignore transient radio refill error
    } finally {
      _fetchingRadio = false;
    }
  }

  Future<void> _playIndex(int index) async {
    if (index < 0 || index >= _songs.length) return;
    _currentIndex = index;
    final song = _songs[index];
    mediaItem.add(_toMediaItem(song));
    onTrackPlayed(song);
    _modeStream.add(true);

    try {
      final stream = await _innerTube.resolveAudioStream(song.id);
      await _player.setAudioSource(
        AudioSource.uri(
          Uri.parse(stream.url),
          headers: {'User-Agent': stream.userAgent},
        ),
      );
      await _player.play();
      unawaited(_refillRadioIfNeeded());
    } catch (_) {
      // Skip unplayable item cleanly
      if (_currentIndex + 1 < _songs.length) {
        await skipToNext();
      }
    }
  }

  Future<void> jumpToIndex(int index) => _playIndex(index);

  void toggleShuffle() {
    _shuffle = !_shuffle;
    _modeStream.add(true);
  }

  void toggleRepeatOne() {
    _repeatOne = !_repeatOne;
    _modeStream.add(true);
  }

  void _handleTrackCompleted() {
    if (_repeatOne) {
      unawaited(_player.seek(Duration.zero).then((_) => _player.play()));
      return;
    }
    unawaited(skipToNext());
  }

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async {
    if (_songs.isEmpty) return;
    if (_shuffle && _songs.length > 1) {
      final next = Random().nextInt(_songs.length);
      await _playIndex(next == _currentIndex ? (_currentIndex + 1) % _songs.length : next);
      return;
    }
    if (_currentIndex + 1 < _songs.length) {
      await _playIndex(_currentIndex + 1);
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
      await _playIndex(_currentIndex - 1);
    }
  }

  @override
  Future<void> stop() async {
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

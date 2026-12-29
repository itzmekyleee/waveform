import 'dart:async';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../models/playlist_model.dart';
import '../models/song_model.dart';
import 'storage_service.dart';

/// Builds the queue for a playback request.
///
/// When shuffle is enabled the selected song stays first so playback starts
/// with what the user tapped, and the rest of the queue is randomized.
({List<Song> queue, int index}) preparePlaybackQueue(
  List<Song> songs, {
  int startIndex = 0,
  bool shuffle = false,
  math.Random? random,
}) {
  final queue = List<Song>.from(songs);
  if (queue.isEmpty) return (queue: queue, index: 0);

  var index = startIndex;
  if (index < 0 || index >= queue.length) index = 0;

  if (shuffle && queue.length > 1) {
    final current = queue.removeAt(index);
    queue.shuffle(random);
    queue.insert(0, current);
    index = 0;
  }

  return (queue: queue, index: index);
}

/// Direct [BaseAudioHandler] that owns a single [AudioPlayer] and broadcasts
/// queue/mediaItem/playbackState to audio_service (media notification,
/// lock screen, headset controls).
class WaveformAudioHandler extends BaseAudioHandler
    with QueueHandler, SeekHandler {
  final AudioPlayer _player = AudioPlayer();
  final StorageService _storage;
  List<Song> _queue = [];
  int _currentIndex = -1;
  int _loadGeneration = 0;
  AudioRepeatMode _repeatMode = AudioRepeatMode.off;
  bool _isShuffle = false;
  bool _sessionActive = false;

  AudioPlayer get player => _player;
  List<Song> get currentQueue => _queue;
  int get currentIndex => _currentIndex;
  Song? get currentSong => _currentIndex >= 0 && _currentIndex < _queue.length
      ? _queue[_currentIndex]
      : null;

  final StreamController<List<Song>> _queueController =
      StreamController<List<Song>>.broadcast();
  Stream<List<Song>> get queueStream => _queueController.stream;

  /// Emits when a custom media action changed favorites or playlists so the
  /// UI providers can reload their state.
  final StreamController<void> _libraryChangedController =
      StreamController<void>.broadcast();
  Stream<void> get libraryChanged => _libraryChangedController.stream;

  WaveformAudioHandler(this._storage) {
    _init();
  }

  void _init() {
    _isShuffle = _storage.shuffleMode;
    _player.playbackEventStream.listen(_onPlaybackEvent);
    _player.playingStream.listen((_) => _broadcastState());
  }

  void _onPlaybackEvent(PlaybackEvent event) {
    final index = event.currentIndex;
    if (index != null && index >= 0 && index < _queue.length) {
      if (_currentIndex != index) {
        _currentIndex = index;
        _syncCurrentTrackState();
      }
    }
    if (event.processingState == ProcessingState.completed) {
      handleNext();
    }
    _broadcastState();
  }

  Uri _playbackUri(Song song) {
    final contentUri = song.contentUri?.trim() ?? '';
    if (contentUri.isNotEmpty) {
      final uri = Uri.tryParse(contentUri);
      if (uri != null && uri.scheme.isNotEmpty) {
        return uri;
      }
    }

    final path = song.filePath.trim();
    if (path.startsWith('http://') || path.startsWith('https://')) {
      final uri = Uri.tryParse(path);
      if (uri != null) return uri;
    }

    if (song.id > 0 &&
        !kIsWeb &&
        defaultTargetPlatform == TargetPlatform.android) {
      return Uri.parse('content://media/external/audio/media/${song.id}');
    }

    if (path.isNotEmpty) {
      return Uri.file(path);
    }

    throw StateError('Song has no playable path or content URI');
  }

  MediaItem _mediaItemFor(Song song) {
    final albumId = song.albumId != null && song.albumId! > 0
        ? song.albumId
        : null;
    return MediaItem(
      id: song.filePath,
      title: song.displayTitle,
      artist: song.displayArtist,
      album: song.displayAlbum,
      duration: song.durationMs > 0 ? song.duration : null,
      artUri: albumId != null
          ? Uri.parse('content://media/external/audio/albumart/$albumId')
          : null,
      extras: {'songId': song.id, 'albumId': albumId},
    );
  }

  void _updateQueue() {
    queue.add(_queue.map(_mediaItemFor).toList());
    _queueController.add(_queue);
    _broadcastState();
  }

  void _syncCurrentTrackState() {
    if (_currentIndex >= 0 && _currentIndex < _queue.length) {
      mediaItem.add(_mediaItemFor(_queue[_currentIndex]));
    }
    _queueController.add(_queue);
    _broadcastState();
  }

  AudioProcessingState get _processingState {
    switch (_player.processingState) {
      case ProcessingState.idle:
        return AudioProcessingState.idle;
      case ProcessingState.loading:
        return AudioProcessingState.loading;
      case ProcessingState.buffering:
        return AudioProcessingState.buffering;
      case ProcessingState.ready:
        return AudioProcessingState.ready;
      case ProcessingState.completed:
        return AudioProcessingState.completed;
    }
  }

  AudioServiceRepeatMode get _serviceRepeatMode {
    switch (_repeatMode) {
      case AudioRepeatMode.off:
        return AudioServiceRepeatMode.none;
      case AudioRepeatMode.one:
        return AudioServiceRepeatMode.one;
      case AudioRepeatMode.all:
        return AudioServiceRepeatMode.all;
    }
  }

  void _broadcastState() {
    final song = currentSong;
    final isFavorite = song != null && _storage.isFavorite(song.id);
    final controls = <MediaControl>[
      MediaControl.skipToPrevious,
      if (_player.playing) MediaControl.pause else MediaControl.play,
      MediaControl.skipToNext,
      if (song != null)
        MediaControl.custom(
          androidIcon: isFavorite
              ? 'drawable/ic_notification_favorite_filled'
              : 'drawable/ic_notification_favorite',
          label: isFavorite ? 'Remove from favorites' : 'Add to favorites',
          name: 'toggleFavorite',
        ),
      if (song != null)
        MediaControl.custom(
          androidIcon: 'drawable/ic_notification_playlist',
          label: 'Add to playlist',
          name: 'addToPlaylist',
        ),
    ];
    // audio_service (Android) treats a transition to idle as "session ended"
    // and stops the foreground service. During source loading just_audio can
    // briefly report idle, which would kill the media notification/lock screen.
    final processingState =
        (_sessionActive && _processingState == AudioProcessingState.idle)
        ? AudioProcessingState.loading
        : _processingState;
    final playing =
        _player.playing && processingState != AudioProcessingState.idle;
    playbackState.add(
      PlaybackState(
        processingState: processingState,
        // Start the foreground service as soon as playback begins, even while
        // buffering. Never report "playing" with an idle processing state.
        playing: playing,
        controls: controls,
        androidCompactActionIndices: const [0, 1, 2],
        systemActions: const {MediaAction.seek},
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _currentIndex,
        repeatMode: _serviceRepeatMode,
        shuffleMode: _isShuffle
            ? AudioServiceShuffleMode.all
            : AudioServiceShuffleMode.none,
      ),
    );
  }

  @override
  Future<void> play() async {
    _sessionActive = true;
    await _player.play();
    _broadcastState();
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> stop() async {
    updateLastPosition();
    _sessionActive = false;
    await _player.stop();
    // Publish the idle state so Android can release the media session cleanly.
    playbackState.add(
      PlaybackState(
        processingState: AudioProcessingState.idle,
        playing: false,
        controls: const [MediaControl.play],
        androidCompactActionIndices: const [0],
        updatePosition: _player.position,
        bufferedPosition: _player.bufferedPosition,
        speed: _player.speed,
        queueIndex: _currentIndex,
      ),
    );
    await super.stop();
  }

  /// Called by Android when the user swipes the app out of Recents.
  ///
  /// The foreground media service survives the task being removed, so without
  /// this the player keeps running in the background and reopening the app
  /// attaches back to an already-playing session. Save the position and pause
  /// so a reopened app always starts paused.
  @override
  Future<void> onTaskRemoved() async {
    updateLastPosition();
    if (_player.playing) {
      await _player.pause();
    }
  }

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> skipToNext() async => handleNext();

  @override
  Future<void> skipToPrevious() async => handlePrevious();

  @override
  Future<void> skipToQueueItem(int index) async {
    await playAtQueueIndex(index);
  }

  /// Re-publishes playback state so the custom favorite icon stays in sync
  /// when the favorite is toggled from inside the app.
  void refreshMediaControls() => _broadcastState();

  /// Handles the extra lock-screen / Android Auto controls. Android's media
  /// notification itself only renders play/pause/prev/next, but these custom
  /// actions are attached to the MediaSession for other controllers.
  @override
  Future<dynamic> customAction(
    String name, [
    Map<String, dynamic>? extras,
  ]) async {
    final song = currentSong;
    if (song == null) return null;

    switch (name) {
      case 'toggleFavorite':
        await _storage.toggleFavorite(song.id);
        _libraryChangedController.add(null);
        _broadcastState();
        return null;
      case 'addToPlaylist':
        final playlists = _storage.getAllPlaylists();
        if (playlists.isEmpty) {
          await _storage.savePlaylist(
            Playlist(
              id: DateTime.now().millisecondsSinceEpoch.toString(),
              name: 'My Playlist',
              songIds: [song.id],
            ),
          );
        } else {
          playlists.sort((a, b) => b.dateModified.compareTo(a.dateModified));
          final target = playlists.first;
          if (!target.songIds.contains(song.id)) {
            target.songIds.add(song.id);
            target.dateModified = DateTime.now();
            await _storage.savePlaylist(target);
          }
        }
        _libraryChangedController.add(null);
        return null;
      default:
        return super.customAction(name, extras);
    }
  }

  Future<void> setShuffleModeEnabled(bool enabled) async {
    _isShuffle = enabled;
    await _storage.setShuffleMode(enabled);
    if (!enabled || _queue.isEmpty) {
      _broadcastState();
      return;
    }

    final prepared = preparePlaybackQueue(
      _queue,
      startIndex: _currentIndex,
      shuffle: true,
    );
    _queue = prepared.queue;
    _currentIndex = prepared.index;
    _loadGeneration++;
    _updateQueue();

    await _loadQueueAndPlay(_currentIndex);
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) async {
    switch (repeatMode) {
      case AudioServiceRepeatMode.none:
        _repeatMode = AudioRepeatMode.off;
        await _player.setLoopMode(LoopMode.off);
        break;
      case AudioServiceRepeatMode.one:
        _repeatMode = AudioRepeatMode.one;
        await _player.setLoopMode(LoopMode.one);
        break;
      case AudioServiceRepeatMode.all:
      case AudioServiceRepeatMode.group:
        _repeatMode = AudioRepeatMode.all;
        await _player.setLoopMode(LoopMode.all);
        break;
    }
    await _storage.setRepeatMode(_repeatMode.index);
    _broadcastState();
  }

  Future<void> playSongList(
    List<Song> songs, {
    int startIndex = 0,
    bool shuffle = false,
  }) async {
    if (songs.isEmpty) return;

    final shouldShuffle = shuffle || _storage.shuffleMode;
    if (shouldShuffle != _isShuffle || shuffle) {
      _isShuffle = shouldShuffle;
      await _storage.setShuffleMode(shouldShuffle);
    }

    final prepared = preparePlaybackQueue(
      songs,
      startIndex: startIndex,
      shuffle: shouldShuffle,
    );
    _queue = prepared.queue;
    _currentIndex = prepared.index;
    _loadGeneration++;
    _updateQueue();

    await _loadQueueAndPlay(_currentIndex);
  }

  Future<void> _loadQueueAndPlay(
    int index, {
    bool useFilePaths = false,
    bool autoPlay = true,
  }) async {
    if (_queue.isEmpty) return;
    _sessionActive = autoPlay || _sessionActive;
    final generation = _loadGeneration;
    index = index.clamp(0, _queue.length - 1);
    _currentIndex = index;
    // Publish immediately so Android starts/updates the media session before
    // source loading completes.
    _syncCurrentTrackState();

    Duration? initialPosition;
    if (_queue[index].id == _storage.lastTrackId) {
      final lastPos = _storage.lastPosition;
      if (lastPos > 0 &&
          (_queue[index].durationMs <= 0 ||
              lastPos < _queue[index].durationMs)) {
        initialPosition = Duration(milliseconds: lastPos);
      }
    }

    try {
      final audioSources = _queue
          .map(
            (s) => AudioSource.uri(
              useFilePaths ? Uri.file(s.filePath) : _playbackUri(s),
              tag: _mediaItemFor(s),
            ),
          )
          .toList();

      final firstUri = _queue[index].filePath.isNotEmpty
          ? _playbackUri(_queue[index])
          : Uri.file(_queue[index].filePath);
      debugPrint(
        'Loading ${_queue.length} tracks, starting at index $index: $firstUri',
      );

      await _player.setAudioSource(
        ConcatenatingAudioSource(children: audioSources),
        initialIndex: index,
        initialPosition: initialPosition,
        preload: false,
      );

      if (generation != _loadGeneration) return;

      _storage.setLastTrackId(currentSong?.id);
      await _storage.setLastQueue(_queue.map((s) => s.id).toList());

      _syncCurrentTrackState();
      if (autoPlay) {
        await play();
      } else {
        // Ensure restored session stays paused without creating an active
        // foreground media notification.
        _sessionActive = false;
        _broadcastState();
      }
      _broadcastState();
      debugPrint(
        autoPlay
            ? 'play() returned without throwing'
            : 'restored session (paused)',
      );
    } catch (e) {
      debugPrint('playSongList error: $e');
      if (generation != _loadGeneration) return;
      if (!useFilePaths && _queue.isNotEmpty) {
        debugPrint('Retrying queue with raw file paths...');
        await _loadQueueAndPlay(index, useFilePaths: true, autoPlay: autoPlay);
      }
    }
  }

  Future<void> addToQueue(Song song) async {
    final insertAt = _currentIndex >= 0 ? _currentIndex + 1 : _queue.length;
    _queue.insert(insertAt, song);
    _updateQueue();
    final source = AudioSource.uri(
      _playbackUri(song),
      tag: _mediaItemFor(song),
    );
    final concat = _player.audioSource as ConcatenatingAudioSource?;
    if (concat != null) {
      await concat.insert(insertAt, source);
    }
    await _storage.setLastQueue(_queue.map((s) => s.id).toList());
  }

  Future<void> playNext(Song song) async {
    final insertAt = _currentIndex + 1;
    _queue.insert(insertAt, song);
    _updateQueue();
    final source = AudioSource.uri(
      _playbackUri(song),
      tag: _mediaItemFor(song),
    );
    final concat = _player.audioSource as ConcatenatingAudioSource?;
    if (concat != null) {
      await concat.insert(insertAt, source);
    }
    await _storage.setLastQueue(_queue.map((s) => s.id).toList());
  }

  Future<void> removeFromQueue(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _queue.removeAt(index);
    _updateQueue();
    final concat = _player.audioSource as ConcatenatingAudioSource?;
    if (concat != null) {
      await concat.removeAt(index);
    }
    if (index < _currentIndex) {
      _currentIndex--;
    }
    await _storage.setLastQueue(_queue.map((s) => s.id).toList());
  }

  Future<void> clearQueue() async {
    if (_queue.isEmpty && currentSong == null) return;
    _loadGeneration++;
    _sessionActive = false;
    _queue.clear();
    _currentIndex = -1;
    _updateQueue();
    try {
      await _player.stop();
      final concat = _player.audioSource as ConcatenatingAudioSource?;
      if (concat != null) {
        await concat.clear();
      }
    } catch (e) {
      debugPrint('clearQueue error: $e');
    }
    mediaItem.add(null);
    await _storage.setLastQueue(const []);
    await _storage.setLastTrackId(null);
    await _storage.setLastPosition(0);
    _broadcastState();
  }

  Future<void> reorderInQueue(int oldIndex, int newIndex) async {
    final song = _queue.removeAt(oldIndex);
    _queue.insert(newIndex, song);
    _updateQueue();
    final concat = _player.audioSource as ConcatenatingAudioSource?;
    if (concat != null) {
      await concat.removeAt(oldIndex);
      await concat.insert(
        newIndex,
        AudioSource.uri(_playbackUri(song), tag: _mediaItemFor(song)),
      );
    }
    if (_currentIndex == oldIndex) {
      _currentIndex = newIndex;
    } else if (oldIndex < _currentIndex && newIndex >= _currentIndex) {
      _currentIndex--;
    } else if (oldIndex > _currentIndex && newIndex <= _currentIndex) {
      _currentIndex++;
    }
    await _storage.setLastQueue(_queue.map((s) => s.id).toList());
  }

  void handleNext() {
    if (_queue.isEmpty) return;
    var next = _currentIndex + 1;
    if (next >= _queue.length) {
      if (_repeatMode == AudioRepeatMode.all) {
        next = 0;
      } else {
        return;
      }
    }
    _currentIndex = next;
    _syncCurrentTrackState();
    _seekAndPlay(next);
  }

  Future<void> playAtQueueIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _currentIndex = index;
    _syncCurrentTrackState();
    await _seekAndPlay(index);
  }

  void handlePrevious() {
    if (_queue.isEmpty) return;
    if (_player.position.inSeconds > 3) {
      _player.seek(Duration.zero).catchError((dynamic _) {});
      return;
    }
    var prev = _currentIndex - 1;
    if (prev < 0) {
      if (_repeatMode == AudioRepeatMode.all) {
        prev = _queue.length - 1;
      } else {
        return;
      }
    }
    _currentIndex = prev;
    _syncCurrentTrackState();
    _seekAndPlay(prev);
  }

  Future<void> _seekAndPlay(int index) async {
    try {
      _sessionActive = true;
      if (_player.processingState == ProcessingState.loading) {
        await _player.processingStateStream
            .firstWhere((s) => s != ProcessingState.loading)
            .timeout(
              const Duration(seconds: 3),
              onTimeout: () => ProcessingState.idle,
            );
      }
      await _player.seek(Duration.zero, index: index);
      await play();
    } catch (e) {
      debugPrint('skip error: $e');
    }
  }

  void updateLastPosition() {
    if (currentSong != null) {
      _storage.setLastPosition(_player.position.inMilliseconds);
    }
  }

  Future<void> restoreLastSession() async {
    if (_queue.isNotEmpty || currentSong != null) return;
    final generation = _loadGeneration;
    final ids = _storage.lastQueue;
    if (ids.isEmpty) return;
    final songs = <Song>[];
    for (final id in ids) {
      final song = _storage.getSong(id);
      if (song == null) continue;
      final path = song.filePath.trim();
      if (path.isNotEmpty &&
          !path.startsWith('content://') &&
          !path.startsWith('http://') &&
          !path.startsWith('https://')) {
        try {
          if (!File(path).existsSync()) continue;
        } catch (_) {
          // If existence check fails, keep the song and let playback decide.
        }
      }
      songs.add(song);
    }
    if (songs.isEmpty) return;
    // The user may have started something while the queue was being restored.
    if (_loadGeneration != generation ||
        _queue.isNotEmpty ||
        currentSong != null) {
      return;
    }

    var index = songs.indexWhere((s) => s.id == _storage.lastTrackId);
    if (index < 0) index = 0;

    final prepared = preparePlaybackQueue(
      songs,
      startIndex: index,
      shuffle: _isShuffle || _storage.shuffleMode,
    );
    _queue = prepared.queue;
    _currentIndex = prepared.index;
    _loadGeneration++;
    _updateQueue();
    await _loadQueueAndPlay(_currentIndex, autoPlay: false);
  }
}

enum AudioRepeatMode { off, one, all }

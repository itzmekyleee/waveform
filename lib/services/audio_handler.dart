import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../models/playlist_model.dart';
import '../models/song_model.dart';
import '../utils/equalizer_presets.dart';
import 'notification_artwork.dart';
import 'replay_gain_service.dart';
import 'scanner_service.dart';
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
  final AndroidEqualizer _equalizer = AndroidEqualizer();
  final AndroidLoudnessEnhancer _loudnessEnhancer =
      AndroidLoudnessEnhancer();
  final ReplayGainService _replayGainService = ReplayGainService();
  final StorageService _storage;
  final NotificationArtworkStore _notificationArtwork;
  late final AudioPlayer _player;

  int _mediaRequestId = 0;

  List<Song> _queue = [];
  int _currentIndex = -1;
  int _loadGeneration = 0;
  AudioRepeatMode _repeatMode = AudioRepeatMode.off;
  bool _isShuffle = false;
  bool _sessionActive = false;

  bool _equalizerEnabled = false;
  String _equalizerPreset = EqualizerCurve.flatName;
  List<double> _equalizerGains = const [];
  List<double> _equalizerFrequencies = const [];
  AndroidEqualizerParameters? _equalizerParameters;
  Future<void>? _equalizerInitFuture;

  bool _replayGainEnabled = false;
  double _playbackSpeed = 1.0;
  double _pitch = 1.0;
  bool _skipSilence = false;

  AudioPlayer get player => _player;
  List<Song> get currentQueue => _queue;
  int get currentIndex => _currentIndex;
  Song? get currentSong => _currentIndex >= 0 && _currentIndex < _queue.length
      ? _queue[_currentIndex]
      : null;

  /// Android effects (equalizer, loudness boost, pitch shift, skip silence)
  /// are only wired up on Android.
  bool get supportsAudioEffects => !kIsWeb && Platform.isAndroid;

  bool get equalizerEnabled => _equalizerEnabled;
  String get equalizerPreset => _equalizerPreset;
  bool get equalizerDeviceReady => _equalizerParameters != null;
  double get equalizerMinDb => _equalizerParameters?.minDecibels ?? -12.0;
  double get equalizerMaxDb => _equalizerParameters?.maxDecibels ?? 12.0;

  List<double> get equalizerFrequencies {
    final params = _equalizerParameters;
    if (params != null) {
      return List<double>.unmodifiable(
        params.bands.map((band) => band.centerFrequency),
      );
    }
    if (_equalizerFrequencies.isNotEmpty) {
      return List<double>.unmodifiable(_equalizerFrequencies);
    }
    return EqualizerCurve.fallbackFrequencies;
  }

  List<double> get equalizerGains {
    final frequencies = equalizerFrequencies;
    if (_equalizerGains.length == frequencies.length) {
      return List<double>.unmodifiable(_equalizerGains);
    }
    return EqualizerCurve.gainsForPreset(
      _equalizerPreset,
      frequencies,
      minDb: equalizerMinDb,
      maxDb: equalizerMaxDb,
    );
  }

  bool get replayGainEnabled => _replayGainEnabled;
  double get playbackSpeed => _playbackSpeed;
  double get pitch => _pitch;
  bool get skipSilence => _skipSilence;

  final StreamController<List<Song>> _queueController =
      StreamController<List<Song>>.broadcast();
  Stream<List<Song>> get queueStream => _queueController.stream;

  /// Emits when a custom media action changed favorites or playlists so the
  /// UI providers can reload their state.
  final StreamController<void> _libraryChangedController =
      StreamController<void>.broadcast();
  Stream<void> get libraryChanged => _libraryChangedController.stream;

  WaveformAudioHandler(
    this._storage, {
    ScannerService? scanner,
    Future<Directory> Function()? cacheDirProvider,
  }) : _notificationArtwork = NotificationArtworkStore(
         scanner: scanner,
         cacheDirProvider: cacheDirProvider,
       ) {
    _equalizerEnabled = _storage.equalizerEnabled;
    _equalizerPreset = _storage.equalizerPreset;
    _equalizerGains = _storage.equalizerGains;
    _equalizerFrequencies = _storage.equalizerFrequencies;
    _replayGainEnabled = _storage.replayGainEnabled;
    _playbackSpeed = _storage.playbackSpeed.clamp(0.5, 2.0).toDouble();
    _pitch = _storage.pitch.clamp(0.5, 2.0).toDouble();
    _skipSilence = _storage.skipSilence;
    _player = AudioPlayer(
      audioPipeline: supportsAudioEffects
          ? AudioPipeline(
              androidAudioEffects: [_equalizer, _loudnessEnhancer],
            )
          : null,
    );
    _init();
    unawaited(_preloadFallbackNotificationArtwork());
  }

  void _init() {
    _isShuffle = _storage.shuffleMode;
    _player.playbackEventStream.listen(_onPlaybackEvent);
    _player.playingStream.listen((_) => _broadcastState());
    unawaited(_applyInitialAudioSettings());
  }

  Future<void> _preloadFallbackNotificationArtwork() async {
    final path = await _notificationArtwork.ensureFallbackArtwork();
    if (path == null) return;
    if (_currentIndex < 0 || _currentIndex >= _queue.length) return;
    final song = _queue[_currentIndex];
    if (_notificationArtwork.songArtworkPathFor(song.id) != null) return;
    // Push the fallback immediately if the notification was created before the
    // bundled asset finished being copied to the cache directory.
    mediaItem.add(_mediaItemFor(song));
  }

  Future<void> _ensureNotificationArtwork(Song song, int requestId) async {
    final path = await _notificationArtwork.resolveSongArtwork(song);
    if (path == null || path.isEmpty) return;
    if (_mediaRequestId == requestId &&
        _currentIndex >= 0 &&
        _currentIndex < _queue.length &&
        _queue[_currentIndex].id == song.id) {
      mediaItem.add(_mediaItemFor(song));
    }
  }

  Future<void> _applyInitialAudioSettings() async {
    try {
      if (_playbackSpeed != 1.0) {
        await _player.setSpeed(_playbackSpeed);
      }
    } catch (e) {
      debugPrint('Initial speed error: $e');
    }
    if (supportsAudioEffects) {
      try {
        if (_pitch != 1.0) await _player.setPitch(_pitch);
      } catch (e) {
        debugPrint('Initial pitch error: $e');
      }
      try {
        if (_skipSilence) await _player.setSkipSilenceEnabled(true);
      } catch (e) {
        debugPrint('Initial skip silence error: $e');
      }
      try {
        await _equalizer.setEnabled(_equalizerEnabled);
      } catch (e) {
        debugPrint('Initial equalizer error: $e');
      }
      await _applyReplayGainForCurrentTrack();
    }
  }

  void _onPlaybackEvent(PlaybackEvent event) {
    final index = event.currentIndex;
    if (index != null && index >= 0 && index < _queue.length) {
      if (_currentIndex != index) {
        _currentIndex = index;
        _syncCurrentTrackState();
      }
    }
    if (supportsAudioEffects &&
        _equalizerParameters == null &&
        event.processingState != ProcessingState.idle) {
      unawaited(_ensureEqualizerParameters());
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
    final artworkPath = _notificationArtwork.artworkPathFor(song.id);
    return MediaItem(
      id: song.filePath,
      title: song.displayTitle,
      artist: song.displayArtist,
      album: song.displayAlbum,
      duration: song.durationMs > 0 ? song.duration : null,
      artUri:
          artworkPath != null && artworkPath.isNotEmpty
              ? Uri.file(artworkPath)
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
      final song = _queue[_currentIndex];
      final requestId = ++_mediaRequestId;
      final hasArtwork =
          _notificationArtwork.songArtworkPathFor(song.id) != null;
      mediaItem.add(_mediaItemFor(song));
      if (!hasArtwork) {
        unawaited(_ensureNotificationArtwork(song, requestId));
      }
    }
    _queueController.add(_queue);
    _broadcastState();
    if (supportsAudioEffects && _replayGainEnabled) {
      unawaited(_applyReplayGainForCurrentTrack());
    }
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

  /// Reloads queue/metadata after tag edits or a backup restore.
  void refreshQueueMetadataFromStorage() {
    if (_queue.isEmpty) return;
    _queue = [
      for (final song in _queue) _storage.getSong(song.id) ?? song,
    ];
    _syncCurrentTrackState();
  }

  /// Re-applies persisted audio settings after a backup restore.
  Future<void> reloadAudioSettingsFromStorage() async {
    _equalizerEnabled = _storage.equalizerEnabled;
    _equalizerPreset = _storage.equalizerPreset;
    _equalizerGains = _storage.equalizerGains;
    _equalizerFrequencies = _storage.equalizerFrequencies;
    _replayGainEnabled = _storage.replayGainEnabled;
    _playbackSpeed = _storage.playbackSpeed.clamp(0.5, 2.0).toDouble();
    _pitch = _storage.pitch.clamp(0.5, 2.0).toDouble();
    _skipSilence = _storage.skipSilence;
    try {
      await _player.setSpeed(_playbackSpeed);
    } catch (e) {
      debugPrint('Reload speed error: $e');
    }
    if (!supportsAudioEffects) return;
    try {
      await _player.setPitch(_pitch);
    } catch (e) {
      debugPrint('Reload pitch error: $e');
    }
    try {
      await _player.setSkipSilenceEnabled(_skipSilence);
    } catch (e) {
      debugPrint('Reload skip silence error: $e');
    }
    try {
      await _equalizer.setEnabled(_equalizerEnabled);
    } catch (e) {
      debugPrint('Reload equalizer error: $e');
    }
    final params = _equalizerParameters;
    if (params != null) {
      await _applyEqualizerBands(params);
    } else if (_player.processingState != ProcessingState.idle) {
      await _ensureEqualizerParameters();
    }
    await _applyReplayGainForCurrentTrack();
  }

  // ---- Audio enhancements ----

  Future<void> setPlaybackSpeed(double speed) async {
    final value = speed.clamp(0.5, 2.0).toDouble();
    _playbackSpeed = value;
    await _storage.setPlaybackSpeed(value);
    try {
      await _player.setSpeed(value);
    } catch (e) {
      debugPrint('setSpeed error: $e');
    }
  }

  Future<void> setPitch(double pitch) async {
    final value = pitch.clamp(0.5, 2.0).toDouble();
    _pitch = value;
    await _storage.setPitch(value);
    if (!supportsAudioEffects) return;
    try {
      await _player.setPitch(value);
    } catch (e) {
      debugPrint('setPitch error: $e');
    }
  }

  Future<void> setSkipSilence(bool enabled) async {
    _skipSilence = enabled;
    await _storage.setSkipSilence(enabled);
    if (!supportsAudioEffects) return;
    try {
      await _player.setSkipSilenceEnabled(enabled);
    } catch (e) {
      debugPrint('setSkipSilence error: $e');
    }
  }

  Future<void> setReplayGainEnabled(bool enabled) async {
    _replayGainEnabled = enabled;
    await _storage.setReplayGainEnabled(enabled);
    if (!supportsAudioEffects) return;
    await _applyReplayGainForCurrentTrack();
  }

  Future<void> setEqualizerEnabled(bool enabled) async {
    _equalizerEnabled = enabled;
    await _storage.setEqualizerEnabled(enabled);
    if (!supportsAudioEffects) return;
    try {
      await _equalizer.setEnabled(enabled);
    } catch (e) {
      debugPrint('setEqualizerEnabled error: $e');
    }
    final params = _equalizerParameters;
    if (params != null) {
      await _applyEqualizerBands(params);
    } else if (_player.processingState != ProcessingState.idle) {
      await _ensureEqualizerParameters();
    }
  }

  Future<void> setEqualizerState({
    required String preset,
    required List<double> gains,
    required List<double> frequencies,
  }) async {
    _equalizerPreset = preset;
    _equalizerGains = List<double>.from(gains);
    _equalizerFrequencies = List<double>.from(frequencies);
    await _storage.setEqualizerPreset(preset);
    await _storage.setEqualizerGains(_equalizerGains);
    await _storage.setEqualizerFrequencies(_equalizerFrequencies);
    if (!supportsAudioEffects) return;
    final params = _equalizerParameters;
    if (params != null) {
      await _applyEqualizerBands(params);
    } else if (_player.processingState != ProcessingState.idle) {
      await _ensureEqualizerParameters();
    }
  }

  /// Returns the device equalizer parameters when the audio session is active,
  /// or null when they are not available yet (for example before first play).
  Future<AndroidEqualizerParameters?> loadEqualizerParameters() async {
    if (!supportsAudioEffects) return null;
    final cached = _equalizerParameters;
    if (cached != null) {
      await _applyEqualizerBands(cached);
      return cached;
    }
    if (_player.processingState == ProcessingState.idle) return null;
    await _ensureEqualizerParameters();
    return _equalizerParameters;
  }

  Future<void> _ensureEqualizerParameters() {
    if (!supportsAudioEffects) return Future.value();
    if (_equalizerParameters != null) return Future.value();
    return _equalizerInitFuture ??= _loadEqualizerParameters().whenComplete(
      () => _equalizerInitFuture = null,
    );
  }

  Future<void> _loadEqualizerParameters() async {
    try {
      final params = await _equalizer.parameters.timeout(
        const Duration(seconds: 4),
      );
      _equalizerParameters = params;
      await _applyEqualizerBands(params);
    } catch (e) {
      debugPrint('Equalizer parameters unavailable: $e');
    }
  }

  Future<void> _applyEqualizerBands(AndroidEqualizerParameters params) async {
    final deviceFrequencies = params.bands
        .map((band) => band.centerFrequency)
        .toList(growable: false);
    final deviceGains = _gainsForDevice(params, deviceFrequencies);
    for (var i = 0; i < params.bands.length && i < deviceGains.length; i++) {
      try {
        await params.bands[i].setGain(deviceGains[i]);
      } catch (e) {
        debugPrint('Equalizer band error: $e');
      }
    }
    final changed =
        !_sameDoubles(_equalizerFrequencies, deviceFrequencies) ||
        !_sameDoubles(_equalizerGains, deviceGains);
    _equalizerFrequencies = List<double>.from(deviceFrequencies);
    _equalizerGains = List<double>.from(deviceGains);
    if (changed) {
      await _storage.setEqualizerFrequencies(_equalizerFrequencies);
      await _storage.setEqualizerGains(_equalizerGains);
    }
  }

  List<double> _gainsForDevice(
    AndroidEqualizerParameters params,
    List<double> deviceFrequencies,
  ) {
    final storedFrequencies = _equalizerFrequencies;
    final storedGains = _equalizerGains;
    List<double> gains;
    if (storedGains.length == deviceFrequencies.length &&
        storedFrequencies.length == deviceFrequencies.length &&
        _sameFrequencies(storedFrequencies, deviceFrequencies)) {
      gains = storedGains;
    } else if (storedFrequencies.isNotEmpty &&
        storedGains.length == storedFrequencies.length) {
      gains = EqualizerCurve.mapGains(
        fromFrequencies: storedFrequencies,
        fromGains: storedGains,
        toFrequencies: deviceFrequencies,
        minDb: params.minDecibels,
        maxDb: params.maxDecibels,
      );
    } else {
      gains = EqualizerCurve.gainsForPreset(
        _equalizerPreset,
        deviceFrequencies,
        minDb: params.minDecibels,
        maxDb: params.maxDecibels,
      );
    }
    return [
      for (final gain in gains)
        gain.clamp(params.minDecibels, params.maxDecibels).toDouble(),
    ];
  }

  bool _sameFrequencies(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      final tolerance = math.max(1.0, a[i].abs() * 0.01);
      if ((a[i] - b[i]).abs() > tolerance) return false;
    }
    return true;
  }

  bool _sameDoubles(List<double> a, List<double> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if ((a[i] - b[i]).abs() > 0.01) return false;
    }
    return true;
  }

  Future<void> _applyReplayGainForCurrentTrack() async {
    if (!supportsAudioEffects) return;
    final song = currentSong;
    if (!_replayGainEnabled || song == null) {
      try {
        await _loudnessEnhancer.setTargetGain(0);
        await _loudnessEnhancer.setEnabled(false);
      } catch (_) {
        // Effects may not be attached on this platform.
      }
      return;
    }
    final gainDb = await _replayGainService.trackGainDb(song);
    if (!_replayGainEnabled || currentSong?.id != song.id) return;
    final boost = (gainDb ?? 0.0).clamp(0.0, 12.0).toDouble();
    try {
      await _loudnessEnhancer.setTargetGain(boost);
      await _loudnessEnhancer.setEnabled(boost > 0.05);
    } catch (e) {
      debugPrint('ReplayGain apply error: $e');
    }
  }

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

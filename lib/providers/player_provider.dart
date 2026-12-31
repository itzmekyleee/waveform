import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:audio_service/audio_service.dart';
import '../models/song_model.dart';
import '../services/audio_handler.dart';
import '../services/storage_service.dart';
import '../utils/equalizer_presets.dart';
import 'library_provider.dart';

class PlayerProvider extends ChangeNotifier {
  final WaveformAudioHandler _audioHandler;
  final StorageService _storage;
  final LibraryProvider? _library;

  Song? _currentSong;
  List<Song> _queue = [];
  int _currentIndex = -1;
  bool _isPlaying = false;
  Duration _position = Duration.zero;
  Duration _duration = Duration.zero;
  bool _isShuffle = false;
  AudioRepeatMode _repeatMode = AudioRepeatMode.off;
  double _volume = 1.0;
  bool _isMuted = false;
  Timer? _sleepTimer;
  int? _sleepTimerSecondsRemaining;
  StreamSubscription? _positionSub;
  StreamSubscription? _playingSub;
  StreamSubscription? _durationSub;
  StreamSubscription? _queueSub;
  DateTime? _lastPositionSave;

  bool _gaplessEnabled = true;
  int _crossfadeSeconds = 0;
  bool _replayGainEnabled = false;
  double _playbackSpeed = 1.0;
  double _pitch = 1.0;
  bool _skipSilence = false;

  bool _equalizerEnabled = false;
  String _equalizerPreset = EqualizerCurve.flatName;
  List<double> _equalizerGains = const [];
  List<double> _equalizerFrequencies = EqualizerCurve.fallbackFrequencies;
  double _equalizerMinDb = -12.0;
  double _equalizerMaxDb = 12.0;
  bool _equalizerDeviceReady = false;

  double _sleepFadeGain = 1.0;
  double _transitionGain = 1.0;
  Timer? _fadeInTimer;
  Timer? _fadeOutTimer;
  int? _lastObservedSongId;

  PlayerProvider(this._audioHandler, this._storage, [this._library]) {
    _init();
  }

  void _onDurationKnown(Duration duration) {
    if (duration.inMilliseconds <= 0) return;
    if (_duration != duration) {
      _duration = duration;
      notifyListeners();
    }
    final song = _currentSong;
    if (song != null && song.durationMs != duration.inMilliseconds) {
      _library?.updateSongDuration(song.id, duration.inMilliseconds);
    }
  }

  void _syncFromAudioHandler() {
    _queue = _audioHandler.currentQueue;
    _currentIndex = _audioHandler.currentIndex;
    _currentSong = _audioHandler.currentSong;
    _isPlaying = _audioHandler.player.playing;
    final duration = _audioHandler.player.duration;
    if (duration != null) {
      _onDurationKnown(duration);
    }
    _position = _audioHandler.player.position;
    _handleObservedSongChange();
    notifyListeners();
  }

  void _init() {
    _volume = _storage.volume;
    _isShuffle = _storage.shuffleMode;
    _repeatMode =
        AudioRepeatMode.values[_storage.repeatMode.clamp(
          0,
          AudioRepeatMode.values.length - 1,
        )];
    _gaplessEnabled = _storage.gaplessEnabled;
    _crossfadeSeconds = _storage.crossfadeSeconds;
    _replayGainEnabled = _storage.replayGainEnabled;
    _playbackSpeed = _storage.playbackSpeed.clamp(0.5, 2.0).toDouble();
    _pitch = _storage.pitch.clamp(0.5, 2.0).toDouble();
    _skipSilence = _storage.skipSilence;
    _equalizerEnabled = _storage.equalizerEnabled;
    _equalizerPreset = _storage.equalizerPreset;
    final storedFrequencies = _storage.equalizerFrequencies;
    _equalizerFrequencies = storedFrequencies.isNotEmpty
        ? storedFrequencies
        : EqualizerCurve.fallbackFrequencies;
    final storedGains = _storage.equalizerGains;
    _equalizerGains = storedGains.length == _equalizerFrequencies.length
        ? storedGains
        : EqualizerCurve.gainsForPreset(_equalizerPreset, _equalizerFrequencies);

    _applyOutputVolume();
    if (_isShuffle) {
      _audioHandler.setShuffleModeEnabled(true);
    }

    _positionSub = _audioHandler.player.positionStream.listen((pos) {
      final previousPosition = _position;
      _position = pos;
      if (_fadeInTimer == null &&
          _fadeInSeconds > 0 &&
          previousPosition > const Duration(seconds: 1) &&
          pos < const Duration(milliseconds: 600) &&
          _duration.inMilliseconds > 0 &&
          (_duration - previousPosition).inMilliseconds.abs() < 1500) {
        _startFadeIn();
      }
      _applyFadeOutTarget();
      final now = DateTime.now();
      if (_isPlaying &&
          (_lastPositionSave == null ||
              now.difference(_lastPositionSave!).inSeconds >= 5)) {
        _lastPositionSave = now;
        _audioHandler.updateLastPosition();
      }
    });

    _playingSub = _audioHandler.player.playingStream.listen((playing) {
      _isPlaying = playing;
      if (!playing) {
        _audioHandler.updateLastPosition();
      }
      _syncFadeOutTimer();
      notifyListeners();
    });

    _durationSub = _audioHandler.player.durationStream.listen((dur) {
      if (dur != null) {
        _onDurationKnown(dur);
      }
    });

    _queueSub = _audioHandler.queueStream.listen((q) {
      _queue = q;
      _currentIndex = _audioHandler.currentIndex;
      _currentSong = _audioHandler.currentSong;
      _handleObservedSongChange();
      notifyListeners();
    });

    _audioHandler.player.currentIndexStream.listen((index) {
      if (index != null && index >= 0 && index < _queue.length) {
        _currentIndex = index;
        _currentSong = _audioHandler.currentSong;
        _syncFromAudioHandler();
      }
    });

    _audioHandler.mediaItem.listen((item) {
      if (item != null) {
        final extras = item.extras;
        if (extras != null && extras['songId'] != null) {
          final song = _storage.getSong(extras['songId']);
          if (song != null) {
            _currentSong = song;
            _handleObservedSongChange();
            _storage.setLastTrackId(song.id);
            notifyListeners();
          }
        }
      }
    });

    unawaited(_restoreLastSession());
  }

  Future<void> _restoreLastSession() async {
    try {
      await _audioHandler.restoreLastSession();
      _syncFromAudioHandler();
    } catch (_) {
      // Ignore restore failures; a fresh session still works.
    }
  }

  Song? get currentSong => _currentSong;
  List<Song> get queue => _queue;
  int get currentIndex => _currentIndex;
  bool get isPlaying => _isPlaying;
  Duration get position => _position;
  Duration get duration => _duration;
  bool get isShuffle => _isShuffle;
  AudioRepeatMode get repeatMode => _repeatMode;
  double get volume => _volume;
  bool get isMuted => _isMuted;
  int? get sleepTimerSecondsRemaining => _sleepTimerSecondsRemaining;
  bool get hasCurrentSong => _currentSong != null;

  bool get gaplessEnabled => _gaplessEnabled;
  int get crossfadeSeconds => _crossfadeSeconds;
  bool get replayGainEnabled => _replayGainEnabled;
  double get playbackSpeed => _playbackSpeed;
  double get pitch => _pitch;
  bool get skipSilence => _skipSilence;

  bool get equalizerEnabled => _equalizerEnabled;
  String get equalizerPreset => _equalizerPreset;
  List<double> get equalizerGains => List<double>.unmodifiable(_equalizerGains);
  List<double> get equalizerFrequencies =>
      List<double>.unmodifiable(_equalizerFrequencies);
  double get equalizerMinDb => _equalizerMinDb;
  double get equalizerMaxDb => _equalizerMaxDb;
  bool get equalizerDeviceReady => _equalizerDeviceReady;
  bool get supportsAudioEffects => _audioHandler.supportsAudioEffects;

  WaveformAudioHandler get audioHandler => _audioHandler;

  /// Refreshes the current queue's display metadata after tag edits.
  void refreshMetadataFromStorage() {
    _audioHandler.refreshQueueMetadataFromStorage();
    _queue = _audioHandler.currentQueue;
    _currentSong = _audioHandler.currentSong;
    notifyListeners();
  }

  /// Re-reads persisted settings after a backup restore.
  Future<void> reloadFromStorage() async {
    _volume = _storage.volume;
    _isShuffle = _storage.shuffleMode;
    _repeatMode =
        AudioRepeatMode.values[_storage.repeatMode.clamp(
          0,
          AudioRepeatMode.values.length - 1,
        )];
    _gaplessEnabled = _storage.gaplessEnabled;
    _crossfadeSeconds = _storage.crossfadeSeconds;
    _replayGainEnabled = _storage.replayGainEnabled;
    _playbackSpeed = _storage.playbackSpeed.clamp(0.5, 2.0).toDouble();
    _pitch = _storage.pitch.clamp(0.5, 2.0).toDouble();
    _skipSilence = _storage.skipSilence;
    _equalizerEnabled = _storage.equalizerEnabled;
    _equalizerPreset = _storage.equalizerPreset;
    final storedFrequencies = _storage.equalizerFrequencies;
    _equalizerFrequencies = storedFrequencies.isNotEmpty
        ? storedFrequencies
        : EqualizerCurve.fallbackFrequencies;
    final storedGains = _storage.equalizerGains;
    _equalizerGains = storedGains.length == _equalizerFrequencies.length
        ? storedGains
        : EqualizerCurve.gainsForPreset(_equalizerPreset, _equalizerFrequencies);
    _applyOutputVolume();
    _handleTransitionSettingsChanged();
    await _audioHandler.reloadAudioSettingsFromStorage();
    notifyListeners();
  }

  Future<void> play() async {
    await _audioHandler.play();
  }

  Future<void> pause() async {
    _audioHandler.updateLastPosition();
    await _audioHandler.pause();
  }

  void savePlaybackPosition() {
    _audioHandler.updateLastPosition();
  }

  Future<void> togglePlayPause() async {
    if (_isPlaying) {
      await pause();
    } else {
      await play();
    }
  }

  Future<void> seek(Duration position) async {
    _cancelFadeIn(resetToFull: true);
    _transitionGain = 1.0;
    _applyOutputVolume();
    await _audioHandler.seek(position);
    _applyFadeOutTarget();
  }

  Future<void> playSong(Song song) async {
    final songs = _storage.getAllSongs();
    final index = songs.indexWhere((s) => s.id == song.id);
    if (index >= 0) {
      await _audioHandler.playSongList(
        songs,
        startIndex: index,
        shuffle: _isShuffle,
      );
    } else {
      await _audioHandler.playSongList([song], startIndex: 0);
    }
  }

  Future<void> playSongList(
    List<Song> songs, {
    int? startIndex,
    bool shuffle = false,
  }) async {
    // Explicitly asking to shuffle (e.g. a Shuffle button) turns shuffle mode
    // on, so later playback requests from search or the library keep shuffling.
    if (shuffle && !_isShuffle) {
      _isShuffle = true;
      await _storage.setShuffleMode(true);
      notifyListeners();
    }
    // A passed startIndex means the user picked a specific song, which stays
    // first even in shuffle mode. Shuffle buttons pass no start index, so pick
    // a random first track too instead of always starting with track one.
    final resolvedStart =
        startIndex ??
        ((_isShuffle && songs.isNotEmpty)
            ? math.Random().nextInt(songs.length)
            : 0);
    await _audioHandler.playSongList(
      songs,
      startIndex: resolvedStart,
      shuffle: _isShuffle,
    );
  }

  Future<void> skipToNext() async {
    _audioHandler.handleNext();
  }

  Future<void> skipToPrevious() async {
    _audioHandler.handlePrevious();
  }

  Future<void> playAtQueueIndex(int index) async {
    await _audioHandler.playAtQueueIndex(index);
  }

  Future<void> setShuffle(bool enabled) async {
    if (_isShuffle == enabled) return;
    _isShuffle = enabled;
    // Reflect the toggle immediately; reordering/reloading the audio source can
    // take a moment and must not leave the shuffle control showing old state.
    notifyListeners();
    try {
      await _audioHandler.setShuffleModeEnabled(enabled);
    } catch (e) {
      debugPrint('Failed to update shuffle mode: $e');
    }
  }

  Future<void> toggleShuffle() async {
    await setShuffle(!_isShuffle);
  }

  Future<void> cycleRepeat() async {
    final AudioServiceRepeatMode serviceMode;
    switch (_repeatMode) {
      case AudioRepeatMode.off:
        _repeatMode = AudioRepeatMode.one;
        serviceMode = AudioServiceRepeatMode.one;
        break;
      case AudioRepeatMode.one:
        _repeatMode = AudioRepeatMode.all;
        serviceMode = AudioServiceRepeatMode.all;
        break;
      case AudioRepeatMode.all:
        _repeatMode = AudioRepeatMode.off;
        serviceMode = AudioServiceRepeatMode.none;
        break;
    }
    // Update the repeat icon before waiting on the platform loop-mode call.
    notifyListeners();
    try {
      await _audioHandler.setRepeatMode(serviceMode);
    } catch (e) {
      debugPrint('Failed to update repeat mode: $e');
    }
  }

  double get _outputVolume {
    if (_isMuted) return 0.0;
    return (_volume * _sleepFadeGain * _transitionGain).clamp(0.0, 1.0);
  }

  void _applyOutputVolume() {
    _audioHandler.player.setVolume(_outputVolume);
  }

  Future<void> setVolume(double value) async {
    _volume = value.clamp(0.0, 1.0);
    _isMuted = _volume <= 0.0;
    _applyOutputVolume();
    // Notify before persisting so mute/volume controls react on this frame.
    notifyListeners();
    await _storage.setVolume(_volume);
  }

  Future<void> toggleMute() async {
    if (_isMuted) {
      _isMuted = false;
      if (_volume <= 0) _volume = 1.0;
    } else {
      _isMuted = true;
    }
    _applyOutputVolume();
    notifyListeners();
  }

  Future<void> addToQueue(Song song) async {
    await _audioHandler.addToQueue(song);
  }

  Future<void> playNext(Song song) async {
    await _audioHandler.playNext(song);
  }

  Future<void> removeFromQueue(int index) async {
    await _audioHandler.removeFromQueue(index);
  }

  Future<void> reorderQueue(int oldIndex, int newIndex) async {
    await _audioHandler.reorderInQueue(oldIndex, newIndex);
  }

  Future<void> clearQueue() async {
    await _audioHandler.clearQueue();
  }

  // ---- Audio enhancements ----

  Future<void> setPlaybackSpeed(double speed) async {
    final value = speed.clamp(0.5, 2.0).toDouble();
    if ((_playbackSpeed - value).abs() < 0.001) return;
    _playbackSpeed = value;
    await _audioHandler.setPlaybackSpeed(value);
    notifyListeners();
  }

  Future<void> setPitch(double pitch) async {
    final value = pitch.clamp(0.5, 2.0).toDouble();
    if ((_pitch - value).abs() < 0.001) return;
    _pitch = value;
    await _audioHandler.setPitch(value);
    notifyListeners();
  }

  Future<void> setSkipSilence(bool enabled) async {
    if (_skipSilence == enabled) return;
    _skipSilence = enabled;
    await _audioHandler.setSkipSilence(enabled);
    notifyListeners();
  }

  Future<void> setReplayGainEnabled(bool enabled) async {
    if (_replayGainEnabled == enabled) return;
    _replayGainEnabled = enabled;
    await _audioHandler.setReplayGainEnabled(enabled);
    notifyListeners();
  }

  Future<void> setGaplessEnabled(bool enabled) async {
    if (_gaplessEnabled == enabled) return;
    _gaplessEnabled = enabled;
    await _storage.setGaplessEnabled(enabled);
    _handleTransitionSettingsChanged();
    notifyListeners();
  }

  Future<void> setCrossfadeSeconds(int seconds) async {
    final value = seconds.clamp(0, 15);
    if (_crossfadeSeconds == value) return;
    _crossfadeSeconds = value;
    await _storage.setCrossfadeSeconds(value);
    _handleTransitionSettingsChanged();
    notifyListeners();
  }

  Future<void> setEqualizerEnabled(bool enabled) async {
    if (_equalizerEnabled == enabled) return;
    _equalizerEnabled = enabled;
    await _audioHandler.setEqualizerEnabled(enabled);
    notifyListeners();
  }

  Future<void> selectEqualizerPreset(String preset) async {
    final definition = EqualizerCurve.presetByName(preset);
    _equalizerPreset = definition.name;
    _equalizerGains = EqualizerCurve.gainsForPreset(
      definition.name,
      _equalizerFrequencies,
      minDb: _equalizerMinDb,
      maxDb: _equalizerMaxDb,
    );
    await _audioHandler.setEqualizerState(
      preset: _equalizerPreset,
      gains: _equalizerGains,
      frequencies: _equalizerFrequencies,
    );
    notifyListeners();
  }

  Future<void> setEqualizerBandGain(int index, double gain) async {
    if (index < 0 || index >= _equalizerGains.length) return;
    final clamped = gain.clamp(_equalizerMinDb, _equalizerMaxDb).toDouble();
    if ((_equalizerGains[index] - clamped).abs() < 0.001) return;
    final updated = List<double>.from(_equalizerGains);
    updated[index] = clamped;
    _equalizerGains = updated;
    _equalizerPreset = EqualizerCurve.customName;
    await _audioHandler.setEqualizerState(
      preset: _equalizerPreset,
      gains: _equalizerGains,
      frequencies: _equalizerFrequencies,
    );
    notifyListeners();
  }

  Future<void> refreshEqualizerDevice() async {
    final params = await _audioHandler.loadEqualizerParameters();
    if (params == null) {
      if (_equalizerDeviceReady) {
        _equalizerDeviceReady = false;
        notifyListeners();
      }
      return;
    }
    _equalizerDeviceReady = true;
    _equalizerMinDb = params.minDecibels;
    _equalizerMaxDb = params.maxDecibels;
    _equalizerFrequencies = _audioHandler.equalizerFrequencies;
    _equalizerGains = _audioHandler.equalizerGains;
    _equalizerPreset = _audioHandler.equalizerPreset;
    notifyListeners();
  }

  // ---- Transition fades ----

  double get _fadeOutSeconds {
    if (_crossfadeSeconds > 0) return _crossfadeSeconds.toDouble();
    if (!_gaplessEnabled) return 0.35;
    return 0.0;
  }

  double get _fadeInSeconds {
    if (_crossfadeSeconds > 0) {
      return math.min(_crossfadeSeconds.toDouble(), 3.0);
    }
    if (!_gaplessEnabled) return 0.35;
    return 0.0;
  }

  void _handleTransitionSettingsChanged() {
    _cancelFadeIn(resetToFull: true);
    _transitionGain = 1.0;
    _applyOutputVolume();
    _syncFadeOutTimer();
    _applyFadeOutTarget();
  }

  void _syncFadeOutTimer() {
    final shouldRun = _isPlaying && _fadeOutSeconds > 0;
    if (shouldRun) {
      _fadeOutTimer ??= Timer.periodic(
        const Duration(milliseconds: 50),
        (_) => _applyFadeOutTarget(),
      );
    } else {
      _fadeOutTimer?.cancel();
      _fadeOutTimer = null;
    }
  }

  void _handleObservedSongChange() {
    final id = _currentSong?.id;
    if (id == _lastObservedSongId) return;
    final previous = _lastObservedSongId;
    _lastObservedSongId = id;
    if (previous == null) return;
    if (id == null) {
      _cancelFadeIn(resetToFull: true);
      return;
    }
    _startFadeIn();
  }

  void _startFadeIn() {
    final duration = _fadeInSeconds;
    if (duration <= 0) {
      _cancelFadeIn(resetToFull: true);
      return;
    }
    _fadeInTimer?.cancel();
    _transitionGain = 0.0;
    _applyOutputVolume();
    var playedMs = 0;
    final totalMs = (duration * 1000).round();
    _fadeInTimer = Timer.periodic(const Duration(milliseconds: 50), (timer) {
      if (_fadeInTimer != timer) {
        timer.cancel();
        return;
      }
      if (_isPlaying) playedMs += 50;
      final t = (playedMs / totalMs).clamp(0.0, 1.0);
      final eased = 1 - math.pow(1 - t, 2).toDouble();
      _transitionGain = eased.clamp(0.0, 1.0);
      _applyOutputVolume();
      if (t >= 1.0) {
        timer.cancel();
        _fadeInTimer = null;
        _transitionGain = 1.0;
        _applyOutputVolume();
      }
    });
  }

  void _cancelFadeIn({bool resetToFull = false}) {
    _fadeInTimer?.cancel();
    _fadeInTimer = null;
    if (resetToFull && _transitionGain != 1.0) {
      _transitionGain = 1.0;
      _applyOutputVolume();
    }
  }

  void _applyFadeOutTarget() {
    final fadeOut = _fadeOutSeconds;
    if (fadeOut <= 0) {
      if (_transitionGain != 1.0) {
        _fadeInTimer?.cancel();
        _fadeInTimer = null;
        _transitionGain = 1.0;
        _applyOutputVolume();
      }
      return;
    }
    if (_fadeInTimer != null) return;
    final duration = _duration;
    if (duration.inMilliseconds <= 0) return;
    final position = _audioHandler.player.position;
    final remainingMs = duration.inMilliseconds - position.inMilliseconds;
    if (remainingMs <= 0) return;
    final remainingSeconds = remainingMs / 1000.0;
    final target = remainingSeconds < fadeOut
        ? (remainingSeconds / fadeOut).clamp(0.0, 1.0)
        : 1.0;
    if ((target - _transitionGain).abs() > 0.003) {
      _transitionGain = target;
      _applyOutputVolume();
    }
  }

  void startSleepTimer(int seconds) {
    cancelSleepTimer();
    _sleepTimerSecondsRemaining = seconds;
    _sleepFadeGain = 1.0;
    _sleepTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      final remaining = _sleepTimerSecondsRemaining;
      if (remaining != null && remaining > 0) {
        final next = remaining - 1;
        _sleepTimerSecondsRemaining = next;
        // Fade out over the last 10 seconds.
        if (next <= 10) {
          _sleepFadeGain = (next / 10.0).clamp(0.0, 1.0);
          _applyOutputVolume();
        }
        notifyListeners();
      } else {
        timer.cancel();
        _sleepTimer = null;
        _sleepTimerSecondsRemaining = null;
        notifyListeners();
        unawaited(_finishSleepTimer());
      }
    });
    notifyListeners();
  }

  Future<void> _finishSleepTimer() async {
    _sleepFadeGain = 0.0;
    _applyOutputVolume();
    await pause();
    _sleepFadeGain = 1.0;
    _applyOutputVolume();
    notifyListeners();
  }

  void cancelSleepTimer() {
    _sleepTimer?.cancel();
    _sleepTimer = null;
    _sleepTimerSecondsRemaining = null;
    _sleepFadeGain = 1.0;
    _applyOutputVolume();
    notifyListeners();
  }

  void updatePlayHistory(Song song) async {
    await _storage.incrementPlayCount(song.id);
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    _playingSub?.cancel();
    _durationSub?.cancel();
    _queueSub?.cancel();
    _sleepTimer?.cancel();
    _fadeInTimer?.cancel();
    _fadeOutTimer?.cancel();
    _audioHandler.updateLastPosition();
    super.dispose();
  }
}

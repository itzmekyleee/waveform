import 'package:hive/hive.dart';
import '../models/song_model.dart';
import '../models/playlist_model.dart';
import '../utils/constants.dart';

class StorageService {
  late Box _settingsBox;
  late Box<Song> _songBox;
  late Box<Playlist> _playlistBox;
  late Box<int> _favoritesBox;

  Future<void> init() async {
    _settingsBox = await Hive.openBox(AppConstants.settingsBox);
    _songBox = await Hive.openBox<Song>(AppConstants.songBox);
    _playlistBox = await Hive.openBox<Playlist>(AppConstants.playlistBox);
    _favoritesBox = await Hive.openBox<int>(AppConstants.favoritesBox);
  }

  // Settings
  dynamic getSetting(String key, {dynamic defaultValue}) {
    return _settingsBox.get(key, defaultValue: defaultValue);
  }

  Future<void> setSetting(String key, dynamic value) async {
    await _settingsBox.put(key, value);
  }

  bool get hasCompletedOnboarding =>
      getSetting(AppConstants.settingHasCompletedOnboarding, defaultValue: false);

  Future<void> completeOnboarding() =>
      setSetting(AppConstants.settingHasCompletedOnboarding, true);

  double get volume => getSetting(AppConstants.settingVolume, defaultValue: 1.0);
  Future<void> setVolume(double v) => setSetting(AppConstants.settingVolume, v);

  int? get lastTrackId => getSetting(AppConstants.settingLastTrackId);
  Future<void> setLastTrackId(int? id) => setSetting(AppConstants.settingLastTrackId, id);

  int get lastPosition => getSetting(AppConstants.settingLastPosition, defaultValue: 0);
  Future<void> setLastPosition(int ms) => setSetting(AppConstants.settingLastPosition, ms);

  List<int> get lastQueue => (getSetting(AppConstants.settingLastQueue) as List?)?.cast<int>() ?? [];
  Future<void> setLastQueue(List<int> ids) => setSetting(AppConstants.settingLastQueue, ids);

  bool get shuffleMode => getSetting(AppConstants.settingShuffleMode, defaultValue: false);
  Future<void> setShuffleMode(bool v) => setSetting(AppConstants.settingShuffleMode, v);

  int get repeatMode => getSetting(AppConstants.settingRepeatMode, defaultValue: 0);
  Future<void> setRepeatMode(int v) => setSetting(AppConstants.settingRepeatMode, v);

  List<String> get scannedFolders =>
      (getSetting(AppConstants.settingScannedFolders) as List?)?.cast<String>() ?? [];
  Future<void> setScannedFolders(List<String> folders) =>
      setSetting(AppConstants.settingScannedFolders, folders);

  String get themeMode => getSetting(AppConstants.settingThemeMode, defaultValue: 'system');
  Future<void> setThemeMode(String v) => setSetting(AppConstants.settingThemeMode, v);

  bool get showQueueSidebar => getSetting(AppConstants.settingShowQueueSidebar, defaultValue: true);
  Future<void> setShowQueueSidebar(bool v) => setSetting(AppConstants.settingShowQueueSidebar, v);

  bool get hideSidebarOnNowPlaying => getSetting(AppConstants.settingHideSidebarOnNowPlaying, defaultValue: false);
  Future<void> setHideSidebarOnNowPlaying(bool v) => setSetting(AppConstants.settingHideSidebarOnNowPlaying, v);

  int? get accentColorValue => getSetting(AppConstants.settingAccentColor);
  Future<void> setAccentColorValue(int? v) => setSetting(AppConstants.settingAccentColor, v);

  List<String> get recentSearches =>
      (getSetting(AppConstants.settingRecentSearches) as List?)?.cast<String>() ??
      [];

  Future<void> addRecentSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;
    final updated = List<String>.from(recentSearches)
      ..removeWhere((item) => item.toLowerCase() == trimmed.toLowerCase())
      ..insert(0, trimmed);
    if (updated.length > AppConstants.maxRecentSearches) {
      updated.removeRange(AppConstants.maxRecentSearches, updated.length);
    }
    await setSetting(AppConstants.settingRecentSearches, updated);
  }

  Future<void> clearRecentSearches() =>
      setSetting(AppConstants.settingRecentSearches, <String>[]);

  bool get equalizerEnabled =>
      getSetting(AppConstants.settingEqualizerEnabled, defaultValue: false);
  Future<void> setEqualizerEnabled(bool v) =>
      setSetting(AppConstants.settingEqualizerEnabled, v);

  String get equalizerPreset => getSetting(
    AppConstants.settingEqualizerPreset,
    defaultValue: 'Flat',
  );
  Future<void> setEqualizerPreset(String v) =>
      setSetting(AppConstants.settingEqualizerPreset, v);

  List<double> get equalizerGains {
    final raw = getSetting(AppConstants.settingEqualizerGains) as List?;
    if (raw == null) return [];
    return raw.map((value) => (value as num).toDouble()).toList();
  }

  Future<void> setEqualizerGains(List<double> gains) =>
      setSetting(AppConstants.settingEqualizerGains, gains);

  List<double> get equalizerFrequencies {
    final raw = getSetting(AppConstants.settingEqualizerFrequencies) as List?;
    if (raw == null) return [];
    return raw.map((value) => (value as num).toDouble()).toList();
  }

  Future<void> setEqualizerFrequencies(List<double> frequencies) =>
      setSetting(AppConstants.settingEqualizerFrequencies, frequencies);

  bool get gaplessEnabled =>
      getSetting(AppConstants.settingGaplessEnabled, defaultValue: true);
  Future<void> setGaplessEnabled(bool v) =>
      setSetting(AppConstants.settingGaplessEnabled, v);

  int get crossfadeSeconds => getSetting(
    AppConstants.settingCrossfadeSeconds,
    defaultValue: 0,
  );
  Future<void> setCrossfadeSeconds(int v) =>
      setSetting(AppConstants.settingCrossfadeSeconds, v);

  bool get replayGainEnabled => getSetting(
    AppConstants.settingReplayGainEnabled,
    defaultValue: false,
  );
  Future<void> setReplayGainEnabled(bool v) =>
      setSetting(AppConstants.settingReplayGainEnabled, v);

  double get playbackSpeed {
    final raw = getSetting(AppConstants.settingPlaybackSpeed, defaultValue: 1.0);
    return (raw as num).toDouble();
  }

  Future<void> setPlaybackSpeed(double v) =>
      setSetting(AppConstants.settingPlaybackSpeed, v);

  double get pitch {
    final raw = getSetting(AppConstants.settingPitch, defaultValue: 1.0);
    return (raw as num).toDouble();
  }

  Future<void> setPitch(double v) => setSetting(AppConstants.settingPitch, v);

  bool get skipSilence =>
      getSetting(AppConstants.settingSkipSilence, defaultValue: false);
  Future<void> setSkipSilence(bool v) =>
      setSetting(AppConstants.settingSkipSilence, v);

  // Songs
  List<Song> getAllSongs() => _songBox.values.toList();

  Song? getSong(int id) => _songBox.get(id);

  Future<void> saveSongs(List<Song> songs) async {
    for (final song in songs) {
      final existing = _songBox.get(song.id);
      if (existing != null) {
        song.playCount = existing.playCount;
        song.lastPlayed = existing.lastPlayed;
      }
      await _songBox.put(song.id, song);
    }
  }

  Future<void> removeSong(int id) async => _songBox.delete(id);

  Future<void> setSongDuration(int id, int durationMs) async {
    final song = _songBox.get(id);
    if (song != null && song.durationMs != durationMs) {
      song.durationMs = durationMs;
      await _songBox.put(id, song);
    }
  }

  Future<void> clearSongs() async => _songBox.clear();

  Future<void> incrementPlayCount(int songId) async {
    final song = _songBox.get(songId);
    if (song != null) {
      song.playCount++;
      song.lastPlayed = DateTime.now();
      await _songBox.put(songId, song);
    }
  }

  // Playlists
  List<Playlist> getAllPlaylists() => _playlistBox.values.toList();

  Playlist? getPlaylist(String id) => _playlistBox.get(id);

  Future<void> savePlaylist(Playlist playlist) async {
    playlist.dateModified = DateTime.now();
    await _playlistBox.put(playlist.id, playlist);
  }

  Future<void> deletePlaylist(String id) async => _playlistBox.delete(id);

  // Favorites
  Set<int> get favoriteIds => _favoritesBox.values.toSet();

  bool isFavorite(int songId) => _favoritesBox.containsKey(songId);

  Future<void> toggleFavorite(int songId) async {
    if (_favoritesBox.containsKey(songId)) {
      await _favoritesBox.delete(songId);
    } else {
      await _favoritesBox.put(songId, songId);
    }
  }

  List<Song> getFavoriteSongs() {
    final ids = favoriteIds;
    return _songBox.values.where((s) => ids.contains(s.id)).toList();
  }

  List<Song> getRecentlyPlayed({int limit = 50}) {
    final songs = _songBox.values
        .where((s) => s.lastPlayed != null)
        .toList()
      ..sort((a, b) => b.lastPlayed!.compareTo(a.lastPlayed!));
    return songs.take(limit).toList();
  }

  List<Song> getMostPlayed({int limit = 50}) {
    final songs = _songBox.values.where((s) => s.playCount > 0).toList()
      ..sort((a, b) => b.playCount.compareTo(a.playCount));
    return songs.take(limit).toList();
  }
}

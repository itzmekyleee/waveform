import 'package:hive/hive.dart';
import '../models/lyrics_model.dart';
import '../models/song_model.dart';
import '../models/playlist_model.dart';
import '../utils/constants.dart';
import '../utils/library_tools.dart';

class StorageService {
  late Box _settingsBox;
  late Box<Song> _songBox;
  late Box<Playlist> _playlistBox;
  late Box<int> _favoritesBox;
  late Box _lyricsBox;

  Future<void> init() async {
    _settingsBox = await Hive.openBox(AppConstants.settingsBox);
    _songBox = await Hive.openBox<Song>(AppConstants.songBox);
    _playlistBox = await Hive.openBox<Playlist>(AppConstants.playlistBox);
    _favoritesBox = await Hive.openBox<int>(AppConstants.favoritesBox);
    _lyricsBox = await Hive.openBox(AppConstants.lyricsBox);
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

  List<String> get excludedFolders =>
      (getSetting(AppConstants.settingExcludedFolders) as List?)
          ?.map((value) => value.toString())
          .toList() ??
      [];

  Future<void> setExcludedFolders(List<String> folders) =>
      setSetting(AppConstants.settingExcludedFolders, folders);

  List<String> get ignoredPaths =>
      (getSetting(AppConstants.settingIgnoredPaths) as List?)
          ?.map((value) => value.toString())
          .toList() ??
      [];

  Future<void> setIgnoredPaths(List<String> paths) =>
      setSetting(AppConstants.settingIgnoredPaths, paths);

  Map<String, Map<String, String>> get songMetadataOverrides {
    final raw = getSetting(AppConstants.settingMetadataOverrides);
    if (raw is! Map) return {};
    final result = <String, Map<String, String>>{};
    raw.forEach((key, value) {
      if (value is! Map) return;
      result[key.toString()] = {
        for (final entry in value.entries)
          entry.key.toString(): entry.value?.toString() ?? '',
      };
    });
    return result;
  }

  Future<void> setSongMetadataOverride(
    Song song, {
    required String title,
    required String artist,
    required String album,
    required String genre,
  }) async {
    final overrides = songMetadataOverrides;
    overrides[songOverrideKey(song)] = {
      'title': title,
      'artist': artist,
      'album': album,
      'genre': genre,
    };
    await setSetting(AppConstants.settingMetadataOverrides, overrides);
  }

  Future<void> removeSongMetadataOverride(Song song) async {
    final overrides = songMetadataOverrides;
    if (overrides.remove(songOverrideKey(song)) != null) {
      await setSetting(AppConstants.settingMetadataOverrides, overrides);
    }
  }

  // Lyrics
  LyricsCacheEntry? getLyricsEntry(String key) {
    return LyricsCacheEntry.fromMap(_lyricsBox.get(key));
  }

  Future<void> saveLyricsEntry(String key, LyricsCacheEntry entry) async {
    await _lyricsBox.put(key, entry.toMap());
  }

  Future<void> removeLyricsEntry(String key) async {
    await _lyricsBox.delete(key);
  }

  Future<void> setLyricsOffset(String key, int offsetMs) async {
    final entry = getLyricsEntry(key);
    if (entry == null) return;
    final clamped = offsetMs.clamp(
      -AppConstants.lyricsMaxOffsetMs,
      AppConstants.lyricsMaxOffsetMs,
    );
    await saveLyricsEntry(key, entry.copyWith(offsetMs: clamped));
  }

  int get lyricsCacheCount => _lyricsBox.length;

  Future<void> clearLyricsCache() => _lyricsBox.clear();

  double get lyricsFontSize {
    final raw = getSetting(
      AppConstants.settingLyricsFontSize,
      defaultValue: AppConstants.lyricsDefaultFontSize,
    );
    final value = raw is num
        ? raw.toDouble()
        : AppConstants.lyricsDefaultFontSize;
    return value
        .clamp(
          AppConstants.lyricsMinFontSize,
          AppConstants.lyricsMaxFontSize,
        )
        .toDouble();
  }

  Future<void> setLyricsFontSize(double size) {
    final clamped = size
        .clamp(
          AppConstants.lyricsMinFontSize,
          AppConstants.lyricsMaxFontSize,
        )
        .toDouble();
    return setSetting(AppConstants.settingLyricsFontSize, clamped);
  }

  /// Settings that are safe to carry across installs/devices. Transient queue
  /// and playback-position keys are intentionally left out.
  Map<String, dynamic> exportSettings() {
    final result = <String, dynamic>{};
    for (final entry in _settingsBox.toMap().entries) {
      final key = entry.key.toString();
      if (key == AppConstants.settingLastTrackId ||
          key == AppConstants.settingLastQueue ||
          key == AppConstants.settingLastPosition) {
        continue;
      }
      result[key] = _jsonSafeValue(entry.value);
    }
    return result;
  }

  dynamic _jsonSafeValue(dynamic value) {
    if (value == null || value is num || value is bool || value is String) {
      return value;
    }
    if (value is List) {
      return value.map(_jsonSafeValue).toList();
    }
    if (value is Map) {
      return {
        for (final entry in value.entries)
          entry.key.toString(): _jsonSafeValue(entry.value),
      };
    }
    return value.toString();
  }

  Future<void> importSettings(Map<String, dynamic> settings) async {
    for (final entry in settings.entries) {
      final key = entry.key;
      if (key == AppConstants.settingLastTrackId ||
          key == AppConstants.settingLastQueue ||
          key == AppConstants.settingLastPosition) {
        continue;
      }
      await _settingsBox.put(key, entry.value);
    }
  }

  // Songs
  List<Song> getAllSongs() => _songBox.values.toList();

  Song? getSong(int id) => _songBox.get(id);

  Song? getSongByPath(String filePath) {
    final normalized = normalizeLibraryPath(filePath);
    if (normalized.isEmpty) return null;
    for (final song in _songBox.values) {
      if (normalizeLibraryPath(song.filePath) == normalized) return song;
    }
    return null;
  }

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

  /// Replaces the stored library with [songs] while preserving play stats for
  /// tracks that were already known.
  Future<void> replaceSongs(List<Song> songs) async {
    final existing = _songBox.values.toList();
    final byId = {for (final song in existing) song.id: song};
    final byPath = <String, Song>{};
    for (final song in existing) {
      final path = normalizeLibraryPath(song.filePath);
      if (path.isNotEmpty) byPath.putIfAbsent(path, () => song);
    }
    final retainedIds = <int>{};
    for (final song in songs) {
      retainedIds.add(song.id);
      final old =
          byId[song.id] ??
          byPath[normalizeLibraryPath(song.filePath)];
      if (old != null) {
        song.playCount = old.playCount;
        song.lastPlayed = old.lastPlayed;
      }
      await _songBox.put(song.id, song);
    }
    final staleIds = existing
        .map((song) => song.id)
        .where((id) => !retainedIds.contains(id))
        .toList();
    for (final id in staleIds) {
      await _songBox.delete(id);
    }
  }

  Future<void> saveSong(Song song) async {
    await _songBox.put(song.id, song);
  }

  Future<void> removeSong(int id) async => _songBox.delete(id);

  Future<void> removeSongs(Iterable<int> ids) async {
    final idSet = ids.toSet();
    if (idSet.isEmpty) return;
    for (final id in idSet) {
      await _songBox.delete(id);
      if (_favoritesBox.containsKey(id)) {
        await _favoritesBox.delete(id);
      }
    }
    final playlists = getAllPlaylists();
    for (final playlist in playlists) {
      final before = playlist.songIds.length;
      playlist.songIds.removeWhere(idSet.contains);
      if (playlist.songIds.length != before) {
        playlist.dateModified = DateTime.now();
        await _playlistBox.put(playlist.id, playlist);
      }
    }
  }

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

  Future<void> replacePlaylists(List<Playlist> playlists) async {
    await _playlistBox.clear();
    for (final playlist in playlists) {
      await _playlistBox.put(playlist.id, playlist);
    }
  }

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

  Future<void> replaceFavorites(Iterable<int> songIds) async {
    await _favoritesBox.clear();
    for (final id in songIds) {
      await _favoritesBox.put(id, id);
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

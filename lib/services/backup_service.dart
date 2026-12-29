import 'dart:convert';
import 'dart:io';

import '../models/playlist_model.dart';
import '../models/song_model.dart';
import '../utils/library_tools.dart';
import 'storage_service.dart';

class BackupFormatException implements Exception {
  final String message;

  const BackupFormatException(this.message);

  @override
  String toString() => message;
}

class BackupSnapshot {
  final int version;
  final DateTime exportedAt;
  final List<Song> songs;
  final List<Playlist> playlists;
  final List<int> favorites;
  final Map<String, dynamic> settings;

  const BackupSnapshot({
    required this.version,
    required this.exportedAt,
    required this.songs,
    required this.playlists,
    required this.favorites,
    required this.settings,
  });

  int get totalItems => songs.length + playlists.length + favorites.length;
}

class BackupRestoreResult {
  final int songsUpdated;
  final int songsSkipped;
  final int playlistsRestored;
  final int favoritesRestored;

  const BackupRestoreResult({
    required this.songsUpdated,
    required this.songsSkipped,
    required this.playlistsRestored,
    required this.favoritesRestored,
  });
}

class BackupService {
  BackupService._();

  static const int currentVersion = 1;
  static const String formatName = 'waveform-backup';

  static Map<String, dynamic> _songToJson(Song song) => {
    'id': song.id,
    'title': song.title,
    'artist': song.artist,
    'album': song.album,
    'genre': song.genre,
    'durationMs': song.durationMs,
    'filePath': song.filePath,
    'contentUri': song.contentUri,
    'albumId': song.albumId,
    'dateAdded': song.dateAdded.toIso8601String(),
    'fileSize': song.fileSize,
    'playCount': song.playCount,
    'lastPlayed': song.lastPlayed?.toIso8601String(),
  };

  static Map<String, dynamic> _playlistToJson(Playlist playlist) => {
    'id': playlist.id,
    'name': playlist.name,
    'songIds': playlist.songIds,
    'dateCreated': playlist.dateCreated.toIso8601String(),
    'dateModified': playlist.dateModified.toIso8601String(),
  };

  static Map<String, dynamic> buildBackupMap(StorageService storage) {
    return {
      'format': formatName,
      'version': currentVersion,
      'exportedAt': DateTime.now().toIso8601String(),
      'songs': storage.getAllSongs().map(_songToJson).toList(),
      'playlists': storage.getAllPlaylists().map(_playlistToJson).toList(),
      'favorites': storage.favoriteIds.toList()..sort(),
      'settings': storage.exportSettings(),
    };
  }

  static String encodeBackup(StorageService storage) {
    return const JsonEncoder.withIndent('  ').convert(buildBackupMap(storage));
  }

  static Song _songFromJson(Map<String, dynamic> json) {
    final id = json['id'];
    if (id is! int) {
      throw const BackupFormatException('A song entry has an invalid id.');
    }
    return Song(
      id: id,
      title: json['title']?.toString() ?? '',
      artist: json['artist']?.toString() ?? '',
      album: json['album']?.toString() ?? '',
      genre: json['genre']?.toString() ?? '',
      durationMs: (json['durationMs'] as num?)?.toInt() ?? 0,
      filePath: json['filePath']?.toString() ?? '',
      contentUri: json['contentUri']?.toString(),
      albumId: (json['albumId'] as num?)?.toInt(),
      dateAdded:
          DateTime.tryParse(json['dateAdded']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0),
      fileSize: (json['fileSize'] as num?)?.toInt() ?? 0,
      playCount: (json['playCount'] as num?)?.toInt() ?? 0,
      lastPlayed: DateTime.tryParse(json['lastPlayed']?.toString() ?? ''),
    );
  }

  static BackupSnapshot parseBackup(String source) {
    dynamic decoded;
    try {
      decoded = jsonDecode(source);
    } catch (_) {
      throw const BackupFormatException(
        'That file is not valid JSON. Choose a Waveform backup file.',
      );
    }
    if (decoded is! Map) {
      throw const BackupFormatException(
        'That file does not contain a Waveform backup.',
      );
    }
    final map = Map<String, dynamic>.from(decoded);
    if (map['format'] != formatName) {
      throw const BackupFormatException(
        'That backup was not created by Waveform.',
      );
    }
    final version = (map['version'] as num?)?.toInt() ?? 0;
    if (version < 1 || version > currentVersion) {
      throw BackupFormatException(
        'Unsupported backup version ($version). Update Waveform and try again.',
      );
    }
    final exportedAt =
        DateTime.tryParse(map['exportedAt']?.toString() ?? '') ??
        DateTime.fromMillisecondsSinceEpoch(0);
    final songs = <Song>[];
    final rawSongs = map['songs'];
    if (rawSongs is List) {
      for (final item in rawSongs) {
        if (item is Map) {
          songs.add(_songFromJson(Map<String, dynamic>.from(item)));
        }
      }
    }
    final playlists = <Playlist>[];
    final rawPlaylists = map['playlists'];
    if (rawPlaylists is List) {
      for (final item in rawPlaylists) {
        if (item is! Map) continue;
        final playlistMap = Map<String, dynamic>.from(item);
        final id = playlistMap['id']?.toString() ?? '';
        final name = playlistMap['name']?.toString() ?? '';
        if (id.isEmpty || name.isEmpty) continue;
        final rawIds = playlistMap['songIds'];
        final songIds = <int>[
          if (rawIds is List)
            for (final value in rawIds)
              if (value is num) value.toInt(),
        ];
        playlists.add(
          Playlist(
            id: id,
            name: name,
            songIds: songIds,
            dateCreated: DateTime.tryParse(
              playlistMap['dateCreated']?.toString() ?? '',
            ),
            dateModified: DateTime.tryParse(
              playlistMap['dateModified']?.toString() ?? '',
            ),
          ),
        );
      }
    }
    final favorites = <int>[];
    final rawFavorites = map['favorites'];
    if (rawFavorites is List) {
      for (final value in rawFavorites) {
        if (value is num) favorites.add(value.toInt());
      }
    }
    final settings = <String, dynamic>{};
    final rawSettings = map['settings'];
    if (rawSettings is Map) {
      rawSettings.forEach((key, value) {
        settings[key.toString()] = value;
      });
    }
    return BackupSnapshot(
      version: version,
      exportedAt: exportedAt,
      songs: songs,
      playlists: playlists,
      favorites: favorites,
      settings: settings,
    );
  }

  static Song _mergeRestoredSong(Song existing, Song backup) {
    return existing.copyWith(
      title: backup.title,
      artist: backup.artist,
      album: backup.album,
      genre: backup.genre,
      durationMs: backup.durationMs > 0
          ? backup.durationMs
          : existing.durationMs,
      playCount: backup.playCount,
      lastPlayed: backup.lastPlayed,
      fileSize: backup.fileSize > 0 ? backup.fileSize : existing.fileSize,
      dateAdded: existing.dateAdded,
    );
  }

  static Future<BackupRestoreResult> restoreBackup(
    StorageService storage,
    BackupSnapshot snapshot,
  ) async {
    final existingSongs = storage.getAllSongs();
    final byId = {for (final song in existingSongs) song.id: song};
    final byPath = <String, Song>{
      for (final song in existingSongs)
        if (normalizeLibraryPath(song.filePath).isNotEmpty)
          normalizeLibraryPath(song.filePath): song,
    };
    final idMap = <int, int>{};
    var updatedSongs = 0;
    var skippedSongs = 0;

    for (final backupSong in snapshot.songs) {
      final existing =
          byId[backupSong.id] ??
          byPath[normalizeLibraryPath(backupSong.filePath)];
      if (existing == null) {
        skippedSongs++;
        continue;
      }
      final merged = _mergeRestoredSong(existing, backupSong);
      await storage.saveSong(merged);
      await storage.setSongMetadataOverride(
        merged,
        title: merged.title,
        artist: merged.artist,
        album: merged.album,
        genre: merged.genre,
      );
      idMap[backupSong.id] = existing.id;
      byId[existing.id] = merged;
      final pathKey = normalizeLibraryPath(existing.filePath);
      if (pathKey.isNotEmpty) byPath[pathKey] = merged;
      updatedSongs++;
    }

    int? mappedId(int oldId) {
      if (byId.containsKey(oldId) &&
          !snapshot.songs.any((song) => song.id == oldId)) {
        return oldId;
      }
      return idMap[oldId];
    }

    final restoredPlaylists = <Playlist>[];
    for (final playlist in snapshot.playlists) {
      final mappedIds = <int>[];
      for (final oldId in playlist.songIds) {
        final target = mappedId(oldId);
        if (target != null &&
            byId.containsKey(target) &&
            !mappedIds.contains(target)) {
          mappedIds.add(target);
        }
      }
      restoredPlaylists.add(
        Playlist(
          id: playlist.id,
          name: playlist.name,
          songIds: mappedIds,
          dateCreated: playlist.dateCreated,
          dateModified: playlist.dateModified,
        ),
      );
    }

    final restoredFavorites = <int>{};
    for (final oldId in snapshot.favorites) {
      final target = mappedId(oldId);
      if (target != null && byId.containsKey(target)) {
        restoredFavorites.add(target);
      }
    }

    await storage.importSettings(snapshot.settings);
    await storage.replacePlaylists(restoredPlaylists);
    await storage.replaceFavorites(restoredFavorites);

    return BackupRestoreResult(
      songsUpdated: updatedSongs,
      songsSkipped: skippedSongs,
      playlistsRestored: restoredPlaylists.length,
      favoritesRestored: restoredFavorites.length,
    );
  }

  static bool fileHasBackupExtension(String path) {
    final lower = path.toLowerCase();
    return lower.endsWith('.json') || lower.endsWith('.waveform');
  }

  static String defaultFileName() {
    final now = DateTime.now();
    String two(int value) => value.toString().padLeft(2, '0');
    return 'waveform-backup-${now.year}${two(now.month)}${two(now.day)}-'
        '${two(now.hour)}${two(now.minute)}.json';
  }

  static Future<String?> readPickedFileText(
    String path, {
    List<int>? bytes,
  }) async {
    if (bytes != null) return utf8.decode(bytes, allowMalformed: true);
    final file = File(path);
    if (!await file.exists()) return null;
    return file.readAsString();
  }
}

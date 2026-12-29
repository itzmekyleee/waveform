import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:waveform/models/playlist_model.dart';
import 'package:waveform/models/song_model.dart';
import 'package:waveform/services/backup_service.dart';
import 'package:waveform/services/storage_service.dart';
import 'package:waveform/utils/constants.dart';

Song _song({
  required int id,
  String title = 'Song',
  String artist = 'Artist',
  String filePath = '',
  int playCount = 0,
}) {
  return Song(
    id: id,
    title: title,
    artist: artist,
    album: 'Album',
    genre: 'Pop',
    durationMs: 120000,
    filePath: filePath,
    dateAdded: DateTime.fromMillisecondsSinceEpoch(1000),
    fileSize: 5000,
    playCount: playCount,
  );
}

void main() {
  group('parseBackup', () {
    test('rejects invalid JSON and non-Waveform files', () {
      expect(
        () => parseBackupForTest('not json'),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            contains('not valid JSON'),
          ),
        ),
      );
      expect(
        () => parseBackupForTest('{"format":"other"}'),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            contains('not created by Waveform'),
          ),
        ),
      );
      expect(
        () => parseBackupForTest('[]'),
        throwsA(isA<BackupFormatException>()),
      );
    });

    test('rejects unsupported versions and invalid song entries', () {
      expect(
        () => parseBackupForTest('{"format":"waveform-backup","version":99}'),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            contains('Unsupported backup version'),
          ),
        ),
      );
      expect(
        () => parseBackupForTest(
          '{"format":"waveform-backup","version":1,'
          '"songs":[{"title":"No id"}]}',
        ),
        throwsA(
          isA<BackupFormatException>().having(
            (e) => e.message,
            'message',
            contains('invalid id'),
          ),
        ),
      );
    });

    test('parses songs, playlists, favorites, and settings', () {
      const source = '''
{
  "format": "waveform-backup",
  "version": 1,
  "exportedAt": "2026-01-02T03:04:05.000",
  "songs": [
    {
      "id": 7,
      "title": "Track",
      "artist": "Artist",
      "album": "Album",
      "genre": "Rock",
      "durationMs": 1000,
      "filePath": "/music/track.mp3",
      "fileSize": 900,
      "playCount": 3
    }
  ],
  "playlists": [
    {
      "id": "p1",
      "name": "Mix",
      "songIds": [7, "bad", 8],
      "dateCreated": "2026-01-01T00:00:00.000"
    }
  ],
  "favorites": [7],
  "settings": {"theme_mode": "dark", "volume": 0.5}
}
''';
      final snapshot = parseBackupForTest(source);
      expect(snapshot.version, 1);
      expect(snapshot.songs, hasLength(1));
      expect(snapshot.songs.single.id, 7);
      expect(snapshot.playlists, hasLength(1));
      expect(snapshot.playlists.single.songIds, [7, 8]);
      expect(snapshot.favorites, [7]);
      expect(snapshot.settings['theme_mode'], 'dark');
      expect(snapshot.totalItems, 3);
    });

    test('recognizes backup extensions and file names', () {
      expect(BackupService.fileHasBackupExtension('a.json'), isTrue);
      expect(BackupService.fileHasBackupExtension('A.WAVEFORM'), isTrue);
      expect(BackupService.fileHasBackupExtension('a.m3u'), isFalse);
      expect(
        BackupService.defaultFileName(),
        matches(RegExp(r'^waveform-backup-\d{8}-\d{4}\.json$')),
      );
    });
  });

  group('backup export and restore', () {
    late Directory tempDir;
    late StorageService storage;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('waveform_backup_test');
      Hive.init(tempDir.path);
      if (!Hive.isAdapterRegistered(0)) {
        Hive.registerAdapter(SongAdapter());
      }
      if (!Hive.isAdapterRegistered(1)) {
        Hive.registerAdapter(PlaylistAdapter());
      }
      storage = StorageService();
      await storage.init();
    });

    tearDownAll(() async {
      await Hive.close();
      await tempDir.delete(recursive: true);
    });

    setUp(() async {
      await storage.clearSongs();
      await storage.replacePlaylists(const []);
      await storage.replaceFavorites(const []);
      await storage.setExcludedFolders(const []);
      await storage.setSetting(AppConstants.settingThemeMode, 'system');
      await storage.setLastTrackId(null);
      await storage.setLastQueue(const []);
      await storage.setLastPosition(0);
    });

    test(
      'exports, parses, and restores matching songs and playlists',
      () async {
        await storage.saveSong(
          _song(id: 1, title: 'One', filePath: '/music/one.mp3', playCount: 4),
        );
        await storage.saveSong(
          _song(id: 2, title: 'Two', filePath: '/music/two.mp3'),
        );
        await storage.savePlaylist(
          Playlist(id: 'mix', name: 'Mix', songIds: [1, 2]),
        );
        await storage.toggleFavorite(2);
        await storage.setSetting(AppConstants.settingThemeMode, 'dark');
        await storage.setExcludedFolders(['/music/private']);
        await storage.setLastTrackId(7);
        await storage.setLastQueue([1, 2]);

        final exported = BackupService.encodeBackup(storage);
        final snapshot = BackupService.parseBackup(exported);
        expect(snapshot.songs, hasLength(2));
        expect(
          snapshot.settings.containsKey(AppConstants.settingLastTrackId),
          isFalse,
        );
        expect(
          snapshot.settings.containsKey(AppConstants.settingLastQueue),
          isFalse,
        );
        expect(snapshot.settings[AppConstants.settingThemeMode], 'dark');
        expect(snapshot.favorites, [2]);

        // Change local state before restoring.
        await storage.saveSong(
          _song(id: 1, title: 'Changed', filePath: '/music/one.mp3'),
        );
        await storage.replacePlaylists(const []);
        await storage.replaceFavorites(const []);
        await storage.setSetting(AppConstants.settingThemeMode, 'light');
        await storage.setLastTrackId(42);

        final result = await BackupService.restoreBackup(storage, snapshot);
        expect(result.songsUpdated, 2);
        expect(result.songsSkipped, 0);
        expect(result.playlistsRestored, 1);
        expect(result.favoritesRestored, 1);

        expect(storage.getSong(1)!.title, 'One');
        expect(storage.getSong(1)!.playCount, 4);
        expect(storage.getAllPlaylists().single.songIds, [1, 2]);
        expect(storage.favoriteIds, {2});
        expect(storage.getSetting(AppConstants.settingThemeMode), 'dark');
        expect(storage.lastTrackId, 42);
        expect(storage.excludedFolders, ['/music/private']);
      },
    );

    test('remaps backup song ids by path and skips missing songs', () async {
      await storage.saveSong(
        _song(id: 10, title: 'Existing', filePath: '/music/existing.mp3'),
      );
      const backup = '''
{
  "format": "waveform-backup",
  "version": 1,
  "songs": [
    {
      "id": 99,
      "title": "Restored Title",
      "artist": "Restored Artist",
      "album": "Restored Album",
      "genre": "Jazz",
      "durationMs": 5000,
      "filePath": "/music//existing.mp3",
      "fileSize": 1234,
      "playCount": 9
    },
    {
      "id": 500,
      "title": "Missing",
      "filePath": "/music/missing.mp3"
    }
  ],
  "playlists": [{"id": "p", "name": "P", "songIds": [99, 500]}],
  "favorites": [99, 500],
  "settings": {}
}
''';
      final snapshot = BackupService.parseBackup(backup);
      final result = await BackupService.restoreBackup(storage, snapshot);
      expect(result.songsUpdated, 1);
      expect(result.songsSkipped, 1);
      expect(storage.getSong(10)!.title, 'Restored Title');
      expect(storage.getSong(10)!.playCount, 9);
      expect(storage.getAllPlaylists().single.songIds, [10]);
      expect(storage.favoriteIds, {10});
    });

    test(
      'restoreBackup preserves the existing id when it already matches',
      () async {
        await storage.saveSong(
          _song(id: 5, title: 'Old', filePath: '/music/a.mp3'),
        );
        const backup = '''
{
  "format": "waveform-backup",
  "version": 1,
  "songs": [
    {"id": 5, "title": "New", "filePath": "/music/a.mp3", "playCount": 2}
  ],
  "playlists": [{"id": "p", "name": "P", "songIds": [5]}],
  "favorites": [5],
  "settings": {}
}
''';
        final snapshot = BackupService.parseBackup(backup);
        await BackupService.restoreBackup(storage, snapshot);
        expect(storage.getSong(5)!.title, 'New');
        expect(storage.getAllPlaylists().single.songIds, [5]);
        expect(storage.favoriteIds, {5});
      },
    );
  });
}

// Keeps the test assertions above focused on the service API while allowing
// the test file to call the static parser directly.
BackupSnapshot parseBackupForTest(String source) =>
    BackupService.parseBackup(source);

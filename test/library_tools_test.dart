import 'package:flutter_test/flutter_test.dart';
import 'package:waveform/models/song_model.dart';
import 'package:waveform/utils/library_tools.dart';

Song _song({
  required int id,
  String title = 'Song',
  String artist = 'Artist',
  String album = 'Album',
  String filePath = '',
  String? contentUri,
  int fileSize = 1000,
  int durationMs = 60000,
  int dateAddedMs = 1000,
}) {
  return Song(
    id: id,
    title: title,
    artist: artist,
    album: album,
    genre: 'Pop',
    durationMs: durationMs,
    filePath: filePath,
    contentUri: contentUri,
    dateAdded: DateTime.fromMillisecondsSinceEpoch(dateAddedMs),
    fileSize: fileSize,
  );
}

void main() {
  group('path helpers', () {
    test('normalizeLibraryPath cleans slashes and whitespace', () {
      expect(
        normalizeLibraryPath('  /storage//Music/track.mp3/  '),
        '/storage/Music/track.mp3',
      );
      expect(normalizeLibraryPath(r'C:\Music\Track.mp3'), 'C:/Music/Track.mp3');
      expect(
        normalizeLibraryPath('content://media/external/audio/1'),
        'content://media/external/audio/1',
      );
      expect(normalizeLibraryPath('/'), '/');
      expect(normalizeLibraryPath('   '), '');
    });

    test('libraryFolderOf finds the parent folder', () {
      expect(
        libraryFolderOf('/storage/emulated/0/Music/a.mp3'),
        '/storage/emulated/0/Music',
      );
      expect(
        libraryFolderOf('/storage/emulated/0/Music/Sub/b.mp3'),
        '/storage/emulated/0/Music/Sub',
      );
      expect(libraryFolderOf('/a.mp3'), '');
      expect(libraryFolderOf('content://media/external/audio/1'), '');
    });

    test('isPathInFolders matches nested files but not sibling prefixes', () {
      const folders = ['/storage/Music', '/storage/Podcasts/'];
      expect(isPathInFolders('/storage/Music/a.mp3', folders), isTrue);
      expect(isPathInFolders('/storage/Music/Sub/b.mp3', folders), isTrue);
      expect(isPathInFolders('/storage/Music2/a.mp3', folders), isFalse);
      expect(isPathInFolders('/storage/Podcasts/a.mp3', folders), isTrue);
      expect(isPathInFolders('/storage/Movies/a.mp3', folders), isFalse);
      expect(isPathInFolders('/storage/Music/a.mp3', const []), isFalse);
    });

    test('isPathIgnored matches normalized paths', () {
      const ignored = [r'C:\Music\Track.mp3'];
      expect(isPathIgnored('C:/Music/Track.mp3', ignored), isTrue);
      expect(isPathIgnored('/Music/Track.mp3', ignored), isFalse);
      expect(isPathIgnored('', ignored), isFalse);
    });

    test('songOverrideKey prefers path, then content URI, then id', () {
      expect(
        songOverrideKey(_song(id: 1, filePath: '/music/a.mp3')),
        'path:/music/a.mp3',
      );
      expect(
        songOverrideKey(
          _song(id: 2, filePath: '', contentUri: 'content://media/2'),
        ),
        'uri:content://media/2',
      );
      expect(songOverrideKey(_song(id: 3, filePath: '')), 'id:3');
    });
  });

  group('findDuplicateSongs', () {
    test('groups normalized title and artist and picks the larger copy', () {
      final songs = [
        _song(
          id: 1,
          title: '  Hello   World ',
          artist: 'The Band',
          filePath: '/music/a.mp3',
          fileSize: 4000,
          dateAddedMs: 2000,
        ),
        _song(
          id: 2,
          title: 'hello world',
          artist: 'the band',
          filePath: '/music/b.mp3',
          fileSize: 8000,
          dateAddedMs: 3000,
        ),
        _song(
          id: 3,
          title: 'Hello World',
          artist: 'THE BAND',
          filePath: '/music/c.mp3',
          fileSize: 8000,
          dateAddedMs: 1000,
        ),
        _song(
          id: 4,
          title: 'Different',
          artist: 'The Band',
          filePath: '/music/d.mp3',
        ),
      ];

      final groups = findDuplicateSongs(songs);
      expect(groups, hasLength(1));
      expect(groups.single.songs.map((s) => s.id), [3, 2, 1]);
      expect(groups.single.keep.id, 3);
      expect(groups.single.removableCount, 2);
      expect(groups.single.key, 'meta:hello world|the band');
    });

    test('ignores the same file path listed more than once', () {
      final songs = [
        _song(id: 1, title: 'Track', filePath: '/music/a.mp3'),
        _song(id: 2, title: 'Track', filePath: '/music//a.mp3'),
      ];
      expect(findDuplicateSongs(songs), isEmpty);
    });

    test('falls back to size and duration when metadata is unknown', () {
      final songs = [
        _song(
          id: 1,
          title: 'Unknown Title',
          artist: 'Unknown Artist',
          filePath: '/music/a.mp3',
          fileSize: 5000,
          durationMs: 123000,
        ),
        _song(
          id: 2,
          title: '',
          artist: '',
          filePath: '/music/b.mp3',
          fileSize: 5000,
          durationMs: 123000,
        ),
        _song(
          id: 3,
          title: 'Unknown Title',
          artist: 'Unknown Artist',
          filePath: '/music/c.mp3',
          fileSize: 6000,
          durationMs: 123000,
        ),
      ];

      final groups = findDuplicateSongs(songs);
      expect(groups, hasLength(1));
      expect(groups.single.key, 'file:5000|123000');
      expect(groups.single.songs.map((s) => s.id), [1, 2]);
      expect(findDuplicateSongs(const []), isEmpty);
    });

    test('sorts duplicate groups by title then artist', () {
      final songs = [
        _song(id: 1, title: 'Zebra', artist: 'A', filePath: '/a.mp3'),
        _song(id: 2, title: 'Zebra', artist: 'A', filePath: '/b.mp3'),
        _song(id: 3, title: 'apple', artist: 'B', filePath: '/c.mp3'),
        _song(id: 4, title: 'Apple', artist: 'B', filePath: '/d.mp3'),
      ];
      final groups = findDuplicateSongs(songs);
      expect(groups.map((g) => g.keep.displayTitle), ['apple', 'Zebra']);
    });
  });
}

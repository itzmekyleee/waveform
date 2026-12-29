import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:waveform/models/song_model.dart';
import 'package:waveform/utils/m3u.dart';

Song _song({
  required int id,
  String title = 'Song',
  String artist = 'Artist',
  String filePath = '',
  String? contentUri,
  int durationMs = 245000,
}) {
  return Song(
    id: id,
    title: title,
    artist: artist,
    album: 'Album',
    genre: 'Pop',
    durationMs: durationMs,
    filePath: filePath,
    contentUri: contentUri,
    dateAdded: DateTime.fromMillisecondsSinceEpoch(0),
    fileSize: 1000,
  );
}

void main() {
  group('buildM3u', () {
    test('writes extended M3U entries in order', () {
      final songs = [
        _song(
          id: 1,
          title: 'First Song',
          artist: 'Artist One',
          filePath: '/music/first.mp3',
          durationMs: 245400,
        ),
        _song(
          id: 2,
          title: 'Second\nSong',
          artist: 'Artist Two',
          filePath: '',
          contentUri: 'content://media/external/audio/2',
          durationMs: 60000,
        ),
        _song(id: 3, title: 'No Path', filePath: ''),
      ];

      final result = buildM3u(songs);
      final lines = result.trim().split('\n');
      expect(lines, [
        '#EXTM3U',
        '#EXTINF:245,Artist One - First Song',
        '/music/first.mp3',
        '#EXTINF:60,Artist Two - Second Song',
        'content://media/external/audio/2',
      ]);
    });

    test('clamps non-positive and huge durations', () {
      final result = buildM3u([
        _song(id: 1, filePath: '/a.mp3', durationMs: -500),
        _song(id: 2, filePath: '/b.mp3', durationMs: 900000000),
      ]);
      expect(result, contains('#EXTINF:0,'));
      expect(result, contains('#EXTINF:86400,'));
    });
  });

  group('parseM3u', () {
    test('reads EXTINF metadata, comments, BOM, and file URIs', () {
      const source =
          '\uFEFF#EXTM3U\n'
          '# a comment\n'
          '#EXTINF:123,The Artist - The Title\n'
          '/music/track.mp3\n'
          '\n'
          '#EXTINF:45,Only Title\n'
          'file:///music/second%20song.mp3\n'
          '#EXTINF:10,Another - One\n'
          'content://media/external/audio/9\n';
      final entries = parseM3u(source);
      expect(entries, hasLength(3));
      expect(entries[0].path, '/music/track.mp3');
      expect(entries[0].title, 'The Title');
      expect(entries[0].artist, 'The Artist');
      expect(entries[0].durationSeconds, 123);
      expect(entries[1].path, '/music/second song.mp3');
      expect(entries[1].title, 'Only Title');
      expect(entries[1].artist, isNull);
      expect(entries[1].durationSeconds, 45);
      expect(entries[2].path, 'content://media/external/audio/9');
      expect(entries[2].title, 'One');
      expect(entries[2].artist, 'Another');
    });

    test('skips EXTINF extra attributes before duration', () {
      const source =
          '#EXTINF:-1 tvg-id="x" group-title="Test",Artist - Track\n'
          '/music/a.mp3\n';
      final entries = parseM3u(source);
      expect(entries, hasLength(1));
      // Non-numeric prefix yields a null duration but keeps title/artist.
      expect(entries.single.durationSeconds, isNull);
      expect(entries.single.artist, 'Artist');
      expect(entries.single.title, 'Track');
    });

    test('decodeM3uBytes handles UTF-8 and Latin-1 fallback', () {
      expect(decodeM3uBytes(utf8.encode('Café')), 'Café');
      expect(decodeM3uBytes([0x43, 0x61, 0x66, 0xE9]), 'Café');
    });

    test('sanitizeM3uFileName removes unsafe characters', () {
      expect(
        sanitizeM3uFileName('My: Playlist / Best?'),
        'My_ Playlist _ Best_',
      );
      expect(sanitizeM3uFileName('   '), 'playlist');
      expect(sanitizeM3uFileName('Road Trip'), 'Road Trip');
    });
  });

  group('resolveM3uEntries', () {
    final library = [
      _song(
        id: 1,
        title: 'Alpha',
        artist: 'Artist A',
        filePath: '/storage/Music/alpha.mp3',
        contentUri: 'content://media/external/audio/1',
      ),
      _song(
        id: 2,
        title: 'Beta',
        artist: 'Artist B',
        filePath: '/storage/Music/folder/beta.mp3',
      ),
      _song(
        id: 3,
        title: 'Gamma',
        artist: 'Artist C',
        filePath: '/storage/Music/dup.mp3',
      ),
      _song(
        id: 4,
        title: 'Delta',
        artist: 'Artist C',
        filePath: '/storage/Other/dup.mp3',
      ),
    ];

    test('resolves by path, content URI, unique basename, and title', () {
      final entries = parseM3u(
        '#EXTM3U\n'
        '/storage/Music/alpha.mp3\n'
        'content://media/external/audio/1\n'
        '/somewhere/else/beta.mp3\n'
        '/storage/Music/dup.mp3\n'
        '#EXTINF:10,Artist C - Delta\n'
        'unknown.mp3\n'
        '/nowhere/missing.mp3\n',
      );
      final resolution = resolveM3uEntries(entries, library);
      expect(resolution.totalEntries, 6);
      expect(resolution.unmatchedEntries, 1);
      expect(resolution.matchedSongs.map((s) => s.id), [1, 2, 3, 4]);
      expect(resolution.matchedEntries, 5);
    });

    test('prefers exact path over other matches and handles no match', () {
      final entries = parseM3u(
        '/storage/Music/dup.mp3\n'
        '#EXTINF:0,Nobody - Missing\n'
        '/nowhere/missing.mp3\n',
      );
      final resolution = resolveM3uEntries(entries, library);
      expect(resolution.matchedSongs.map((s) => s.id), [3]);
      expect(resolution.unmatchedEntries, 1);
      expect(resolution.hasMatches, isTrue);
    });

    test('dedupes repeated matches while counting entries', () {
      final entries = parseM3u(
        '/storage/Music/alpha.mp3\n'
        'content://media/external/audio/1\n',
      );
      final resolution = resolveM3uEntries(entries, library);
      expect(resolution.totalEntries, 2);
      expect(resolution.unmatchedEntries, 0);
      expect(resolution.matchedSongs.map((s) => s.id), [1]);
    });

    test('handles empty entries', () {
      final resolution = resolveM3uEntries(const [], library);
      expect(resolution.hasMatches, isFalse);
      expect(resolution.matchedEntries, 0);
      expect(matchedPercent(0, 0), 0);
      expect(matchedPercent(1, 3), 33);
      expect(matchedPercent(3, 3), 100);
    });
  });
}

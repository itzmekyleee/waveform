import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:waveform/models/lyrics_model.dart';
import 'package:waveform/models/playlist_model.dart';
import 'package:waveform/models/song_model.dart';
import 'package:waveform/services/lyrics_service.dart';
import 'package:waveform/services/storage_service.dart';
import 'package:waveform/utils/lrc_parser.dart';

Song _song({
  int id = 1,
  String title = 'Track',
  String artist = 'Artist',
  String path = '/tmp/waveform-no-such-track.mp3',
}) {
  return Song(
    id: id,
    title: title,
    artist: artist,
    album: 'Album',
    genre: 'Test',
    durationMs: 180000,
    filePath: path,
    dateAdded: DateTime(2024),
    fileSize: 1024,
  );
}

void main() {
  group('LRC parsing', () {
    test(
      'parses multi-timestamp lines, metadata, offset and enhanced tags',
      () {
        final doc = parseLyricsText('''
[ti:Test]
[ar:Artist]
[offset:500]
[00:01.00][00:05.50]Hello <00:01.50>world
[00:03.2]Second
[00:03.20]Second
[00:05.50]Hello world
''');

        expect(doc.embeddedOffsetMs, 500);
        expect(doc.lines, hasLength(3));
        expect(doc.lines.map((l) => l.text), [
          'Hello world',
          'Second',
          'Hello world',
        ]);
        expect(doc.lines[0].time, const Duration(milliseconds: 1000));
        expect(doc.lines[1].time, const Duration(milliseconds: 3200));
        expect(doc.lines[2].time, const Duration(milliseconds: 5500));

        // Positive embedded offset shifts lyrics earlier; positive user offset
        // delays them.
        expect(
          doc.effectiveTime(doc.lines[0]),
          const Duration(milliseconds: 500),
        );
        expect(
          doc.effectiveTime(doc.lines[0], userOffsetMs: 200),
          const Duration(milliseconds: 700),
        );
        expect(
          doc.effectiveTime(doc.lines[0], userOffsetMs: -2000),
          Duration.zero,
        );

        expect(doc.activeLineIndex(const Duration(milliseconds: 400)), -1);
        expect(doc.activeLineIndex(const Duration(milliseconds: 500)), 0);
        expect(doc.activeLineIndex(const Duration(milliseconds: 3000)), 1);
        expect(doc.activeLineIndex(const Duration(milliseconds: 5100)), 2);
        expect(
          doc.activeLineIndex(
            const Duration(milliseconds: 3000),
            userOffsetMs: 500,
          ),
          0,
        );
      },
    );

    test('falls back to plain lyrics and keeps stanza breaks', () {
      final doc = parseLyricsText(
        '[ar:Someone]\r\nFirst line\r\n\r\nSecond stanza\r\nThird line',
      );

      expect(doc.hasSyncedLines, isFalse);
      expect(doc.hasPlainLyrics, isTrue);
      expect(doc.plainText, 'First line\n\nSecond stanza\nThird line');
    });

    test('instrumental documents are non-empty', () {
      final doc = parseLyricsText('', instrumental: true);
      expect(doc.instrumental, isTrue);
      expect(doc.isEmpty, isFalse);
    });

    test('decodes UTF-8 BOM, UTF-16 BOMs, and Latin-1 fallback', () {
      final utf8Bom = <int>[0xEF, 0xBB, 0xBF, ...utf8.encode('Café')];
      expect(decodeLyricsBytes(utf8Bom), 'Café');

      const text = 'Hello';
      final utf16Le = <int>[
        0xFF,
        0xFE,
        for (final unit in text.codeUnits) ...[unit & 0xFF, unit >> 8],
      ];
      expect(decodeLyricsBytes(utf16Le), text);

      final utf16Be = <int>[
        0xFE,
        0xFF,
        for (final unit in text.codeUnits) ...[unit >> 8, unit & 0xFF],
      ];
      expect(decodeLyricsBytes(utf16Be), text);

      expect(decodeLyricsBytes([0xE9]), 'é');
    });
  });

  group('LyricsService', () {
    late Directory tempDir;
    late Directory filesDir;
    late StorageService storage;

    setUpAll(() async {
      tempDir = await Directory.systemTemp.createTemp('waveform_lyrics_test');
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
      await storage.clearLyricsCache();
      await storage.setLyricsFontSize(15);
      filesDir = await tempDir.createTemp('lyrics_files');
    });

    test(
      'retries transient failures, caches, and then serves offline',
      () async {
        var calls = 0;
        final service = LyricsService(
          storage,
          maxAttempts: 3,
          retryDelay: Duration.zero,
          fetcher: (song) async {
            calls++;
            if (calls < 3) {
              return LyricsFetchResult.failed(message: 'busy');
            }
            return LyricsFetchResult.found(
              raw: '[00:01.00]First\n[00:02.00]Second',
            );
          },
        );
        final song = _song(path: '${filesDir.path}/retry.mp3');

        final first = await service.load(song);
        expect(first.status, LyricsLoadStatus.loaded);
        expect(first.attempts, 3);
        expect(first.fromCache, isFalse);
        expect(calls, 3);
        expect(storage.lyricsCacheCount, 1);

        final second = await service.load(song);
        expect(second.status, LyricsLoadStatus.loaded);
        expect(second.fromCache, isTrue);
        expect(second.document!.lines, hasLength(2));
        expect(calls, 3);
      },
    );

    test(
      'stops retrying after maxAttempts and does not retry notFound',
      () async {
        var calls = 0;
        final failing = LyricsService(
          storage,
          maxAttempts: 2,
          retryDelay: Duration.zero,
          fetcher: (song) async {
            calls++;
            return LyricsFetchResult.failed(message: 'offline');
          },
        );
        final failed = await failing.load(
          _song(path: '${filesDir.path}/a.mp3'),
        );
        expect(failed.status, LyricsLoadStatus.failed);
        expect(failed.attempts, 2);
        expect(calls, 2);

        calls = 0;
        final missing = LyricsService(
          storage,
          maxAttempts: 3,
          retryDelay: Duration.zero,
          fetcher: (song) async {
            calls++;
            return LyricsFetchResult.notFound();
          },
        );
        final notFound = await missing.load(
          _song(path: '${filesDir.path}/b.mp3'),
        );
        expect(notFound.status, LyricsLoadStatus.notFound);
        expect(calls, 1);
      },
    );

    test('sidecar .lrc beats cache and network', () async {
      final audioPath = '${filesDir.path}/track.mp3';
      final song = _song(path: audioPath);
      await File(
        '${filesDir.path}/track.lrc',
      ).writeAsString('[00:01.00]Local sidecar');

      var calls = 0;
      final service = LyricsService(
        storage,
        retryDelay: Duration.zero,
        fetcher: (song) async {
          calls++;
          return LyricsFetchResult.found(raw: '[00:01.00]Network');
        },
      );

      final first = await service.load(song);
      expect(first.document!.lines.single.text, 'Local sidecar');
      expect(first.entry!.source, LyricsSource.sidecar);
      expect(calls, 0);

      // Seed a network cache entry; the sidecar still takes priority.
      await storage.saveLyricsEntry(
        service.keyFor(song),
        LyricsCacheEntry(
          raw: '[00:01.00]Cached network',
          source: LyricsSource.network,
          offsetMs: 500,
          instrumental: false,
          updatedAt: DateTime(2024),
        ),
      );
      final second = await service.load(song);
      expect(second.document!.lines.single.text, 'Local sidecar');
      expect(second.entry!.source, LyricsSource.sidecar);
      expect(second.entry!.offsetMs, 500);
      expect(calls, 0);
    });

    test('imported .lrc beats sidecar and resets offset', () async {
      final audioPath = '${filesDir.path}/imported.mp3';
      final song = _song(path: audioPath);
      await File(
        '${filesDir.path}/imported.lrc',
      ).writeAsString('[00:01.00]Sidecar');
      final service = LyricsService(
        storage,
        retryDelay: Duration.zero,
        fetcher: (song) async => LyricsFetchResult.notFound(),
      );

      await service.load(song);
      await service.setOffset(song, 800);
      expect(service.getCachedEntry(song)!.offsetMs, 800);

      final bytes = <int>[
        0xFF,
        0xFE,
        for (final unit in '[00:02.00]Imported'.codeUnits) ...[
          unit & 0xFF,
          unit >> 8,
        ],
      ];
      final imported = await service.importLrcBytes(song, bytes);
      expect(imported.document!.lines.single.text, 'Imported');
      expect(imported.entry!.source, LyricsSource.imported);
      expect(imported.entry!.offsetMs, 0);

      final loaded = await service.load(song);
      expect(loaded.fromCache, isTrue);
      expect(loaded.document!.lines.single.text, 'Imported');
      expect(loaded.entry!.source, LyricsSource.imported);
    });

    test('rejects empty imported lyrics', () async {
      final service = LyricsService(
        storage,
        retryDelay: Duration.zero,
        fetcher: (song) async => LyricsFetchResult.notFound(),
      );
      expect(
        () => service.importLrcText(_song(id: 9), '   \n  '),
        throwsA(isA<LyricsFormatException>()),
      );
    });

    test('forceOnline bypasses cache while preserving song offset', () async {
      var calls = 0;
      final service = LyricsService(
        storage,
        retryDelay: Duration.zero,
        fetcher: (song) async {
          calls++;
          return LyricsFetchResult.found(raw: '[00:01.00]Version $calls');
        },
      );
      final song = _song(path: '${filesDir.path}/force.mp3');

      final initial = await service.load(song);
      expect(initial.entry!.source, LyricsSource.network);
      await service.setOffset(song, 1200);

      final refreshed = await service.load(song, forceOnline: true);
      expect(calls, 2);
      expect(refreshed.document!.lines.single.text, 'Version 2');
      expect(refreshed.entry!.offsetMs, 1200);
      expect(refreshed.fromCache, isFalse);
    });

    test('clamps offsets and font size', () async {
      final service = LyricsService(
        storage,
        retryDelay: Duration.zero,
        fetcher: (song) async => LyricsFetchResult.notFound(),
      );
      final song = _song(path: '${filesDir.path}/clamp.mp3');
      await service.importLrcText(song, '[00:01.00]Line');

      await service.setOffset(song, 999999);
      expect(service.getCachedEntry(song)!.offsetMs, 10000);

      await service.setOffset(song, -999999);
      expect(service.getCachedEntry(song)!.offsetMs, -10000);

      await service.setFontSize(100);
      expect(storage.lyricsFontSize, 28);
      await service.setFontSize(1);
      expect(storage.lyricsFontSize, 12);
    });
  });
}

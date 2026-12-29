import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';
import 'package:waveform/models/song_model.dart';
import 'package:waveform/providers/library_provider.dart';
import 'package:waveform/providers/player_provider.dart';
import 'package:waveform/providers/playlist_provider.dart';
import 'package:waveform/services/audio_handler.dart';
import 'package:waveform/services/scanner_service.dart';
import 'package:waveform/services/storage_service.dart';
import 'package:waveform/widgets/mini_player.dart';
import 'package:waveform/widgets/now_playing_view.dart';

Song _song(int id) => Song(
  id: id,
  title: 'Track $id',
  artist: 'Artist $id',
  album: 'Album $id',
  genre: 'Test',
  durationMs: 240000,
  filePath: '/tmp/track$id.mp3',
  dateAdded: DateTime(2024),
  fileSize: 1024,
);

void main() {
  late Directory hiveDir;
  late StorageService storage;
  late WaveformAudioHandler handler;
  late PlayerProvider player;
  late PlaylistProvider playlist;
  late ScannerService scanner;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('waveform_a11y_test');
    Hive.init(hiveDir.path);
    storage = StorageService();
    await storage.init();
    handler = WaveformAudioHandler(storage);
    player = PlayerProvider(handler, storage);
    playlist = PlaylistProvider(storage);
    scanner = ScannerService();
  });

  tearDownAll(() async {
    player.dispose();
    playlist.dispose();
    await Hive.close();
    await hiveDir.delete(recursive: true);
  });

  Widget wrap(Widget child) {
    return MultiProvider(
      providers: [
        Provider<StorageService>.value(value: storage),
        Provider<WaveformAudioHandler>.value(value: handler),
        Provider<ScannerService>.value(value: scanner),
        ChangeNotifierProvider<PlayerProvider>.value(value: player),
        ChangeNotifierProvider<LibraryProvider>(
          create: (_) => LibraryProvider(scanner, storage),
        ),
        ChangeNotifierProvider<PlaylistProvider>.value(value: playlist),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    );
  }

  testWidgets('MiniPlayer exposes labels and activates its controls', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    var opened = 0;
    var toggled = 0;

    await tester.pumpWidget(
      wrap(
        MiniPlayer(
          title: 'Song',
          artist: 'Artist',
          isPlaying: false,
          onTap: () => opened++,
          onPlayPause: () => toggled++,
        ),
      ),
    );
    await tester.pump();

    expect(
      find.bySemanticsLabel('Open now playing: Song by Artist'),
      findsOneWidget,
    );
    expect(find.bySemanticsLabel('Playback progress'), findsOneWidget);
    expect(find.byTooltip('Play'), findsOneWidget);

    await tester.tap(find.text('Song'));
    expect(opened, 1);

    await tester.tap(find.byTooltip('Play'));
    expect(toggled, 1);
    await tester.pump(const Duration(seconds: 4));
    semantics.dispose();
  });

  testWidgets('NowPlayingView labels every control and triggers callbacks', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final semantics = tester.ensureSemantics();
    var lyrics = 0;
    var queue = 0;

    await tester.pumpWidget(
      wrap(
        SizedBox(
          width: 390,
          height: 844,
          child: NowPlayingView(
            player: player,
            song: _song(1),
            active: false,
            onShowLyrics: () => lyrics++,
            onToggleQueue: () => queue++,
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);

    const labels = [
      'Shuffle',
      'Previous track',
      'Play',
      'Next track',
      'Add to favorites',
      'Sleep timer',
      'Mute',
      'Lyrics',
      'Up next queue',
      'Repeat',
    ];
    for (final label in labels) {
      expect(
        find.bySemanticsLabel(label),
        findsOneWidget,
        reason: 'missing semantic label "$label"',
      );
    }

    await tester.tap(find.bySemanticsLabel('Lyrics'));
    expect(lyrics, 1);
    await tester.tap(find.bySemanticsLabel('Up next queue'));
    expect(queue, 1);
    semantics.dispose();
  });
}

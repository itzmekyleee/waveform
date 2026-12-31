import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:provider/provider.dart';
import 'package:waveform/models/song_model.dart';
import 'package:waveform/providers/color_provider.dart';
import 'package:waveform/providers/player_provider.dart';
import 'package:waveform/providers/playlist_provider.dart';
import 'package:waveform/screens/now_playing_screen.dart';
import 'package:waveform/services/audio_handler.dart';
import 'package:waveform/services/scanner_service.dart';
import 'package:waveform/services/storage_service.dart';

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

class _TestStorage extends StorageService {
  @override
  Future<void> toggleFavorite(int songId) async {}
}

class _ControlledHandler extends WaveformAudioHandler {
  _ControlledHandler(super.storage);

  final completers = <Completer<void>>[];

  @override
  Future<void> setShuffleModeEnabled(bool enabled) {
    final completer = Completer<void>();
    completers.add(completer);
    return completer.future;
  }

  @override
  Future<void> setRepeatMode(AudioServiceRepeatMode repeatMode) {
    final completer = Completer<void>();
    completers.add(completer);
    return completer.future;
  }
}

class _TestPlayer extends PlayerProvider {
  _TestPlayer(super.handler, super.storage);

  final song = _song(1);
  bool _playing = false;

  @override
  Song? get currentSong => song;

  @override
  List<Song> get queue => [song];

  @override
  bool get isPlaying => _playing;

  @override
  Future<void> togglePlayPause() async {
    _playing = !_playing;
    notifyListeners();
  }
}

void main() {
  late Directory hiveDir;
  late _TestStorage storage;
  late _ControlledHandler handler;
  late _TestPlayer player;
  late PlaylistProvider playlist;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('waveform_controls_test');
    Hive.init(hiveDir.path);
    storage = _TestStorage();
    await storage.init();
    handler = _ControlledHandler(storage);
    playlist = PlaylistProvider(storage);
  });

  tearDownAll(() async {
    playlist.dispose();
    await Hive.close();
    await hiveDir.delete(recursive: true);
  });

  Future<void> pumpNowPlaying(WidgetTester tester) async {
    player = _TestPlayer(handler, storage);
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    addTearDown(player.dispose);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ChangeNotifierProvider<PlaylistProvider>.value(value: playlist),
          ChangeNotifierProvider<ColorProvider>(create: (_) => ColorProvider()),
          Provider<ScannerService>.value(value: ScannerService()),
        ],
        child: MaterialApp(key: UniqueKey(), home: const NowPlayingScreen()),
      ),
    );
    await tester.pump(const Duration(milliseconds: 50));
  }

  testWidgets('shuffle and repeat icons update before audio state finishes', (
    tester,
  ) async {
    await pumpNowPlaying(tester);

    expect(find.byKey(const ValueKey('shuffle_false')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('shuffle_false')));
    await tester.pump();
    expect(player.isShuffle, isTrue);
    expect(find.byKey(const ValueKey('shuffle_true')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.byKey(const ValueKey('repeat_0')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('repeat_0')));
    await tester.pump();
    expect(player.repeatMode, AudioRepeatMode.one);
    expect(find.byKey(const ValueKey('repeat_1')), findsOneWidget);

    for (final completer in handler.completers) {
      if (!completer.isCompleted) completer.complete();
    }
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const ValueKey('repeat_1')));
    await tester.pump();
    expect(player.repeatMode, AudioRepeatMode.all);
    expect(find.byKey(const ValueKey('repeat_2')), findsOneWidget);

    for (final completer in handler.completers) {
      if (!completer.isCompleted) completer.complete();
    }
    await tester.pump(const Duration(milliseconds: 300));

    await tester.tap(find.byKey(const ValueKey('repeat_2')));
    await tester.pump();
    expect(player.repeatMode, AudioRepeatMode.off);
    expect(find.byKey(const ValueKey('repeat_0')), findsOneWidget);

    for (final completer in handler.completers) {
      if (!completer.isCompleted) completer.complete();
    }
    await tester.pump(const Duration(milliseconds: 300));
  });

  testWidgets('mute icon toggles immediately', (tester) async {
    await pumpNowPlaying(tester);

    expect(find.byKey(const ValueKey('mute_false')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('mute_false')));
    await tester.pump();
    expect(player.isMuted, isTrue);
    expect(find.byKey(const ValueKey('mute_true')), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey('mute_true')));
    await tester.pump();
    expect(player.isMuted, isFalse);
    expect(find.byKey(const ValueKey('mute_false')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 1500));
  });

  testWidgets('play/pause icon follows playback state', (tester) async {
    await pumpNowPlaying(tester);

    expect(find.byIcon(PhosphorIconsBold.play), findsOneWidget);
    await tester.tap(find.byIcon(PhosphorIconsBold.play));
    await tester.pump();
    expect(player.isPlaying, isTrue);
    expect(find.byIcon(PhosphorIconsBold.pause), findsOneWidget);

    await tester.tap(find.byIcon(PhosphorIconsBold.pause));
    await tester.pump();
    expect(player.isPlaying, isFalse);
    expect(find.byIcon(PhosphorIconsBold.play), findsOneWidget);
  });

  testWidgets('favorite heart updates when toggled', (tester) async {
    await pumpNowPlaying(tester);
    final filledHeart = find.byWidgetPredicate(
      (w) => w is Icon && w.icon == PhosphorIconsFill.heart && w.size == 24,
    );

    expect(find.byIcon(PhosphorIconsRegular.heart), findsOneWidget);
    await tester.tap(find.byIcon(PhosphorIconsRegular.heart));
    await tester.pump();
    expect(playlist.isFavorite(player.song.id), isTrue);
    expect(filledHeart, findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(filledHeart);
    await tester.pump();
    expect(playlist.isFavorite(player.song.id), isFalse);
    expect(find.byIcon(PhosphorIconsRegular.heart), findsOneWidget);
  });

  testWidgets('sleep timer icon tracks active timer', (tester) async {
    await pumpNowPlaying(tester);

    expect(find.byKey(const ValueKey('timer_false')), findsOneWidget);
    player.startSleepTimer(60);
    await tester.pump();
    expect(find.byKey(const ValueKey('timer_true')), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 300));

    player.cancelSleepTimer();
    await tester.pump();
    expect(find.byKey(const ValueKey('timer_false')), findsOneWidget);
  });
}

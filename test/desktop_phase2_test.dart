import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'package:provider/provider.dart';
import 'package:waveform/models/lyrics_model.dart';
import 'package:waveform/models/song_model.dart';
import 'package:waveform/providers/color_provider.dart';
import 'package:waveform/providers/library_provider.dart';
import 'package:waveform/providers/player_provider.dart';
import 'package:waveform/providers/playlist_provider.dart';
import 'package:waveform/screens/home_screen.dart';
import 'package:waveform/services/audio_handler.dart';
import 'package:waveform/services/scanner_service.dart';
import 'package:waveform/services/storage_service.dart';
import 'package:waveform/theme/app_theme.dart';
import 'package:waveform/utils/library_tools.dart';
import 'package:waveform/widgets/desktop_player_bar.dart';
import 'package:waveform/widgets/desktop_shell.dart';
import 'package:waveform/widgets/lyrics_view.dart';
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

class _DesktopTestStorage extends StorageService {
  bool _showQueue = true;

  @override
  bool get showQueueSidebar => _showQueue;

  @override
  Future<void> setShowQueueSidebar(bool v) async {
    _showQueue = v;
  }
}

class _DesktopTestPlayer extends PlayerProvider {
  _DesktopTestPlayer(super.handler, super.storage);

  Song? _song;
  List<Song> _queue = const [];
  int _index = -1;
  bool _playing = false;
  Duration _position = const Duration(seconds: 30);
  final Duration _duration = const Duration(minutes: 4);

  void setTrack(Song? song, {List<Song>? queue, int index = 0}) {
    _song = song;
    _queue = queue ?? (song == null ? const [] : [song]);
    _index = song == null ? -1 : index;
    notifyListeners();
  }

  @override
  Song? get currentSong => _song;

  @override
  List<Song> get queue => _queue;

  @override
  int get currentIndex => _index;

  @override
  bool get hasCurrentSong => _song != null;

  @override
  bool get isPlaying => _playing;

  @override
  Duration get position => _position;

  @override
  Duration get duration => _duration;

  @override
  Future<void> togglePlayPause() async {
    _playing = !_playing;
    notifyListeners();
  }

  @override
  Future<void> skipToNext() async {
    if (_queue.isEmpty) return;
    _index = (_index + 1) % _queue.length;
    _song = _queue[_index];
    notifyListeners();
  }

  @override
  Future<void> skipToPrevious() async {
    if (_queue.isEmpty) return;
    _index = (_index - 1 + _queue.length) % _queue.length;
    _song = _queue[_index];
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async {
    _position = position;
    notifyListeners();
  }

  @override
  Future<void> playAtQueueIndex(int index) async {
    if (index < 0 || index >= _queue.length) return;
    _index = index;
    _song = _queue[index];
    notifyListeners();
  }
}

void main() {
  late Directory hiveDir;
  late _DesktopTestStorage storage;
  late WaveformAudioHandler handler;
  late PlaylistProvider playlist;
  late ScannerService scanner;
  late List<Song> songs;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('waveform_desktop_p2_test');
    Hive.init(hiveDir.path);
    storage = _DesktopTestStorage();
    await storage.init();
    handler = WaveformAudioHandler(storage);
    playlist = PlaylistProvider(storage);
    scanner = ScannerService();
    songs = List.generate(4, (i) => _song(i + 1));
    for (final song in songs) {
      await storage.saveLyricsEntry(
        songOverrideKey(song),
        LyricsCacheEntry(
          raw: '[00:00.00]La la line ${song.id}',
          source: LyricsSource.imported,
          offsetMs: 0,
          instrumental: false,
          updatedAt: DateTime(2024),
        ),
      );
    }
  });

  tearDownAll(() async {
    playlist.dispose();
    await Hive.close();
    await hiveDir.delete(recursive: true);
  });

  Future<_DesktopTestPlayer> pumpDesktopHome(
    WidgetTester tester,
    Size size, {
    bool withTrack = true,
    List<Song>? queue,
    bool showQueue = true,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    storage.setShowQueueSidebar(showQueue);

    final player = _DesktopTestPlayer(handler, storage);
    addTearDown(player.dispose);
    if (withTrack) {
      final activeQueue = queue ?? songs.take(3).toList();
      player.setTrack(activeQueue.first, queue: activeQueue);
    }

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<StorageService>.value(value: storage),
          Provider<WaveformAudioHandler>.value(value: handler),
          Provider<ScannerService>.value(value: scanner),
          ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ChangeNotifierProvider<PlaylistProvider>.value(value: playlist),
          ChangeNotifierProvider<LibraryProvider>(
            create: (_) => LibraryProvider(scanner, storage),
          ),
          ChangeNotifierProvider<ColorProvider>(create: (_) => ColorProvider()),
        ],
        child: MaterialApp(
          key: UniqueKey(),
          theme: AppTheme.darkTheme,
          home: const HomeScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 80));
    return player;
  }

  Future<void> pumpTransition(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    await tester.pump(const Duration(milliseconds: 80));
  }

  group('Desktop player bar', () {
    testWidgets('persists across tabs and opens in-shell Now Playing', (
      tester,
    ) async {
      final player = await pumpDesktopHome(tester, const Size(1024, 768));

      final playerBar = find.byKey(const ValueKey('desktop_player_bar'));
      expect(playerBar, findsOneWidget);
      expect(find.byType(DesktopPlayerBar), findsOneWidget);
      expect(
        find.descendant(of: playerBar, matching: find.text('Track 1')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: playerBar, matching: find.text('Artist 1')),
        findsOneWidget,
      );

      await tester.tap(find.byKey(const ValueKey('desktop_player_play_pause')));
      await tester.pump();
      expect(player.isPlaying, isTrue);

      await tester.tap(find.byKey(const ValueKey('desktop_nav_albums')));
      await tester.pump(const Duration(milliseconds: 400));
      expect(find.byKey(const ValueKey('desktop_player_bar')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('desktop_player_open')));
      await pumpTransition(tester);

      expect(find.byKey(const ValueKey('desktop_player_bar')), findsNothing);
      expect(find.byType(NowPlayingView), findsOneWidget);
      expect(find.byType(DesktopNavigationRail), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_dock')), findsOneWidget);
      expect(find.text('Now Playing'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('track info opens Now Playing and hides the bar', (
      tester,
    ) async {
      await pumpDesktopHome(tester, const Size(1280, 800));

      await tester.tap(find.byKey(const ValueKey('desktop_player_track')));
      await pumpTransition(tester);

      expect(find.byType(NowPlayingView), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_player_bar')), findsNothing);
      expect(find.byKey(const ValueKey('desktop_shell')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Desktop dock', () {
    testWidgets('pinned dock toggles from the top bar', (tester) async {
      await pumpDesktopHome(tester, const Size(1024, 768));

      expect(find.byKey(const ValueKey('desktop_dock')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('desktop_dock_up_next')),
        findsOneWidget,
      );
      expect(find.byTooltip('Hide Up Next'), findsOneWidget);
      final dockWidth = tester
          .getSize(find.byKey(const ValueKey('desktop_dock')))
          .width;
      expect(dockWidth, greaterThanOrEqualTo(280));

      await tester.tap(find.byKey(const ValueKey('desktop_queue_toggle')));
      await tester.pump();
      expect(find.byKey(const ValueKey('desktop_dock')), findsNothing);
      expect(storage.showQueueSidebar, isFalse);
      expect(find.byTooltip('Show Up Next'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('desktop_queue_toggle')));
      await tester.pump();
      expect(find.byKey(const ValueKey('desktop_dock')), findsOneWidget);
      expect(storage.showQueueSidebar, isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('narrow workspace uses an animated slide-over drawer', (
      tester,
    ) async {
      await pumpDesktopHome(tester, const Size(720, 400));

      expect(find.byKey(const ValueKey('desktop_shell')), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_dock')), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_dock_scrim')), findsOneWidget);
      final rect = tester.getRect(find.byKey(const ValueKey('desktop_dock')));
      expect(rect.right, closeTo(720, 0.5));
      expect(rect.width, lessThanOrEqualTo(320));

      await tester.tap(find.byKey(const ValueKey('desktop_dock_close')));
      await pumpTransition(tester);
      expect(storage.showQueueSidebar, isFalse);
      expect(find.byKey(const ValueKey('desktop_dock')), findsNothing);

      await tester.tap(find.byKey(const ValueKey('desktop_queue_toggle')));
      await pumpTransition(tester);
      expect(find.byKey(const ValueKey('desktop_dock')), findsOneWidget);

      await tester.tapAt(const Offset(140, 260));
      await pumpTransition(tester);
      expect(storage.showQueueSidebar, isFalse);
      expect(find.byKey(const ValueKey('desktop_dock')), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('Desktop Now Playing dock', () {
    testWidgets('Lyrics switches the same dock and Up Next switches back', (
      tester,
    ) async {
      await pumpDesktopHome(tester, const Size(1024, 768));

      await tester.tap(find.byKey(const ValueKey('desktop_player_open')));
      await pumpTransition(tester);

      final rail = find.byType(DesktopNavigationRail);
      final dock = find.byKey(const ValueKey('desktop_dock'));
      final player = find.byType(NowPlayingView);
      expect(rail, findsOneWidget);
      expect(dock, findsOneWidget);
      expect(player, findsOneWidget);
      expect(
        find.byKey(const ValueKey('desktop_dock_up_next')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('desktop_dock_lyrics')), findsNothing);
      expect(find.byKey(const ValueKey('desktop_player_bar')), findsNothing);

      final dockRect = tester.getRect(dock);
      final playerRect = tester.getRect(player);
      expect(playerRect.right, lessThanOrEqualTo(dockRect.left + 0.5));

      await tester.tap(
        find.descendant(
          of: player,
          matching: find.byIcon(Icons.lyrics_rounded),
        ),
      );
      await pumpTransition(tester);

      expect(find.byType(NowPlayingView), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_dock_lyrics')), findsOneWidget);
      expect(find.byType(LyricsView), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_dock_up_next')), findsNothing);
      expect(find.text('La la line 1'), findsOneWidget);
      expect(tester.getRect(dock), dockRect);
      expect(find.byKey(const ValueKey('repeat_0')), findsOneWidget);

      await tester.tap(
        find.descendant(
          of: find.byType(NowPlayingView),
          matching: find.byIcon(PhosphorIconsBold.queue),
        ),
      );
      await pumpTransition(tester);

      expect(find.byType(NowPlayingView), findsOneWidget);
      expect(
        find.byKey(const ValueKey('desktop_dock_up_next')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('desktop_dock_lyrics')), findsNothing);
      expect(find.byKey(const ValueKey('repeat_0')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('closing the workspace restores library and player bar', (
      tester,
    ) async {
      await pumpDesktopHome(tester, const Size(1440, 900));

      await tester.tap(find.byKey(const ValueKey('desktop_player_open')));
      await pumpTransition(tester);
      expect(find.byType(NowPlayingView), findsOneWidget);

      await tester.tap(find.byIcon(PhosphorIconsBold.caretDown));
      await pumpTransition(tester);

      expect(find.byType(NowPlayingView), findsNothing);
      expect(find.byKey(const ValueKey('desktop_player_bar')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('desktop_dock_up_next')),
        findsOneWidget,
      );
      expect(find.byType(DesktopNavigationRail), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('narrow workspace can show lyrics in the slide-over dock', (
      tester,
    ) async {
      await pumpDesktopHome(tester, const Size(720, 400));

      await tester.tap(find.byKey(const ValueKey('desktop_player_open')));
      await pumpTransition(tester);
      expect(find.byType(NowPlayingView), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_dock_scrim')), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('desktop_queue_toggle')));
      await pumpTransition(tester);
      expect(find.byKey(const ValueKey('desktop_dock')), findsNothing);

      await tester.tap(
        find.descendant(
          of: find.byType(NowPlayingView),
          matching: find.byIcon(Icons.lyrics_rounded),
        ),
      );
      await pumpTransition(tester);

      expect(find.byKey(const ValueKey('desktop_dock')), findsOneWidget);
      expect(find.byType(LyricsView), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_dock_scrim')), findsOneWidget);
      expect(find.byType(NowPlayingView), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });
}

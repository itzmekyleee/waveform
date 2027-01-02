import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';
import 'package:waveform/models/playlist_model.dart';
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
import 'package:waveform/widgets/desktop_shell.dart';
import 'package:waveform/widgets/desktop_song_list.dart';

Song _song(
  int id,
  String title,
  String artist,
  String album, {
  int durationMs = 240000,
}) => Song(
  id: id,
  title: title,
  artist: artist,
  album: album,
  genre: 'Test',
  durationMs: durationMs,
  filePath: '/tmp/track$id.mp3',
  dateAdded: DateTime(2024, 1, id),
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

class _TestLibraryProvider extends LibraryProvider {
  final List<Song> _songs;

  _TestLibraryProvider(super.scanner, super.storage, this._songs);

  @override
  List<Song> get allSongs => _songs;

  @override
  List<Song> get songs => _songs;

  @override
  List<String> get artists {
    final values = _songs.map((s) => s.displayArtist).toSet().toList()..sort();
    return values;
  }

  @override
  List<String> get albums {
    final values = _songs.map((s) => s.displayAlbum).toSet().toList()..sort();
    return values;
  }

  @override
  bool get isLoading => false;

  @override
  bool get isScanning => false;

  @override
  String get searchQuery => '';
}

void main() {
  late Directory hiveDir;
  late _DesktopTestStorage storage;
  late WaveformAudioHandler handler;
  late PlayerProvider player;
  late PlaylistProvider playlist;
  late ScannerService scanner;
  late List<Song> songs;

  setUpAll(() async {
    hiveDir = await Directory.systemTemp.createTemp('waveform_desktop_p3_test');
    Hive.init(hiveDir.path);
    if (!Hive.isAdapterRegistered(0)) {
      Hive.registerAdapter(SongAdapter());
    }
    if (!Hive.isAdapterRegistered(1)) {
      Hive.registerAdapter(PlaylistAdapter());
    }
    storage = _DesktopTestStorage();
    await storage.init();
    handler = WaveformAudioHandler(storage);
    player = PlayerProvider(handler, storage);
    playlist = PlaylistProvider(storage);
    scanner = ScannerService();

    songs = [
      _song(1, 'Alpha', 'Artist One', 'Album One'),
      _song(2, 'Beta', 'Artist One', 'Album One', durationMs: 185000),
      _song(3, 'Gamma', 'Artist Two', 'Album Two'),
      _song(4, 'Delta', 'Artist Two', 'Album Two', durationMs: 205000),
    ];
    await storage.saveSongs(songs);
    await storage.savePlaylist(
      Playlist(id: 'p1', name: 'Road Trip', songIds: [1, 3]),
    );
    await storage.toggleFavorite(1);
    await storage.toggleFavorite(3);
  });

  tearDownAll(() async {
    player.dispose();
    playlist.dispose();
    await Hive.close();
    await hiveDir.delete(recursive: true);
  });

  Future<void> pumpDesktopHome(
    WidgetTester tester,
    Size size, {
    bool showQueue = true,
  }) async {
    await storage.setShowQueueSidebar(showQueue);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<StorageService>.value(value: storage),
          Provider<WaveformAudioHandler>.value(value: handler),
          Provider<ScannerService>.value(value: scanner),
          ChangeNotifierProvider<PlayerProvider>.value(value: player),
          ChangeNotifierProvider<PlaylistProvider>.value(value: playlist),
          ChangeNotifierProvider<LibraryProvider>(
            create: (_) => _TestLibraryProvider(scanner, storage, songs),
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
  }

  Future<void> pumpTransition(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 420));
    await tester.pump(const Duration(milliseconds: 120));
  }

  Future<void> tapNav(WidgetTester tester, String tab) async {
    await tester.tap(find.byKey(ValueKey('desktop_nav_$tab')));
    await pumpTransition(tester);
  }

  Future<void> revealAndTap(WidgetTester tester, Finder finder) async {
    if (finder.evaluate().isEmpty) {
      await tester.scrollUntilVisible(
        finder,
        200,
        scrollable: find.byType(Scrollable).last,
      );
    }
    await tester.ensureVisible(finder);
    await tester.pump();
    await tester.tap(finder);
    await pumpTransition(tester);
  }

  group('Desktop library screens', () {
    testWidgets('Songs uses a desktop table with album column and actions', (
      tester,
    ) async {
      await pumpDesktopHome(tester, const Size(1280, 800));

      expect(find.byType(DesktopSongListHeader), findsOneWidget);
      expect(find.byType(DesktopSongRow), findsNWidgets(4));

      final row = find.byKey(const ValueKey('desktop_song_row_1'));
      expect(row, findsOneWidget);
      expect(
        find.descendant(of: row, matching: find.text('Alpha')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.text('Artist One')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: row, matching: find.text('Album One')),
        findsOneWidget,
      );

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(row));
      await tester.pump(const Duration(milliseconds: 180));
      expect(
        find.descendant(
          of: row,
          matching: find.byIcon(Icons.play_arrow_rounded),
        ),
        findsOneWidget,
      );

      await tester.tap(row, buttons: kSecondaryButton);
      await pumpTransition(tester);
      expect(find.text('Play next'), findsOneWidget);
      expect(find.text('Add to queue'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tapAt(const Offset(6, 6));
      await pumpTransition(tester);
      expect(find.text('Play next'), findsNothing);
    });

    testWidgets('Albums uses hover cards and opens detail in the shell', (
      tester,
    ) async {
      await pumpDesktopHome(tester, const Size(1280, 800));
      await tapNav(tester, 'albums');

      expect(find.byType(TextField), findsOneWidget);
      final albumText = find.text('Album One');
      expect(albumText, findsOneWidget);

      final albumCard = find.ancestor(
        of: albumText,
        matching: find.byType(AnimatedContainer),
      );
      expect(albumCard, findsWidgets);
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(mouse.removePointer);
      await mouse.moveTo(tester.getCenter(albumText));
      await tester.pump(const Duration(milliseconds: 180));
      expect(find.byIcon(Icons.play_arrow_rounded), findsWidgets);

      await tester.tap(albumText);
      await pumpTransition(tester);

      expect(find.byType(DesktopNavigationRail), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_detail_back')), findsOneWidget);
      expect(find.byType(TextField), findsNothing);
      expect(find.byType(AppBar), findsNothing);
      expect(find.text('Album One'), findsNWidgets(2));
      expect(find.textContaining('Artist One'), findsWidgets);
      expect(find.byType(DesktopSongRow), findsNWidgets(2));

      await tester.tap(find.byKey(const ValueKey('desktop_detail_back')));
      await pumpTransition(tester);
      expect(find.byKey(const ValueKey('desktop_detail_back')), findsNothing);
      expect(find.text('Albums'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Artists uses hover cards and desktop track table in detail', (
      tester,
    ) async {
      await pumpDesktopHome(tester, const Size(1024, 768));
      await tapNav(tester, 'artists');

      final artistText = find.text('Artist One');
      expect(artistText, findsOneWidget);
      await tester.tap(artistText);
      await pumpTransition(tester);

      expect(find.byType(DesktopNavigationRail), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_detail_back')), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(DesktopTopBar),
          matching: find.text('Artist One'),
        ),
        findsOneWidget,
      );
      expect(find.byType(DesktopSongListHeader), findsOneWidget);
      expect(find.byType(DesktopSongRow), findsNWidgets(2));
      final row = find.byKey(const ValueKey('desktop_song_row_1'));
      expect(
        find.descendant(of: row, matching: find.text('Album One')),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Playlists shows smart mixes and opens detail with options', (
      tester,
    ) async {
      await pumpDesktopHome(tester, const Size(1024, 768));
      await tapNav(tester, 'playlists');

      expect(find.text('SMART MIXES'), findsOneWidget);
      expect(find.text('Road Trip'), findsOneWidget);
      expect(find.text('Recently Added'), findsOneWidget);

      await tester.tap(find.text('Road Trip'));
      await pumpTransition(tester);

      expect(find.byType(DesktopNavigationRail), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_detail_back')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('desktop_detail_action_Playlist options')),
        findsOneWidget,
      );
      expect(find.byType(DesktopSongRow), findsNWidgets(2));
      expect(find.text('Road Trip'), findsNWidgets(2));

      await tester.tap(
        find.byKey(const ValueKey('desktop_detail_action_Playlist options')),
      );
      await pumpTransition(tester);
      expect(find.text('Rename playlist'), findsOneWidget);
      expect(find.text('Export as M3U'), findsOneWidget);
      expect(tester.takeException(), isNull);

      await tester.tapAt(const Offset(6, 6));
      await pumpTransition(tester);
      await tester.tap(find.byKey(const ValueKey('desktop_detail_back')));
      await pumpTransition(tester);

      await tester.tap(find.text('Recently Added'));
      await pumpTransition(tester);
      expect(find.byKey(const ValueKey('desktop_detail_back')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('desktop_detail_action_Playlist options')),
        findsNothing,
      );
      expect(find.text('Recently Added'), findsNWidgets(2));
      expect(tester.takeException(), isNull);
    });

    testWidgets('Favorites uses the desktop table and favorite actions', (
      tester,
    ) async {
      await pumpDesktopHome(tester, const Size(1280, 800));
      await tapNav(tester, 'favorites');

      expect(find.byType(DesktopSongListHeader), findsOneWidget);
      expect(find.byType(DesktopSongRow), findsNWidgets(2));
      expect(find.text('Alpha'), findsOneWidget);
      expect(find.text('Gamma'), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_song_row_1')), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_song_row_3')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Desktop library layout', () {
    testWidgets('library tabs and detail routes avoid overflow across sizes', (
      tester,
    ) async {
      for (final size in const [
        Size(720, 400),
        Size(853, 533),
        Size(1024, 768),
        Size(1440, 900),
      ]) {
        await pumpDesktopHome(tester, size, showQueue: false);

        for (final tab in const [
          'songs',
          'albums',
          'artists',
          'playlists',
          'favorites',
        ]) {
          await tapNav(tester, tab);
          expect(
            find.byKey(const ValueKey('desktop_shell')),
            findsOneWidget,
            reason: '$size $tab',
          );
          expect(tester.takeException(), isNull, reason: '$size $tab');
        }

        await tapNav(tester, 'albums');
        await revealAndTap(tester, find.text('Album One'));
        expect(
          find.byKey(const ValueKey('desktop_detail_back')),
          findsOneWidget,
          reason: '$size album detail',
        );
        expect(tester.takeException(), isNull, reason: '$size album detail');

        await tapNav(tester, 'artists');
        await revealAndTap(tester, find.text('Artist One'));
        expect(
          find.byKey(const ValueKey('desktop_detail_back')),
          findsOneWidget,
          reason: '$size artist detail',
        );
        expect(tester.takeException(), isNull, reason: '$size artist detail');

        await tapNav(tester, 'playlists');
        await revealAndTap(tester, find.text('Road Trip'));
        expect(
          find.byKey(const ValueKey('desktop_detail_back')),
          findsOneWidget,
          reason: '$size playlist detail',
        );
        expect(tester.takeException(), isNull, reason: '$size playlist detail');

        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });
}

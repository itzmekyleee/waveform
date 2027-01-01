import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:provider/provider.dart';
import 'package:waveform/providers/color_provider.dart';
import 'package:waveform/providers/library_provider.dart';
import 'package:waveform/providers/player_provider.dart';
import 'package:waveform/providers/playlist_provider.dart';
import 'package:waveform/screens/global_search_screen.dart';
import 'package:waveform/screens/home_screen.dart';
import 'package:waveform/services/audio_handler.dart';
import 'package:waveform/services/scanner_service.dart';
import 'package:waveform/services/storage_service.dart';
import 'package:waveform/theme/app_theme.dart';
import 'package:waveform/utils/adaptive_layout.dart';
import 'package:waveform/utils/constants.dart';
import 'package:waveform/widgets/desktop_shell.dart';

void main() {
  group('resolveShellMode', () {
    test('small windows use the phone layout', () {
      expect(
        resolveShellMode(width: 390, height: 844, isDesktopPlatform: false),
        AppShellMode.phone,
      );
      expect(
        resolveShellMode(width: 719, height: 400, isDesktopPlatform: false),
        AppShellMode.phone,
      );
    });

    test('portrait tablets keep the floating pill shell', () {
      expect(
        resolveShellMode(width: 834, height: 1194, isDesktopPlatform: false),
        AppShellMode.floating,
      );
      expect(
        resolveShellMode(width: 1024, height: 768, isDesktopPlatform: false),
        AppShellMode.desktop,
      );
    });

    test('landscape tablets get the desktop shell', () {
      for (final size in const [
        Size(853, 533),
        Size(1024, 768),
        Size(1194, 834),
        Size(1440, 900),
      ]) {
        expect(
          resolveShellMode(
            width: size.width,
            height: size.height,
            isDesktopPlatform: false,
          ),
          AppShellMode.desktop,
          reason: '$size',
        );
      }
    });

    test('desktop platforms always get the desktop shell', () {
      expect(
        resolveShellMode(width: 640, height: 900, isDesktopPlatform: true),
        AppShellMode.desktop,
      );
    });
  });

  group('DesktopNavigationRail', () {
    const entries = <(IconData, String)>[
      (Icons.music_note_rounded, 'Songs'),
      (Icons.album_rounded, 'Albums'),
      (Icons.person_rounded, 'Artists'),
      (Icons.queue_music_rounded, 'Playlists'),
      (Icons.favorite_rounded, 'Favorites'),
      (Icons.settings_rounded, 'Settings'),
    ];

    testWidgets('is icon-only, centered and tappable', (tester) async {
      var selected = 0;
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.darkTheme,
          home: Scaffold(
            body: SizedBox(
              height: 600,
              child: Row(
                children: [
                  DesktopNavigationRail(
                    selectedIndex: selected,
                    entries: entries,
                    onSelected: (index) => selected = index,
                  ),
                ],
              ),
            ),
          ),
        ),
      );

      final rail = find.byKey(const ValueKey('desktop_nav_rail'));
      expect(tester.getSize(rail).width, AppConstants.desktopNavRailWidth);
      expect(tester.getSize(rail).height, 600);

      for (final entry in entries) {
        expect(find.byTooltip(entry.$2), findsOneWidget);
        expect(find.text(entry.$2), findsNothing);
      }

      final first = tester.getCenter(
        find.byKey(const ValueKey('desktop_nav_songs')),
      );
      final last = tester.getCenter(
        find.byKey(const ValueKey('desktop_nav_settings')),
      );
      expect((first.dy + last.dy) / 2, closeTo(300, 1));

      await tester.tap(find.byKey(const ValueKey('desktop_nav_albums')));
      expect(selected, 1);

      final gesture = await tester.createGesture(kind: PointerDeviceKind.mouse);
      addTearDown(gesture.removePointer);
      await gesture.moveTo(
        tester.getCenter(find.byKey(const ValueKey('desktop_nav_artists'))),
      );
      await tester.pump(const Duration(milliseconds: 450));
      await tester.pump(const Duration(milliseconds: 200));
      expect(find.text('Artists'), findsOneWidget);
    });
  });

  group('HomeScreen desktop shell', () {
    late Directory hiveDir;
    late StorageService storage;
    late WaveformAudioHandler handler;
    late PlayerProvider player;
    late PlaylistProvider playlist;
    late ScannerService scanner;

    setUpAll(() async {
      hiveDir = await Directory.systemTemp.createTemp('waveform_desktop_test');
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

    Future<void> pumpHome(WidgetTester tester, Size size) async {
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
              create: (_) => LibraryProvider(scanner, storage),
            ),
            ChangeNotifierProvider<ColorProvider>(
              create: (_) => ColorProvider(),
            ),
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

    testWidgets('landscape tablet renders rail, top bar and nested content', (
      tester,
    ) async {
      await pumpHome(tester, const Size(1024, 768));

      expect(find.byKey(const ValueKey('desktop_shell')), findsOneWidget);
      expect(find.byType(DesktopNavigationRail), findsOneWidget);
      expect(find.byKey(const ValueKey('mobile_shell')), findsNothing);
      expect(find.text('Songs'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('desktop_nav_albums')));
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Albums'), findsOneWidget);
      expect(find.text('0 albums'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('global search pushes inside the content navigator', (
      tester,
    ) async {
      await pumpHome(tester, const Size(1024, 768));

      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();

      expect(find.byType(GlobalSearchScreen), findsOneWidget);
      expect(find.byType(DesktopNavigationRail), findsOneWidget);
      expect(find.byKey(const ValueKey('desktop_shell')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('phone and portrait tablet shells stay unchanged', (
      tester,
    ) async {
      await pumpHome(tester, const Size(390, 844));
      expect(find.byKey(const ValueKey('mobile_shell')), findsOneWidget);
      expect(find.byType(DesktopNavigationRail), findsNothing);

      await pumpHome(tester, const Size(834, 1194));
      expect(find.byKey(const ValueKey('floating_shell')), findsOneWidget);
      expect(find.byType(DesktopNavigationRail), findsNothing);
      expect(find.byKey(const ValueKey('mobile_shell')), findsNothing);
    });

    testWidgets('desktop shell has no overflow across tablet sizes', (
      tester,
    ) async {
      for (final size in const [
        Size(720, 400),
        Size(853, 533),
        Size(1024, 768),
        Size(1194, 834),
        Size(1280, 800),
        Size(1440, 900),
      ]) {
        await pumpHome(tester, size);
        expect(
          find.byKey(const ValueKey('desktop_shell')),
          findsOneWidget,
          reason: '$size',
        );
        expect(tester.takeException(), isNull, reason: '$size');
        await tester.pumpWidget(const SizedBox.shrink());
      }
    });
  });
}

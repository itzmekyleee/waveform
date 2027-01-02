import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../providers/player_provider.dart';
import '../providers/library_provider.dart';
import '../providers/playlist_provider.dart';
import '../providers/color_provider.dart';
import '../services/storage_service.dart';
import '../services/audio_handler.dart';
import '../services/permission_service.dart';
import '../main.dart' show audioServiceInitError;
import '../models/song_model.dart';
import '../theme/tokens.dart';
import '../widgets/glass_surface.dart';
import '../widgets/lyrics_view.dart';
import '../widgets/player_bar.dart';
import '../widgets/song_actions_sheet.dart';
import '../widgets/now_playing_view.dart';
import '../widgets/queue_actions_sheet.dart';
import '../widgets/queue_sidebar.dart';
import '../widgets/queue_list.dart';
import '../widgets/section_switcher.dart';
import '../widgets/desktop_shell.dart';
import '../widgets/desktop_dock.dart';
import '../widgets/desktop_player_bar.dart';
import '../widgets/desktop_workspace.dart';
import '../utils/adaptive_layout.dart';
import '../utils/constants.dart';
import '../utils/helpers.dart';
import 'library/songs_screen.dart';
import 'library/albums_screen.dart';
import 'library/artists_screen.dart';
import 'library/playlists_screen.dart';
import 'library/favorites_screen.dart';
import 'package:phosphor_icons/phosphor_icons.dart';
import 'library/settings_tab.dart';
import 'global_search_screen.dart';
import 'now_playing_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  late TabController _tabController;
  late final Listenable _tabListenable;
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocus = FocusNode();
  final GlobalKey<NavigatorState> _contentNavigatorKey =
      GlobalKey<NavigatorState>();
  final DesktopChromeController _desktopChrome = DesktopChromeController();
  bool _desktopShellActive = false;

  static const _tabDuration = Duration(milliseconds: 300);
  static const _tabCurve = Curves.easeOutCubic;
  static const _nowPlayingSwitchDuration = Duration(milliseconds: 360);

  bool _nowPlayingActive = false;
  bool _wideShowLyrics = false;
  DesktopDockSection _desktopDockMode = DesktopDockSection.upNext;
  late final AnimationController _queueSidebarController;
  late final Animation<double> _queueSidebarAnimation;

  final ValueNotifier<double> _wideVertOffset = ValueNotifier(0);
  late AnimationController _wideVertSettleController;
  Animation<double>? _wideVertAnim;
  VoidCallback? _wideVertAnimListener;
  bool _wideVertDismissing = false;

  // Horizontal swipe-to-change-song carousel for the wide Now Playing.
  final ValueNotifier<double> _wideDragOffset = ValueNotifier(0);
  final ValueNotifier<Song?> _wideAdjacentSong = ValueNotifier(null);
  final ValueNotifier<int> _wideDragDirection = ValueNotifier(1);
  late final SongCarouselController _wideCarousel;
  VoidCallback? _wideSettleListener;
  late final AnimationController _wideDragSettleController;
  double _wideSettleFrom = 0;
  double _wideSettleTo = 0;
  Curve _wideSettleCurve = Curves.easeOutCubic;
  bool _wideCommitting = false;
  Song? _wideDisplayedSong;
  PlayerProvider? _widePlayer;

  /// Width of the hosted player pane, i.e. how far a song travels on a swipe.
  double _widePaneWidth = 0;

  double get _wideEffectiveOffset {
    if (!_wideDragSettleController.isAnimating) return _wideDragOffset.value;
    final t = _wideSettleCurve.transform(_wideDragSettleController.value);
    return _wideSettleFrom + (_wideSettleTo - _wideSettleFrom) * t;
  }

  void _resetWideCarousel() {
    _wideDragOffset.value = 0;
    _wideAdjacentSong.value = null;
    _wideCommitting = false;
    if (_wideDragSettleController.isAnimating) {
      _wideDragSettleController.stop();
    }
  }

  late final List<Widget> _screens = [
    SongsScreen(searchQuery: _searchController),
    AlbumsScreen(searchQuery: _searchController),
    ArtistsScreen(searchQuery: _searchController),
    const PlaylistsScreen(),
    FavoritesScreen(searchQuery: _searchController),
    const SettingsTab(),
  ];

  static const _navEntries = <(IconData, String)>[
    (Icons.music_note_rounded, 'Songs'),
    (Icons.album_rounded, 'Albums'),
    (Icons.person_rounded, 'Artists'),
    (Icons.queue_music_rounded, 'Playlists'),
    (Icons.favorite_rounded, 'Favorites'),
    (Icons.settings_rounded, 'Settings'),
  ];

  final FocusNode _keyboardFocus = FocusNode();

  bool get _isDesktop =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.linux ||
          defaultTargetPlatform == TargetPlatform.macOS ||
          defaultTargetPlatform == TargetPlatform.windows);

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _tabListenable = Listenable.merge([
      _tabController,
      _tabController.animation!,
      _desktopChrome,
    ]);
    _queueSidebarController =
        AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    )..addStatusListener((status) {
      if (status == AnimationStatus.dismissed && mounted) {
        setState(() {});
      }
    });
    _queueSidebarAnimation = CurvedAnimation(
      parent: _queueSidebarController,
      curve: Curves.easeOutCubic,
    );
    _wideVertSettleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 300),
    )..addStatusListener(_handleWideVertSettleStatus);
    _wideCarousel = SongCarouselController(
      offset: _wideDragOffset,
      adjacent: _wideAdjacentSong,
      direction: _wideDragDirection,
    );
    _wideDragSettleController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    )..addStatusListener(_handleWideDragSettleStatus);
    // The settle controller must push every frame into the shared notifier,
    // otherwise the player would only jump at the start and end of a swipe.
    _wideSettleListener = () {
      if (!_wideDragSettleController.isAnimating) return;
      final t = _wideSettleCurve.transform(_wideDragSettleController.value);
      _wideDragOffset.value =
          _wideSettleFrom + (_wideSettleTo - _wideSettleFrom) * t;
    };
    _wideDragSettleController.addListener(_wideSettleListener!);
    setWideNowPlayingHost(null);
    WidgetsBinding.instance.addObserver(this);
    _searchFocus.addListener(() => setState(() {}));
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      context.read<PlaylistProvider>().loadPlaylists();
      // The splash screen already asks once, but a dismissed dialog leaves
      // playback with no media notification. Ask again on the first frame.
      PermissionService().ensureNotificationPermission();
      final initError = audioServiceInitError;
      if (initError != null) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Media notification unavailable: $initError'),
            duration: const Duration(seconds: 8),
          ),
        );
      }
      _widePlayer = context.read<PlayerProvider>();
      _widePlayer?.addListener(_onWidePlayerChanged);
      if (_isDesktop) {
        _keyboardFocus.requestFocus();
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<LibraryProvider>().rescanOnResume();
      if (_isDesktop) {
        _keyboardFocus.requestFocus();
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      context.read<PlayerProvider>().savePlaybackPosition();
      FocusManager.instance.primaryFocus?.unfocus();
    }
  }

  @override
  void dispose() {
    setWideNowPlayingHost(null);
    _tabController.dispose();
    _desktopChrome.dispose();
    _searchController.dispose();
    _searchFocus.dispose();
    _queueSidebarController.dispose();
    _widePlayer?.removeListener(_onWidePlayerChanged);
    if (_wideSettleListener != null) {
      _wideDragSettleController.removeListener(_wideSettleListener!);
    }
    _wideDragSettleController.removeStatusListener(_handleWideDragSettleStatus);
    _wideDragSettleController.dispose();
    _wideDragOffset.dispose();
    _wideAdjacentSong.dispose();
    _wideDragDirection.dispose();
    _wideVertSettleController.dispose();
    _stopWideVertAnim();
    _wideVertOffset.dispose();
    WidgetsBinding.instance.removeObserver(this);
    _keyboardFocus.dispose();
    super.dispose();
  }

  void _handleKeyEvent(KeyEvent event) {
    if (event is! KeyDownEvent && event is! KeyRepeatEvent) return;
    if (event is KeyDownEvent &&
        event.logicalKey == LogicalKeyboardKey.keyK &&
        (HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isMetaPressed)) {
      _openGlobalSearch();
      return;
    }
    if (event.logicalKey == LogicalKeyboardKey.escape &&
        _desktopShellActive &&
        _nowPlayingActive) {
      _wideVertOffset.value = 0;
      closeNowPlayingWide();
      return;
    }
    final player = context.read<PlayerProvider>();
    if (event.logicalKey == LogicalKeyboardKey.space) {
      player.togglePlayPause();
    } else if (event.logicalKey == LogicalKeyboardKey.arrowRight) {
      player.seek(player.position + const Duration(seconds: 5));
    } else if (event.logicalKey == LogicalKeyboardKey.arrowLeft) {
      player.seek(player.position - const Duration(seconds: 5));
    } else if (event.logicalKey == LogicalKeyboardKey.arrowUp) {
      final newVol = (player.volume + 0.1).clamp(0.0, 1.0);
      player.setVolume(newVol);
    } else if (event.logicalKey == LogicalKeyboardKey.arrowDown) {
      final newVol = (player.volume - 0.1).clamp(0.0, 1.0);
      player.setVolume(newVol);
    }
  }

  void _openGlobalSearch() {
    if (_desktopShellActive && _nowPlayingActive) {
      _wideVertOffset.value = 0;
      closeNowPlayingWide();
    }
    FocusManager.instance.primaryFocus?.unfocus();
    final route = PageRouteBuilder<void>(
      transitionDuration: AppDuration.page,
      reverseTransitionDuration: AppDuration.page,
      pageBuilder: (_, _, _) => const GlobalSearchScreen(),
      transitionsBuilder: (_, animation, _, child) {
        final curved = CurvedAnimation(
          parent: animation,
          curve: Curves.easeOutCubic,
        );
        return FadeTransition(
          opacity: curved,
          child: SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 0.04),
              end: Offset.zero,
            ).animate(curved),
            child: child,
          ),
        );
      },
    );
    final nested = _desktopShellActive
        ? _contentNavigatorKey.currentState
        : null;
    if (nested != null) {
      nested.push(route);
    } else {
      Navigator.of(context).push(route);
    }
  }

  Widget _buildGlobalSearchButton(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    final shortcut = defaultTargetPlatform == TargetPlatform.macOS
        ? '⌘K'
        : 'Ctrl+K';

    return Tooltip(
      message: _isDesktop ? 'Search ($shortcut)' : 'Search',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: _openGlobalSearch,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.search_rounded,
              size: 20,
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  void openNowPlayingWide() {
    if (_nowPlayingActive) return;
    final storage = context.read<StorageService>();
    final showQueueSidebar = storage.showQueueSidebar;
    _resetWideCarousel();
    _wideDisplayedSong = context.read<PlayerProvider>().currentSong;
    setState(() {
      _wideShowLyrics = false;
      _desktopDockMode = DesktopDockSection.upNext;
      _nowPlayingActive = true;
    });
    if (showQueueSidebar) {
      _queueSidebarController.forward();
    } else {
      _queueSidebarController.stop();
      _queueSidebarController.value = 0;
    }
  }

  void closeNowPlayingWide() {
    if (!_nowPlayingActive) return;
    _queueSidebarController.reverse();
    _resetWideCarousel();
    setState(() {
      _wideShowLyrics = false;
      _desktopDockMode = DesktopDockSection.upNext;
      _nowPlayingActive = false;
    });
  }

  void _toggleQueueSidebar() {
    final storage = context.read<StorageService>();
    final show = !storage.showQueueSidebar;
    storage.setShowQueueSidebar(show);
    if (show) {
      _queueSidebarController.forward();
    } else {
      _queueSidebarController.reverse();
    }
    setState(() {});
  }

  void _setDesktopDockVisible(bool show) {
    final storage = context.read<StorageService>();
    if (storage.showQueueSidebar == show) return;
    storage.setShowQueueSidebar(show);
    setState(() {
      if (!show) _desktopDockMode = DesktopDockSection.upNext;
    });
  }

  void _toggleDesktopDock() {
    final storage = context.read<StorageService>();
    _setDesktopDockVisible(!storage.showQueueSidebar);
  }

  void _hideDesktopDock() {
    _setDesktopDockVisible(false);
  }

  void _showDesktopDock(DesktopDockSection section) {
    final storage = context.read<StorageService>();
    if (!storage.showQueueSidebar) {
      storage.setShowQueueSidebar(true);
    }
    setState(() => _desktopDockMode = section);
  }

  void _handleDesktopUpNextAction() {
    final storage = context.read<StorageService>();
    if (storage.showQueueSidebar &&
        _desktopDockMode == DesktopDockSection.upNext) {
      _setDesktopDockVisible(false);
    } else {
      _showDesktopDock(DesktopDockSection.upNext);
    }
  }

  void _handleDesktopNavSelected(int index) {
    if (_nowPlayingActive) {
      _wideVertOffset.value = 0;
      closeNowPlayingWide();
    }
    final navigator = _contentNavigatorKey.currentState;
    if (navigator != null && navigator.canPop()) {
      navigator.popUntil((route) => route.isFirst);
    }
    if (_tabController.index == index) return;
    FocusManager.instance.primaryFocus?.unfocus();
    _tabController.animateTo(index, duration: _tabDuration, curve: _tabCurve);
  }

  /// Keeps the carousel in step with song changes that did not come from a
  /// swipe (queue sidebar tap, mini player, hardware key).
  void _onWidePlayerChanged() {
    if (!mounted || !_nowPlayingActive) return;
    if (_wideDragSettleController.isAnimating || _wideCommitting) return;
    final actual = _widePlayer?.currentSong;
    if (actual == null || actual.id == _wideDisplayedSong?.id) return;
    _resetWideCarousel();
    setState(() => _wideDisplayedSong = actual);
  }

  void _handleWideDragSettleStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    if (_wideCommitting) {
      final adjacent = _wideAdjacentSong.value;
      _wideCommitting = false;
      setState(() {
        if (adjacent != null) _wideDisplayedSong = adjacent;
        _wideDragOffset.value = 0;
        _wideAdjacentSong.value = null;
      });
    } else {
      setState(() {
        _wideDragOffset.value = 0;
        _wideAdjacentSong.value = null;
      });
    }
  }

  Song? _wideAdjacentFor(PlayerProvider player, int index) {
    final queue = player.queue;
    if (queue.length <= 1) return null;
    if (index >= 0 && index < queue.length) return queue[index];
    return player.repeatMode == AudioRepeatMode.all
        ? queue[(index + queue.length) % queue.length]
        : null;
  }

  void _onWideDragStart(PlayerProvider player) {
    if (_wideDragSettleController.isAnimating) return;
    _wideCommitting = false;
    _wideDragOffset.value = 0;
    _wideAdjacentSong.value = null;
    _wideDisplayedSong ??= player.currentSong;
  }

  void _onWideDragUpdate(
    DragUpdateDetails details,
    PlayerProvider player,
    double width,
  ) {
    if (_wideDragSettleController.isAnimating) return;
    final newOffset = _wideDragOffset.value + details.delta.dx;

    double clamped = newOffset;
    if (newOffset.abs() > width * 0.5) {
      clamped =
          newOffset.sign *
          (width * 0.5 + (newOffset.abs() - width * 0.5) * 0.3);
    }
    _wideDragOffset.value = clamped;

    if (_wideDragOffset.value > 20) {
      _wideDragDirection.value = -1;
      _wideAdjacentSong.value = _wideAdjacentFor(
        player,
        player.currentIndex - 1,
      );
    } else if (_wideDragOffset.value < -20) {
      _wideDragDirection.value = 1;
      _wideAdjacentSong.value = _wideAdjacentFor(
        player,
        player.currentIndex + 1,
      );
    } else {
      _wideAdjacentSong.value = null;
    }
  }

  void _onWideDragEnd(
    DragEndDetails details,
    PlayerProvider player,
    double width,
  ) {
    if (_wideDragSettleController.isAnimating) return;
    final velocity =
        details.primaryVelocity ?? details.velocity.pixelsPerSecond.dx;
    final magnitude = _wideDragOffset.value.abs();
    final strongFlick = velocity.abs() > 900;

    if (magnitude < 20 && strongFlick) {
      _wideDragDirection.value = velocity < 0 ? 1 : -1;
      _wideAdjacentSong.value = _wideAdjacentFor(
        player,
        player.currentIndex + _wideDragDirection.value,
      );
    }

    final shouldCommit =
        _wideAdjacentSong.value != null &&
        (magnitude > width * 0.22 || strongFlick);
    if (shouldCommit) {
      _wideCommit(player, _wideDragDirection.value, width);
    } else {
      _wideSpringBack();
    }
  }

  void _wideCommit(PlayerProvider player, int direction, double width) {
    // Mirrors the phone behaviour: a backwards swipe early in the track
    // restarts it rather than stepping to the previous song.
    if (direction < 0 && player.position.inSeconds > 3) {
      player.skipToPrevious();
      _wideSpringBack();
      return;
    }
    if (_wideAdjacentSong.value == null) {
      _wideAdjacentSong.value = _wideAdjacentFor(
        player,
        player.currentIndex + direction,
      );
    }
    final adjacent = _wideAdjacentSong.value;
    if (adjacent == null) return;
    if (_wideDragSettleController.isAnimating) {
      _wideDragSettleController.stop();
    }

    void skip() {
      if (direction > 0) {
        player.skipToNext();
      } else {
        player.skipToPrevious();
      }
    }

    if (AppHelpers.reduceMotion) {
      setState(() {
        _wideCommitting = false;
        _wideDisplayedSong = adjacent;
        _wideDragOffset.value = 0;
        _wideAdjacentSong.value = null;
      });
      skip();
      return;
    }

    // The commit flag has to be raised before skipping, otherwise the
    // synchronous player notification is mistaken for an external change and
    // the carousel jumps to the new song mid-drag.
    _wideCommitting = true;
    _wideDragDirection.value = direction;
    _wideSettleFrom = _wideDragOffset.value;
    _wideSettleTo = -direction * width;
    _wideSettleCurve = Curves.easeOutCubic;
    _wideDragSettleController.duration = const Duration(milliseconds: 320);
    _wideDragSettleController.forward(from: 0);
    skip();
  }

  void _wideSpringBack() {
    if (_wideDragSettleController.isAnimating) {
      _wideDragSettleController.stop();
    }
    if (AppHelpers.reduceMotion) {
      setState(() {
        _wideDragOffset.value = 0;
        _wideAdjacentSong.value = null;
      });
      return;
    }
    _wideSettleFrom = _wideDragOffset.value;
    _wideSettleTo = 0;
    _wideSettleCurve = Curves.elasticOut;
    _wideDragSettleController.duration = const Duration(milliseconds: 500);
    _wideDragSettleController.forward(from: 0);
  }

  double get _wideVertDismissThreshold =>
      MediaQuery.of(context).size.height * 0.3;

  void _onWideVertDragStart(DragStartDetails details) {
    if (_wideVertSettleController.isAnimating || _wideShowLyrics) return;
  }

  void _onWideVertDragUpdate(DragUpdateDetails details) {
    if (_wideVertSettleController.isAnimating || _wideShowLyrics) return;
    final delta = details.delta.dy;
    var newVal = _wideVertOffset.value + delta;
    if (newVal < 0) return;
    _wideVertOffset.value = newVal;
  }

  void _onWideVertDragEnd(DragEndDetails details) {
    if (_wideVertSettleController.isAnimating || _wideShowLyrics) return;
    final velocity =
        details.primaryVelocity ?? details.velocity.pixelsPerSecond.dy;
    final fastFlick = velocity > 900;
    final shouldDismiss =
        _wideVertOffset.value >= _wideVertDismissThreshold || fastFlick;
    if (shouldDismiss) {
      _animateWideVertDismiss();
    } else {
      _animateWideVertSpringBack();
    }
  }

  void _stopWideVertAnim() {
    if (_wideVertAnim != null && _wideVertAnimListener != null) {
      _wideVertAnim!.removeListener(_wideVertAnimListener!);
    }
    _wideVertAnim = null;
    _wideVertAnimListener = null;
  }

  void _animateWideVertDismiss() {
    _stopWideVertAnim();
    _wideVertDismissing = true;
    final start = _wideVertOffset.value;
    final screenHeight = MediaQuery.of(context).size.height;
    _wideVertSettleController.duration = const Duration(milliseconds: 300);
    _wideVertAnim = Tween<double>(begin: start, end: screenHeight).animate(
      CurvedAnimation(
        parent: _wideVertSettleController,
        curve: Curves.easeInCubic,
      ),
    );
    _wideVertAnimListener = () => _wideVertOffset.value = _wideVertAnim!.value;
    _wideVertAnim!.addListener(_wideVertAnimListener!);
    _wideVertSettleController.forward(from: 0).whenCompleteOrCancel(() {
      _stopWideVertAnim();
    });
  }

  void _animateWideVertSpringBack() {
    _stopWideVertAnim();
    _wideVertDismissing = false;
    final start = _wideVertOffset.value;
    _wideVertSettleController.duration = const Duration(milliseconds: 280);
    _wideVertAnim = Tween<double>(begin: start, end: 0.0).animate(
      CurvedAnimation(
        parent: _wideVertSettleController,
        curve: Curves.elasticOut,
      ),
    );
    _wideVertAnimListener = () => _wideVertOffset.value = _wideVertAnim!.value;
    _wideVertAnim!.addListener(_wideVertAnimListener!);
    _wideVertSettleController.forward(from: 0).whenCompleteOrCancel(() {
      _stopWideVertAnim();
    });
  }

  void _handleWideVertSettleStatus(AnimationStatus status) {
    if (status != AnimationStatus.completed || !mounted) return;
    if (_wideVertDismissing) {
      _wideVertDismissing = false;
      _wideVertOffset.value = 0;
      closeNowPlayingWide();
    }
  }

  double _queueSidebarWidthFor(double screenWidth) {
    if (screenWidth >= 1500) return AppConstants.queueSidebarWidthExpanded;
    if (screenWidth >= 1100) return AppConstants.queueSidebarWidthMedium;
    return AppConstants.queueSidebarWidthCompact;
  }

  /// Width of the permanent Up Next pane in the landscape two-pane layout.
  double _landscapeQueuePaneWidth(double contentWidth) {
    final width = contentWidth * 0.38;
    if (width < AppConstants.landscapeQueuePaneMinWidth) {
      return AppConstants.landscapeQueuePaneMinWidth;
    }
    if (width > AppConstants.landscapeQueuePaneMaxWidth) {
      return AppConstants.landscapeQueuePaneMaxWidth;
    }
    return width;
  }

  /// Width the player pane gets inside the shell. The floating shell has no
  /// rail; in landscape the permanent Up Next pane takes its share, elsewhere
  /// the slide-in queue panel does.
  double _nowPlayingPaneWidth(double screenWidth, {required bool landscape}) {
    final storage = context.read<StorageService>();
    final contentWidth = screenWidth > AppConstants.contentMaxWidth
        ? AppConstants.contentMaxWidth
        : screenWidth;
    if (landscape) {
      return contentWidth - _landscapeQueuePaneWidth(contentWidth);
    }
    final queue = storage.showQueueSidebar
        ? _queueSidebarWidthFor(screenWidth)
        : 0.0;
    return contentWidth - queue;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarIconBrightness: theme.brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
        systemNavigationBarIconBrightness: theme.brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: PopScope(
        canPop: true,
        child: Scaffold(
          body: KeyboardListener(
            focusNode: _keyboardFocus,
            onKeyEvent: _handleKeyEvent,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final height = constraints.maxHeight;
                final isLarge = width >= AppConstants.breakpointTablet;
                // Tablet landscape gets the two-pane player + Up Next screen.
                final isLandscape = isLarge && width > height;
                final shellMode = resolveShellMode(
                  width: width,
                  height: height,
                  isDesktopPlatform: _isDesktop,
                );

                // Only the floating large-screen shell can host the player in
                // place. Landscape always hosts: its player and queue share one
                // screen even when the player pane is too narrow for its own
                // art/controls split.
                final paneWidth = _nowPlayingPaneWidth(
                  width,
                  landscape: isLandscape,
                );
                final canHostNowPlaying =
                    isLandscape ||
                    paneWidth >= AppConstants.nowPlayingSplitMinWidth;
                final wantsNowPlaying =
                    _nowPlayingActive &&
                    context.read<PlayerProvider>().currentSong != null;

                if (shellMode == AppShellMode.desktop) {
                  _desktopShellActive = true;
                  setWideNowPlayingHost(
                    WideNowPlayingHost(
                      paneWidth: width,
                      onOpen: openNowPlayingWide,
                      preferInPlace: true,
                    ),
                  );
                  return _buildDesktopShell(theme);
                }
                _desktopShellActive = false;

                setWideNowPlayingHost(
                  isLarge
                      ? WideNowPlayingHost(
                          paneWidth: paneWidth,
                          onOpen: openNowPlayingWide,
                          preferInPlace: isLandscape,
                        )
                      : null,
                );

                if (isLarge) {
                  return _buildFloatingShell(
                    theme,
                    width,
                    isLandscape: isLandscape,
                    wantsNowPlaying: wantsNowPlaying,
                    canHostNowPlaying: canHostNowPlaying,
                  );
                }

                return Column(
                  key: const ValueKey('mobile_shell'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildMobileTopBar(theme),
                    Expanded(
                      child: TabBarView(
                        controller: _tabController,
                        physics: const BouncingScrollPhysics(),
                        children: _screens,
                      ),
                    ),
                    const SafeArea(
                      top: false,
                      bottom: false,
                      child: PlayerBar(),
                    ),
                    _MobileBottomNav(
                      controller: _tabController,
                      entries: _navEntries,
                      duration: _tabDuration,
                      curve: _tabCurve,
                    ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  double _desktopDockWidthFor(double workspaceWidth) {
    return (workspaceWidth * 0.32)
        .clamp(
          AppConstants.desktopQueueDockMinWidth,
          AppConstants.desktopQueueDockMaxWidth,
        )
        .toDouble();
  }

  Widget _buildDesktopShell(ThemeData theme) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final workspaceWidth = width - AppConstants.desktopNavRailWidth;
        final dockWidth = _desktopDockWidthFor(workspaceWidth);
        final dockPinned =
            workspaceWidth >= AppConstants.desktopDockMinWorkspaceWidth;
        final storage = context.read<StorageService>();
        final player = context.watch<PlayerProvider>();
        final nowPlayingOpen = _nowPlayingActive && player.currentSong != null;
        final dockVisible = storage.showQueueSidebar;
        final dockSection = nowPlayingOpen
            ? _desktopDockMode
            : DesktopDockSection.upNext;
        final dockSong = nowPlayingOpen
            ? (_wideDisplayedSong ?? player.currentSong)
            : player.currentSong;
        final dockContent = dockVisible
            ? DesktopDock(
                section: dockSection,
                width: dockWidth,
                song: dockSong,
                slideOver: !dockPinned,
                onClose: !dockPinned ? _hideDesktopDock : null,
              )
            : null;

        final workspace = _buildDesktopWorkspace(
          theme,
          nowPlayingOpen: nowPlayingOpen,
          dockPinned: dockPinned,
          dockVisible: dockVisible,
          dockWidth: dockWidth,
          dockContent: dockContent,
        );

        return ListenableBuilder(
          listenable: _tabController,
          builder: (context, _) {
            return DesktopShell(
              key: const ValueKey('desktop_shell'),
              navigationRail: DesktopNavigationRail(
                selectedIndex: _tabController.index,
                entries: _navEntries,
                duration: _tabDuration,
                curve: _tabCurve,
                onSelected: _handleDesktopNavSelected,
              ),
              topBar: _buildDesktopTopBar(theme),
              content: workspace,
              dock: dockPinned && dockContent != null
                  ? SizedBox(width: dockWidth, child: dockContent)
                  : null,
              playerBar: nowPlayingOpen || player.currentSong == null
                  ? null
                  : const DesktopPlayerBar(),
            );
          },
        );
      },
    );
  }

  Widget _buildDesktopWorkspace(
    ThemeData theme, {
    required bool nowPlayingOpen,
    required bool dockPinned,
    required bool dockVisible,
    required double dockWidth,
    required Widget? dockContent,
  }) {
    final library = _buildDesktopContentNavigator();
    final content = Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: IgnorePointer(ignoring: nowPlayingOpen, child: library),
        ),
        AnimatedSwitcher(
          duration: _nowPlayingSwitchDuration,
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) => SlideTransition(
            position: Tween<Offset>(
              begin: const Offset(0, 1),
              end: Offset.zero,
            ).animate(animation),
            child: FadeTransition(opacity: animation, child: child),
          ),
          child: nowPlayingOpen
              ? KeyedSubtree(
                  key: const ValueKey('desktop_now_playing'),
                  child: _buildDesktopNowPlaying(theme),
                )
              : const SizedBox.shrink(key: ValueKey('desktop_library')),
        ),
      ],
    );

    return Stack(
      fit: StackFit.expand,
      children: [
        content,
        if (!dockPinned)
          _buildDesktopSlideOver(
            visible: dockVisible,
            width: dockWidth,
            dockContent: dockContent,
          ),
      ],
    );
  }

  Widget _buildDesktopSlideOver({
    required bool visible,
    required double width,
    required Widget? dockContent,
  }) {
    final motion = AppHelpers.reduceMotion
        ? Duration.zero
        : const Duration(milliseconds: 260);

    return Positioned.fill(
      child: Stack(
        children: [
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !visible,
              child: AnimatedOpacity(
                opacity: visible ? 1 : 0,
                duration: motion,
                curve: Curves.easeOutCubic,
                child: GestureDetector(
                  key: const ValueKey('desktop_dock_scrim'),
                  behavior: HitTestBehavior.opaque,
                  onTap: _hideDesktopDock,
                  child: ColoredBox(
                    color: Colors.black.withValues(alpha: 0.45),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            top: 0,
            bottom: 0,
            right: 0,
            width: width,
            child: IgnorePointer(
              ignoring: !visible,
              child: AnimatedSwitcher(
                duration: motion,
                switchInCurve: Curves.easeOutCubic,
                switchOutCurve: Curves.easeInCubic,
                transitionBuilder: (child, animation) => SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(1, 0),
                    end: Offset.zero,
                  ).animate(animation),
                  child: child,
                ),
                layoutBuilder: (currentChild, previousChildren) => Stack(
                  fit: StackFit.expand,
                  children: [...previousChildren, ?currentChild],
                ),
                child: visible && dockContent != null
                    ? KeyedSubtree(
                        key: const ValueKey('desktop_dock_open'),
                        child: dockContent,
                      )
                    : const SizedBox.shrink(
                        key: ValueKey('desktop_dock_closed'),
                      ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesktopNowPlaying(ThemeData theme) {
    final player = context.watch<PlayerProvider>();
    final song = player.currentSong;
    if (song == null) return const SizedBox.shrink();
    final displayed = _wideDisplayedSong ?? song;

    return AnimatedBuilder(
      animation: _wideVertOffset,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, _wideVertOffset.value),
        child: child,
      ),
      child: SizedBox.expand(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: _onWideVertDragStart,
          onVerticalDragUpdate: _onWideVertDragUpdate,
          onVerticalDragEnd: _onWideVertDragEnd,
          child: Stack(
            children: [
              Positioned.fill(child: _buildNowPlayingBackdrop(song)),
              SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppConstants.nowPlayingMaxWidth,
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Positioned.fill(
                          child: _buildWidePlayerPane(
                            theme,
                            player,
                            displayed,
                            onToggleQueue: _handleDesktopUpNextAction,
                            onShowLyrics: () =>
                                _showDesktopDock(DesktopDockSection.lyrics),
                          ),
                        ),
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: _buildWideDismissChevron(centered: false),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopTopBar(ThemeData theme) {
    return AnimatedBuilder(
      animation: _tabListenable,
      builder: (context, _) {
        final index = _visibleTabIndex;
        final library = context.watch<LibraryProvider>();
        final playlistProvider = context.watch<PlaylistProvider>();
        final song = context.select<PlayerProvider, Song?>(
          (player) => player.currentSong,
        );
        final nowPlaying = _nowPlayingActive && song != null;
        final detail = nowPlaying ? null : _desktopChrome.detail;
        final hasControls =
            !nowPlaying && detail == null && index != 3 && index != 5;
        final storage = context.read<StorageService>();
        return DesktopTopBar(
          title: nowPlaying ? 'Now Playing' : detail?.title ?? _tabTitle(index),
          subtitle: nowPlaying
              ? '${song.displayTitle} • ${song.displayArtist}'
              : detail?.subtitle ??
                    _tabSubtitle(index, library, playlistProvider),
          animationIndex: nowPlaying
              ? 6
              : detail != null
              ? 100 + detail.title.hashCode
              : index,
          leading: detail != null ? _buildDesktopBackButton(theme) : null,
          controls: hasControls
              ? _buildCompactControls(theme, library, bottomPadding: 0)
              : null,
          actions: [
            if (detail != null)
              for (final action in detail.actions)
                _buildDesktopDetailAction(theme, action),
            _buildDesktopQueueToggle(
              theme,
              dockVisible: storage.showQueueSidebar,
            ),
            _buildGlobalSearchButton(theme),
          ],
        );
      },
    );
  }

  Widget _buildDesktopBackButton(ThemeData theme) {
    final isDark = theme.brightness == Brightness.dark;
    return Tooltip(
      message: 'Back',
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: const ValueKey('desktop_detail_back'),
          borderRadius: BorderRadius.circular(12),
          onTap: () => _contentNavigatorKey.currentState?.maybePop(),
          child: Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.arrow_back_rounded,
              size: 20,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopDetailAction(
    ThemeData theme,
    DesktopDetailAction action,
  ) {
    final isDark = theme.brightness == Brightness.dark;
    return Tooltip(
      message: action.tooltip,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: ValueKey('desktop_detail_action_${action.tooltip}'),
          borderRadius: BorderRadius.circular(12),
          onTap: action.onTap,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: isDark
                  ? Colors.white.withValues(alpha: 0.06)
                  : Colors.black.withValues(alpha: 0.04),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              action.icon,
              size: 19,
              color: theme.colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopQueueToggle(
    ThemeData theme, {
    required bool dockVisible,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final label = dockVisible ? 'Hide Up Next' : 'Show Up Next';

    return Tooltip(
      message: label,
      child: Semantics(
        button: true,
        toggled: dockVisible,
        label: label,
        excludeSemantics: true,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            key: const ValueKey('desktop_queue_toggle'),
            borderRadius: BorderRadius.circular(12),
            onTap: _toggleDesktopDock,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: dockVisible
                    ? theme.colorScheme.primary.withValues(
                        alpha: isDark ? 0.2 : 0.12,
                      )
                    : (isDark
                          ? Colors.white.withValues(alpha: 0.06)
                          : Colors.black.withValues(alpha: 0.04)),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(
                PhosphorIconsBold.queue,
                size: 19,
                color: dockVisible
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopContentNavigator() {
    return DesktopWorkspaceScope(
      isDesktop: true,
      controller: _desktopChrome,
      child: NavigatorPopHandler<void>(
      onPopWithResult: (_) {
        _contentNavigatorKey.currentState?.maybePop();
      },
      child: Navigator(
        key: _contentNavigatorKey,
        onGenerateRoute: (settings) {
          return PageRouteBuilder<void>(
            settings: settings,
            pageBuilder: (_, _, _) => _DesktopLibraryPage(
              controller: _tabController,
              screens: _screens,
            ),
          );
        },
      ),
      ),
    );
  }

  /// Tablet landscape, tablet portrait and desktop all share one shell: a
  /// centred, width-capped content column with an elevated navigation pill
  /// floating below it. Nothing runs to the window edges any more.
  Widget _buildFloatingShell(
    ThemeData theme,
    double width, {
    required bool isLandscape,
    required bool wantsNowPlaying,
    required bool canHostNowPlaying,
  }) {
    return ListenableBuilder(
      listenable: _tabController,
      builder: (context, _) {
        final storage = context.read<StorageService>();
        final showNowPlaying = wantsNowPlaying && canHostNowPlaying;
        // Landscape now playing is its own full screen: player + Up Next only.
        // No floating pill, no slide-in queue panel.
        final twoPane = showNowPlaying && isLandscape;
        final hideNav =
            twoPane || (showNowPlaying && storage.hideSidebarOnNowPlaying);
        final queueVisible =
            showNowPlaying &&
            !twoPane &&
            (storage.showQueueSidebar || _queueSidebarController.value > 0);
        final queueWidth = _queueSidebarWidthFor(width);

        // The library stays mounted underneath the player. Dragging the
        // player down now reveals the actual library instead of an empty
        // (black) background, and closing animates back to that same content.
        final library = Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppConstants.contentMaxWidth,
            ),
            child: SizedBox(
              width: double.infinity,
              child: _buildAnimatedContent(
                theme,
                gutter: AppConstants.contentGutterWide,
              ),
            ),
          ),
        );

        late final Widget playerContent;
        late final String contentKey;
        if (twoPane) {
          playerContent = _buildNowPlayingLandscapeLayout(theme, width);
          contentKey = 'now_playing_landscape';
        } else if (showNowPlaying) {
          playerContent = _buildNowPlayingWideLayout(theme);
          contentKey = 'now_playing';
        } else {
          playerContent = const SizedBox.shrink();
          contentKey = 'playerClosed';
        }

        final animatedContent = Stack(
          fit: StackFit.expand,
          children: [
            Positioned.fill(
              child: IgnorePointer(ignoring: showNowPlaying, child: library),
            ),
            AnimatedSwitcher(
              duration: _nowPlayingSwitchDuration,
              switchInCurve: Curves.easeOutCubic,
              switchOutCurve: Curves.easeInCubic,
              transitionBuilder: (child, animation) => SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 1),
                  end: Offset.zero,
                ).animate(animation),
                child: FadeTransition(opacity: animation, child: child),
              ),
              child: showNowPlaying
                  ? KeyedSubtree(
                      key: ValueKey(contentKey),
                      child: playerContent,
                    )
                  : const SizedBox.shrink(key: ValueKey('playerClosed')),
            ),
          ],
        );

        return Row(
          key: const ValueKey('floating_shell'),
          children: [
            Expanded(
              child: Column(
                children: [
                  Expanded(
                    child: SafeArea(bottom: false, child: animatedContent),
                  ),
                  AnimatedSwitcher(
                    duration: _nowPlayingSwitchDuration,
                    switchInCurve: Curves.easeOutCubic,
                    switchOutCurve: Curves.easeInCubic,
                    transitionBuilder: (child, animation) => SizeTransition(
                      sizeFactor: animation,
                      alignment: Alignment.bottomCenter,
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                    child: hideNav
                        ? const SizedBox.shrink(key: ValueKey('navHidden'))
                        : SizedBox(
                            key: const ValueKey('navVisible'),
                            child: _buildFloatingBottomBar(
                              theme,
                              withPlayer: !showNowPlaying,
                            ),
                          ),
                  ),
                ],
              ),
            ),
            if (queueVisible)
              AnimatedBuilder(
                animation: _queueSidebarAnimation,
                builder: (context, child) {
                  final t = _queueSidebarAnimation.value.clamp(0.0, 1.0);
                  if (t <= 0.001) return const SizedBox.shrink();
                  return SizedBox(
                    width: queueWidth * t,
                    child: ClipRect(
                      child: OverflowBox(
                        alignment: Alignment.centerLeft,
                        minWidth: queueWidth,
                        maxWidth: queueWidth,
                        child: child,
                      ),
                    ),
                  );
                },
                child: QueueSidebar(width: queueWidth),
              ),
          ],
        );
      },
    );
  }

  /// The mini player and the nav pill share one centred, capped column so the
  /// whole bottom stack lines up with the content above it.
  Widget _buildFloatingBottomBar(ThemeData theme, {required bool withPlayer}) {
    return SafeArea(
      top: false,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: AppConstants.contentMaxWidth,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (withPlayer) const PlayerBar(),
              _FloatingNavBar(
                controller: _tabController,
                entries: _navEntries,
                duration: _tabDuration,
                curve: _tabCurve,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// The player hosted in the shell: backdrop, dismiss affordance and the
  /// shared composition. The composition decides on its own whether it has
  /// room for the landscape split.
  Widget _buildNowPlayingWideLayout(ThemeData theme) {
    final player = context.watch<PlayerProvider>();
    final song = player.currentSong;

    if (song == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              PhosphorIconsBold.musicNote,
              size: 48,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.3),
            ),
            const SizedBox(height: 12),
            Text(
              'No track playing',
              style: TextStyle(
                color: theme.colorScheme.onSurfaceVariant,
                fontSize: 15,
              ),
            ),
          ],
        ),
      );
    }

    final displayed = _wideDisplayedSong ?? song;

    return AnimatedBuilder(
      animation: _wideVertOffset,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, _wideVertOffset.value),
        child: child,
      ),
      child: SizedBox.expand(
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onVerticalDragStart: _wideShowLyrics ? null : _onWideVertDragStart,
          onVerticalDragUpdate: _wideShowLyrics ? null : _onWideVertDragUpdate,
          onVerticalDragEnd: _wideShowLyrics ? null : _onWideVertDragEnd,
          child: Stack(
            children: [
              Positioned.fill(child: _buildNowPlayingBackdrop(song)),
              SafeArea(
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: AppConstants.nowPlayingMaxWidth,
                    ),
                    child: Stack(
                      fit: StackFit.expand,
                      children: [
                        Positioned.fill(
                          child: SectionSwitcher(
                            section: _wideShowLyrics ? 1 : 0,
                            child: _wideShowLyrics
                                ? _buildWideLyricsPane(displayed)
                                : _buildWidePlayerPane(
                                    theme,
                                    player,
                                    displayed,
                                  ),
                          ),
                        ),
                        Positioned(
                          top: 0,
                          left: 0,
                          right: 0,
                          child: IgnorePointer(
                            ignoring: _wideShowLyrics,
                            child: ExcludeSemantics(
                              excluding: _wideShowLyrics,
                              child: AnimatedOpacity(
                                opacity: _wideShowLyrics ? 0 : 1,
                                duration: const Duration(milliseconds: 220),
                                curve: Curves.easeOutCubic,
                                child: _buildWideDismissChevron(),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Landscape tablets get one full screen: the player on the left and a
  /// permanent Up Next pane on the right. The floating nav and the slide-in
  /// queue panel are both absent here.
  Widget _buildNowPlayingLandscapeLayout(ThemeData theme, double width) {
    final player = context.watch<PlayerProvider>();
    final song = player.currentSong;
    if (song == null) return _buildNowPlayingWideLayout(theme);

    final displayed = _wideDisplayedSong ?? song;
    final contentWidth = width > AppConstants.contentMaxWidth
        ? AppConstants.contentMaxWidth
        : width;
    final queueWidth = _landscapeQueuePaneWidth(contentWidth);

    return AnimatedBuilder(
      animation: _wideVertOffset,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, _wideVertOffset.value),
        child: child,
      ),
      child: SizedBox.expand(
        child: Stack(
          children: [
            Positioned.fill(child: _buildNowPlayingBackdrop(song)),
            SafeArea(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppConstants.contentMaxWidth,
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(
                            child: GestureDetector(
                              behavior: HitTestBehavior.opaque,
                              onVerticalDragStart: _wideShowLyrics
                                  ? null
                                  : _onWideVertDragStart,
                              onVerticalDragUpdate: _wideShowLyrics
                                  ? null
                                  : _onWideVertDragUpdate,
                              onVerticalDragEnd: _wideShowLyrics
                                  ? null
                                  : _onWideVertDragEnd,
                              child: SectionSwitcher(
                                section: _wideShowLyrics ? 1 : 0,
                                child: _wideShowLyrics
                                    ? _buildWideLyricsPane(displayed)
                                    : _buildWidePlayerPane(
                                        theme,
                                        player,
                                        displayed,
                                      ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 16),
                          SizedBox(
                            width: queueWidth,
                            child: Padding(
                              padding: const EdgeInsets.only(top: 40),
                              child: _buildUpNextPane(theme, player),
                            ),
                          ),
                        ],
                      ),
                      Positioned(
                        top: 0,
                        left: 0,
                        right: 0,
                        child: IgnorePointer(
                          ignoring: _wideShowLyrics,
                          child: ExcludeSemantics(
                            excluding: _wideShowLyrics,
                            child: AnimatedOpacity(
                              opacity: _wideShowLyrics ? 0 : 1,
                              duration: const Duration(milliseconds: 220),
                              curve: Curves.easeOutCubic,
                              child: _buildWideDismissChevron(centered: false),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUpNextPane(ThemeData theme, PlayerProvider player) {
    final accent =
        Color.lerp(theme.colorScheme.primary, Colors.white, 0.28) ??
        theme.colorScheme.primary;

    return GlassPanel(
      borderRadius: BorderRadius.circular(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 14, 10),
            child: Row(
              children: [
                Icon(PhosphorIconsBold.queue, size: 16, color: accent),
                const SizedBox(width: 8),
                Text(
                  'Up Next',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const Spacer(),
                Text(
                  '${player.queue.length}',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: Colors.white.withValues(alpha: 0.5),
                  ),
                ),
                if (player.queue.isNotEmpty) ...[
                  const SizedBox(width: 4),
                  IconButton(
                    onPressed: () => showQueueActionsSheet(context),
                    tooltip: 'Queue actions',
                    visualDensity: VisualDensity.compact,
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 30,
                      minHeight: 30,
                      maxWidth: 30,
                      maxHeight: 30,
                    ),
                    icon: Icon(
                      Icons.more_horiz_rounded,
                      size: 19,
                      color: Colors.white.withValues(alpha: 0.72),
                    ),
                  ),
                ],
              ],
            ),
          ),
          Divider(height: 1, color: Colors.white.withValues(alpha: 0.09)),
          Expanded(
            child: QueueList(artSize: 40, dismissible: true, reorderable: true),
          ),
        ],
      ),
    );
  }

  Widget _buildWideLyricsPane(Song displayed) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
      child: LyricsView(
        song: displayed,
        onBack: () => setState(() => _wideShowLyrics = false),
      ),
    );
  }

  /// Shared player composition: swipe-to-change-song, artwork, metadata and
  /// transport. Used by both the portrait wide pane and the landscape split.
  Widget _buildWidePlayerPane(
    ThemeData theme,
    PlayerProvider player,
    Song displayed, {
    VoidCallback? onToggleQueue,
    VoidCallback? onShowLyrics,
  }) {
    return Padding(
      // The dismiss chevron floats above the pane so toggling lyrics never
      // changes the player's height mid-transition.
      padding: const EdgeInsets.only(top: 40),
      child: LayoutBuilder(
        builder: (context, pane) {
          _widePaneWidth = pane.maxWidth;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragStart: (_) => _onWideDragStart(player),
            onHorizontalDragUpdate: (d) =>
                _onWideDragUpdate(d, player, _widePaneWidth),
            onHorizontalDragEnd: (d) =>
                _onWideDragEnd(d, player, _widePaneWidth),
            child: NowPlayingView(
              player: player,
              song: displayed,
              carousel: _wideCarousel,
              adjacentSong: _wideAdjacentSong.value,
              dragOffset: _wideEffectiveOffset,
              dragDirection: _wideDragDirection.value,
              active: true,
              isPlaying: player.isPlaying,
              onPrev: () => _wideCommit(player, -1, _widePaneWidth),
              onNext: () => _wideCommit(player, 1, _widePaneWidth),
              onToggleQueue: onToggleQueue ?? _toggleQueueSidebar,
              onShowLyrics:
                  onShowLyrics ??
                  () => setState(() {
                    _wideShowLyrics = true;
                  }),
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            ),
          );
        },
      ),
    );
  }

  Widget _buildNowPlayingBackdrop(Song song) {
    final colorProv = context.watch<ColorProvider>();
    final base =
        colorProv.dominantColor ?? AppHelpers.generateArtColor('$song-$song');

    return GlassBackdrop(
      baseColor: base,
      artwork: BlurredArtBackground(song: song),
    );
  }

  Widget _buildWideDismissChevron({bool centered = true}) {
    return Semantics(
      button: true,
      label: 'Close player',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _wideVertOffset.value = 0;
          closeNowPlayingWide();
        },
        child: SizedBox(
          height: 40,
          child: Align(
            alignment: centered ? Alignment.center : Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Icon(
                PhosphorIconsBold.caretDown,
                size: 26,
                color: Colors.white.withValues(alpha: 0.6),
              ),
            ),
          ),
        ),
      ),
    );
  }

  int get _visibleTabIndex {
    final animation = _tabController.animation;
    if (!_tabController.indexIsChanging && animation != null) {
      return animation.value.round().clamp(0, _navEntries.length - 1);
    }
    return _tabController.index;
  }

  String _tabTitle(int index) => switch (index) {
    0 => 'Songs',
    1 => 'Albums',
    2 => 'Artists',
    3 => 'Playlists',
    4 => 'Favorites',
    _ => 'Settings',
  };

  String _tabSubtitle(
    int index,
    LibraryProvider library,
    PlaylistProvider playlistProvider,
  ) => switch (index) {
    0 => '${library.songs.length} songs',
    1 => '${library.albums.length} albums',
    2 => '${library.artists.length} artists',
    3 => '${playlistProvider.playlists.length} playlists',
    4 => '${playlistProvider.getFavoriteSongs().length} favorites',
    _ => 'Customize your experience',
  };

  Widget _buildTabHeader(
    ThemeData theme,
    LibraryProvider library,
    PlaylistProvider playlistProvider,
  ) {
    return AnimatedBuilder(
      animation: _tabListenable,
      builder: (context, _) {
        final index = _visibleTabIndex;
        final title = _tabTitle(index);
        final subtitle = _tabSubtitle(index, library, playlistProvider);
        final hasControls = index != 3 && index != 5;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: _tabDuration,
                    switchInCurve: _tabCurve,
                    switchOutCurve: _tabCurve,
                    transitionBuilder: (child, anim) => FadeTransition(
                      opacity: anim,
                      child: SlideTransition(
                        position: Tween<Offset>(
                          begin: const Offset(0, -0.15),
                          end: Offset.zero,
                        ).animate(anim),
                        child: child,
                      ),
                    ),
                    child: Align(
                      key: ValueKey('title_$index'),
                      alignment: Alignment.centerLeft,
                      child: Text(
                        title,
                        textAlign: TextAlign.left,
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                _buildGlobalSearchButton(theme),
              ],
            ),
            AnimatedSwitcher(
              duration: _tabDuration,
              switchInCurve: _tabCurve,
              switchOutCurve: _tabCurve,
              transitionBuilder: (child, anim) => FadeTransition(
                opacity: anim,
                child: SlideTransition(
                  position: Tween<Offset>(
                    begin: const Offset(0, -0.15),
                    end: Offset.zero,
                  ).animate(anim),
                  child: child,
                ),
              ),
              child: Padding(
                key: ValueKey(subtitle),
                padding: EdgeInsets.only(top: 2, bottom: hasControls ? 16 : 10),
                child: Text(
                  subtitle,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            _buildCompactControls(theme, library),
          ],
        );
      },
    );
  }

  Widget _buildAnimatedContent(
    ThemeData theme, {
    double gutter = AppConstants.contentGutterCompact,
  }) {
    final library = context.watch<LibraryProvider>();
    final playlistProvider = context.watch<PlaylistProvider>();

    return Padding(
      padding: EdgeInsets.fromLTRB(gutter, 12, gutter, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildTabHeader(theme, library, playlistProvider),
          const SizedBox(height: 8),
          Expanded(
            child: _TabSwitcher(
              index: _tabController.index,
              child: _screens[_tabController.index],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileTopBar(ThemeData theme) {
    final library = context.watch<LibraryProvider>();
    final playlistProvider = context.watch<PlaylistProvider>();

    return Padding(
      padding: EdgeInsets.fromLTRB(
        12,
        MediaQuery.of(context).padding.top + 8,
        12,
        0,
      ),
      child: _buildTabHeader(theme, library, playlistProvider),
    );
  }

  Widget _buildCompactControls(
    ThemeData theme,
    LibraryProvider library, {
    double bottomPadding = 10,
  }) {
    final isDark = theme.brightness == Brightness.dark;
    final tabIndex = _visibleTabIndex;
    final isSongsTab = tabIndex == 0;
    final isAlbumsTab = tabIndex == 1;
    final isArtistsTab = tabIndex == 2;
    final isFavoritesTab = tabIndex == 4;
    final showSearch =
        isSongsTab || isAlbumsTab || isArtistsTab || isFavoritesTab;
    final showSort = isSongsTab;

    return AnimatedSize(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      child: (!showSearch && !showSort)
          ? const SizedBox.shrink()
          : Padding(
              padding: EdgeInsets.only(bottom: bottomPadding),
              child: Row(
                children: [
                  if (showSearch)
                    Expanded(
                      child: Container(
                        height: 40,
                        decoration: BoxDecoration(
                          color: isDark
                              ? Colors.white.withValues(alpha: 0.06)
                              : Colors.black.withValues(alpha: 0.04),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const SizedBox(width: 12),
                            Icon(
                              Icons.search_rounded,
                              size: 18,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _searchController,
                                focusNode: _searchFocus,
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w400,
                                  color: theme.colorScheme.onSurface,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Search',
                                  hintStyle: TextStyle(
                                    color: theme.colorScheme.onSurfaceVariant
                                        .withValues(alpha: 0.6),
                                    fontSize: 14,
                                    fontWeight: FontWeight.w400,
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: const EdgeInsets.symmetric(
                                    vertical: 11,
                                  ),
                                ),
                                onChanged: (value) {
                                  library.search(value);
                                  setState(() {});
                                },
                              ),
                            ),
                            if (_searchController.text.isNotEmpty ||
                                _searchFocus.hasFocus)
                              Padding(
                                padding: const EdgeInsets.only(right: 6),
                                child: Semantics(
                                  button: true,
                                  label: 'Clear search',
                                  child: GestureDetector(
                                    onTap: () {
                                      _searchController.clear();
                                      library.clearSearch();
                                      FocusScope.of(context).unfocus();
                                      setState(() {});
                                    },
                                    child: Container(
                                      width: 24,
                                      height: 24,
                                      decoration: BoxDecoration(
                                        color: theme
                                            .colorScheme
                                            .onSurfaceVariant
                                            .withValues(alpha: 0.12),
                                        shape: BoxShape.circle,
                                      ),
                                      child: Icon(
                                        Icons.close_rounded,
                                        size: 14,
                                        color:
                                            theme.colorScheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                  if (showSearch && showSort) const SizedBox(width: 8),
                  if (showSort)
                    Semantics(
                      button: true,
                      label: 'Sort songs',
                      child: GestureDetector(
                        onTap: () => _showSortSheet(context, library),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.06)
                                : Colors.black.withValues(alpha: 0.04),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            Icons.tune_rounded,
                            size: 19,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  if (showSearch) ...[
                    const SizedBox(width: 8),
                    Semantics(
                      button: true,
                      label: 'Shuffle all',
                      child: GestureDetector(
                        onTap: () async {
                          final player = context.read<PlayerProvider>();
                          final songs = List<Song>.from(
                            isFavoritesTab
                                ? context
                                      .read<PlaylistProvider>()
                                      .getFavoriteSongs()
                                : library.songs,
                          );
                          if (songs.isNotEmpty) {
                            songs.shuffle();
                            await player.playSongList(songs, shuffle: true);
                          }
                        },
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            color: isDark
                                ? Colors.white.withValues(alpha: 0.06)
                                : Colors.black.withValues(alpha: 0.04),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            PhosphorIconsBold.shuffle,
                            size: 19,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
    );
  }

  void _showSortSheet(BuildContext context, LibraryProvider library) {
    final theme = Theme.of(context);

    showGlassBottomSheet(
      context,
      maxWidth: 420,
      builder: (ctx) => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Text(
              'Sort by',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          _sortOption(ctx, library, 'title', 'Title', Icons.title_rounded),
          _sortOption(ctx, library, 'artist', 'Artist', Icons.person_rounded),
          _sortOption(ctx, library, 'album', 'Album', Icons.album_rounded),
          _sortOption(
            ctx,
            library,
            'date_added',
            'Date Added',
            Icons.calendar_today_rounded,
          ),
          _sortOption(
            ctx,
            library,
            'duration',
            'Duration',
            Icons.timer_rounded,
          ),
        ],
      ),
    );
  }

  Widget _sortOption(
    BuildContext ctx,
    LibraryProvider library,
    String value,
    String label,
    IconData icon,
  ) {
    final isSelected = library.sortField == value;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () {
          library.setSortField(value);
          Navigator.pop(ctx);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: isSelected
                ? theme.colorScheme.primary.withValues(alpha: 0.08)
                : null,
          ),
          child: Row(
            children: [
              Icon(
                icon,
                size: 18,
                color: isSelected
                    ? theme.colorScheme.primary
                    : theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                    fontSize: 14,
                    color: isSelected
                        ? theme.colorScheme.primary
                        : theme.colorScheme.onSurface,
                  ),
                ),
              ),
              if (isSelected)
                Icon(
                  Icons.check_rounded,
                  color: theme.colorScheme.primary,
                  size: 18,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Root page of the desktop content navigator. Detail screens and global
/// search push above this page inside the workspace while the rail and top
/// bar stay put.
class _DesktopLibraryPage extends StatelessWidget {
  final TabController controller;
  final List<Widget> screens;

  const _DesktopLibraryPage({required this.controller, required this.screens});

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final index = controller.index.clamp(0, screens.length - 1);
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: AppConstants.desktopContentMaxWidth,
            ),
            child: SizedBox(
              width: double.infinity,
              child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppConstants.desktopWorkspaceGutter,
            16,
            AppConstants.desktopWorkspaceGutter,
            0,
          ),
          child: _TabSwitcher(index: index, child: screens[index]),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A compact, elevated navigation pill for tablets and desktop. It keeps the
/// app's sliding-indicator language, but floats with its own margins and
/// shadow instead of being pinned to a screen edge.
class _FloatingNavBar extends StatelessWidget {
  final TabController controller;
  final List<(IconData, String)> entries;
  final Duration duration;
  final Curve curve;

  const _FloatingNavBar({
    required this.controller,
    required this.entries,
    required this.duration,
    required this.curve,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final pillRadius = BorderRadius.circular(16);
    final indicatorRadius = BorderRadius.circular(12);

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Container(
        width: double.infinity,
        height: 40,
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF2C2C2E).withValues(alpha: 0.9)
              : Colors.white.withValues(alpha: 0.94),
          borderRadius: pillRadius,
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.09)
                : Colors.black.withValues(alpha: 0.07),
            width: 0.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.4 : 0.14),
              blurRadius: 18,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: AnimatedBuilder(
            animation: controller,
            builder: (context, _) {
              return LayoutBuilder(
                builder: (context, constraints) {
                  final tabWidth = constraints.maxWidth / entries.length;
                  return Stack(
                    children: [
                      AnimatedPositioned(
                        duration: duration,
                        curve: curve,
                        left: controller.index * tabWidth,
                        top: 0,
                        width: tabWidth,
                        height: constraints.maxHeight,
                        child: Container(
                          margin: const EdgeInsets.symmetric(vertical: 1),
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: indicatorRadius,
                            boxShadow: [
                              BoxShadow(
                                color: theme.colorScheme.primary.withValues(
                                  alpha: 0.28,
                                ),
                                blurRadius: 10,
                                offset: const Offset(0, 3),
                              ),
                            ],
                          ),
                        ),
                      ),
                      Row(
                        children: List.generate(entries.length, (index) {
                          final isSelected = controller.index == index;
                          final iconColor = isSelected
                              ? theme.colorScheme.onPrimary
                              : theme.colorScheme.onSurfaceVariant;
                          return Expanded(
                            child: Semantics(
                              button: true,
                              selected: isSelected,
                              label: entries[index].$2,
                              excludeSemantics: true,
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  controller.animateTo(
                                    index,
                                    duration: duration,
                                    curve: curve,
                                  );
                                },
                                child: AnimatedScale(
                                  scale: isSelected ? 1.03 : 1.0,
                                  duration: duration,
                                  curve: curve,
                                  child: AnimatedDefaultTextStyle(
                                    duration: duration,
                                    curve: curve,
                                    style: TextStyle(
                                      fontSize: 9,
                                      fontWeight: isSelected
                                          ? FontWeight.w700
                                          : FontWeight.w500,
                                      color: iconColor,
                                    ),
                                    child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          entries[index].$1,
                                          size: 18,
                                          color: iconColor,
                                        ),
                                        const SizedBox(height: 1),
                                        Text(
                                          entries[index].$2,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          );
                        }),
                      ),
                    ],
                  );
                },
              );
            },
          ),
        ),
    );
  }
}

/// Tab content slides in from the direction of travel while the old screen
/// leaves the other way. The previous AnimatedSwitcher moved both screens the
/// same way, which made tablet tab changes feel like a glitch.
class _TabSwitcher extends StatefulWidget {
  final int index;
  final Widget child;

  const _TabSwitcher({required this.index, required this.child});

  @override
  State<_TabSwitcher> createState() => _TabSwitcherState();
}

class _TabSwitcherState extends State<_TabSwitcher>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
    // The first screen is already on stage; starting at 0 would leave it
    // transparent until the first tab change animated the controller to 1.
    value: 1,
  );
  Widget? _previous;
  late Widget _current = widget.child;
  int _direction = 1;

  @override
  void didUpdateWidget(covariant _TabSwitcher oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.index != widget.index) {
      _direction = widget.index > oldWidget.index ? 1 : -1;
      setState(() {
        _previous = _current;
        _current = widget.child;
        _controller.forward(from: 0);
      });
    } else {
      // Parent rebuilds happen on every TabController tick; keep the active
      // child fresh without restarting the transition.
      _current = widget.child;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        return AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            final entering = Curves.easeOutCubic.transform(t);
            final leaving = Curves.easeInCubic.transform(t);

            return Stack(
              fit: StackFit.expand,
              children: [
                if (_previous != null && t < 1.0)
                  Transform.translate(
                    offset: Offset(-_direction * width * leaving, 0),
                    child: Opacity(
                      opacity: 1 - t,
                      child: IgnorePointer(child: _previous),
                    ),
                  ),
                Transform.translate(
                  offset: Offset(_direction * width * (1 - entering), 0),
                  child: Opacity(opacity: t.clamp(0.0, 1.0), child: _current),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

/// Small floating bottom navigation for mobile. Shows label only for the
/// active item; inactive items show just their icon. Widths, colors and
/// labels interpolate with the tab animation so both taps and swipes morph the
/// pill smoothly instead of snapping.
class _MobileBottomNav extends StatelessWidget {
  final TabController controller;
  final List<(IconData, String)> entries;
  final Duration duration;
  final Curve curve;

  const _MobileBottomNav({
    required this.controller,
    required this.entries,
    required this.duration,
    required this.curve,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final scheme = theme.colorScheme;
    final bottomInset = MediaQuery.of(context).padding.bottom;
    final animation = controller.animation;
    final listenable = animation == null
        ? controller
        : Listenable.merge([controller, animation]);
    const selectedWeight = 1.4;
    final totalWeight = entries.length + selectedWeight;

    return Padding(
      padding: EdgeInsets.fromLTRB(12, 0, 12, bottomInset + 10),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        decoration: BoxDecoration(
          color: isDark
              ? const Color(0xFF2C2C2E).withValues(alpha: 0.92)
              : Colors.white.withValues(alpha: 0.95),
          borderRadius: BorderRadius.circular(30),
          border: Border.all(
            color: isDark
                ? Colors.white.withValues(alpha: 0.09)
                : Colors.black.withValues(alpha: 0.07),
            width: 0.5,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.45 : 0.16),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: AnimatedBuilder(
          animation: listenable,
          builder: (context, _) {
            final position = (animation?.value ?? controller.index.toDouble())
                .clamp(0.0, entries.length - 1.0);
            return LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                return Row(
                  children: List.generate(entries.length, (index) {
                    final selection = (1.0 - (position - index).abs()).clamp(
                      0.0,
                      1.0,
                    );
                    final eased = Curves.easeOutCubic.transform(selection);
                    final itemWidth =
                        width * (1 + selectedWeight * selection) / totalWeight;
                    final iconColor = Color.lerp(
                          scheme.onSurfaceVariant,
                          scheme.onPrimary,
                          eased,
                        )!;

                    void handleTap() {
                      HapticFeedback.lightImpact();
                      controller.animateTo(
                        index,
                        duration: duration,
                        curve: curve,
                      );
                    }

                    return SizedBox(
                      width: itemWidth,
                      child: Semantics(
                        button: true,
                        selected: controller.index == index,
                        label: entries[index].$2,
                        excludeSemantics: true,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: handleTap,
                          child: Container(
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(vertical: 7),
                            decoration: BoxDecoration(
                              color: scheme.primary.withValues(alpha: eased),
                              borderRadius: BorderRadius.circular(22),
                              boxShadow: eased > 0.01
                                  ? [
                                      BoxShadow(
                                        color: scheme.primary.withValues(
                                          alpha: 0.26 * eased,
                                        ),
                                        blurRadius: 10,
                                        offset: const Offset(0, 3),
                                      ),
                                    ]
                                  : null,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  entries[index].$1,
                                  size: 22,
                                  color: iconColor,
                                ),
                                if (selection > 0.001)
                                  ClipRect(
                                    child: Align(
                                      alignment: Alignment.centerLeft,
                                      widthFactor: selection,
                                      child: Padding(
                                        padding: const EdgeInsets.only(left: 5),
                                        child: Text(
                                          entries[index].$2,
                                          maxLines: 1,
                                          softWrap: false,
                                          overflow: TextOverflow.clip,
                                          style: TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: iconColor,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }),
                );
              },
            );
          },
        ),
      ),
    );
  }
}

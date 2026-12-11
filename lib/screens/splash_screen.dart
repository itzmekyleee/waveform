import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../providers/library_provider.dart';
import '../widgets/aurora_background.dart';
import 'home_screen.dart';
import 'permission_screen.dart';
import '../services/permission_service.dart';

class SplashScreen extends StatefulWidget {
  /// Whether this splash was pushed on top of an already-running app (when the
  /// app is brought back from the background) instead of being the initial
  /// launch screen. Overlay splashes just play the animation and pop
  /// themselves instead of navigating to the home screen.
  final bool isOverlay;

  const SplashScreen({super.key, this.isOverlay = false});

  /// True while any [SplashScreen] is currently mounted (used to avoid stacking
  /// a second splash on top of the launch splash when resuming mid-splash).
  static bool get isVisible => _SplashScreenState._activeCount > 0;

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  static int _activeCount = 0;

  late AnimationController _controller;
  late Animation<double> _fadeIn;
  late Animation<double> _scaleUp;
  late Animation<double> _titleFade;
  late Animation<double> _subtitleFade;
  late Animation<double> _titleSlide;
  late final TickerFuture _introFuture;
  String? _error;

  @override
  void initState() {
    super.initState();
    _activeCount++;
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    );
    _fadeIn = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _controller, curve: const Interval(0.0, 0.45, curve: Curves.easeOut)),
    );
    _scaleUp = Tween<double>(begin: 0.72, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.0, 0.55, curve: Curves.easeOutCubic),
      ),
    );
    _titleFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.28, 0.68, curve: Curves.easeOut),
      ),
    );
    _titleSlide = Tween<double>(begin: 14.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.28, 0.72, curve: Curves.easeOutCubic),
      ),
    );
    _subtitleFade = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(
        parent: _controller,
        curve: const Interval(0.42, 0.82, curve: Curves.easeOut),
      ),
    );
    _introFuture = _controller.forward();
    _init();
  }

  Future<void> _init() async {
    try {
      if (widget.isOverlay) {
        await _introFuture;
        if (!mounted) return;
        Navigator.of(context).pop();
        return;
      }

      final permService = PermissionService();
      final library = context.read<LibraryProvider>();
      final hasPermission = await permService.checkAndRequestPermissions();

      // Keep the opening animation fully visible before leaving the splash.
      await _introFuture;

      if (!mounted) return;

      if (!hasPermission) {
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const PermissionScreen()),
        );
        return;
      }

      Navigator.of(context).pushReplacement(
        MaterialPageRoute(builder: (_) => const HomeScreen()),
      );

      await library.loadLibrary();
    } catch (e) {
      if (mounted) {
        if (widget.isOverlay) {
          Navigator.of(context).pop();
          return;
        }
        setState(() => _error = e.toString());
        await Future.delayed(const Duration(seconds: 2));
        if (mounted) {
          Navigator.of(context).pushReplacement(
            MaterialPageRoute(builder: (_) => const HomeScreen()),
          );
        }
      }
    }
  }

  @override
  void dispose() {
    _activeCount--;
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final secondary = theme.colorScheme.secondary;

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFF0A1018),
              Color(0xFF101722),
              Color(0xFF0D121A),
            ],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            AuroraBackground(
              colors: [primary, secondary, theme.colorScheme.surface],
              opacity: 0.32,
            ),
            // Soft top glow behind the logo area.
            Positioned(
              top: -80,
              left: 0,
              right: 0,
              child: IgnorePointer(
                child: Center(
                  child: Container(
                    width: 320,
                    height: 320,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          primary.withValues(alpha: 0.22),
                          primary.withValues(alpha: 0.0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            AnimatedBuilder(
              animation: _controller,
              builder: (context, _) {
                return SafeArea(
                  child: Center(
                    child: Opacity(
                      opacity: _fadeIn.value,
                      child: Transform.scale(
                        scale: _scaleUp.value,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 156,
                              height: 156,
                              padding: const EdgeInsets.all(18),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: theme.colorScheme.surface.withValues(alpha: 0.28),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.08),
                                ),
                                boxShadow: [
                                  BoxShadow(
                                    color: primary.withValues(alpha: 0.28),
                                    blurRadius: 48,
                                    spreadRadius: 2,
                                  ),
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.25),
                                    blurRadius: 24,
                                    offset: const Offset(0, 10),
                                  ),
                                ],
                              ),
                              child: Container(
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      primary.withValues(alpha: 0.16),
                                      secondary.withValues(alpha: 0.08),
                                    ],
                                  ),
                                ),
                                padding: const EdgeInsets.all(14),
                                child: Image.asset(
                                  'assets/icons/waveform-official.png',
                                  fit: BoxFit.contain,
                                  errorBuilder: (_, _, _) => Icon(
                                    Icons.graphic_eq_rounded,
                                    size: 72,
                                    color: primary.withValues(alpha: 0.95),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 28),
                            Transform.translate(
                              offset: Offset(0, _titleSlide.value),
                              child: Opacity(
                                opacity: _titleFade.value,
                                child: ShaderMask(
                                  shaderCallback: (bounds) => LinearGradient(
                                    colors: [
                                      Colors.white,
                                      primary.withValues(alpha: 0.92),
                                    ],
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                  ).createShader(bounds),
                                  blendMode: BlendMode.srcIn,
                                  child: const Text(
                                    'Waveform',
                                    style: TextStyle(
                                      fontSize: 40,
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: -0.8,
                                      height: 1.0,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Opacity(
                              opacity: _subtitleFade.value,
                              child: Text(
                                'Your music, your way',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.88),
                                  letterSpacing: 0.4,
                                ),
                              ),
                            ),
                            const SizedBox(height: 40),
                            Opacity(
                              opacity: _subtitleFade.value,
                              child: _error != null
                                  ? Text(
                                      'Setup error — opening app...',
                                      style: TextStyle(
                                        fontSize: 13,
                                        color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                                      ),
                                    )
                                  : SizedBox(
                                      width: 112,
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(999),
                                        child: LinearProgressIndicator(
                                          minHeight: 3,
                                          backgroundColor: Colors.white.withValues(alpha: 0.08),
                                          valueColor: AlwaysStoppedAnimation<Color>(
                                            primary.withValues(alpha: 0.85),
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
              },
            ),
          ],
        ),
      ),
    );
  }
}

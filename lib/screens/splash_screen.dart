import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/library_provider.dart';
import '../services/permission_service.dart';
import '../utils/helpers.dart';
import 'home_screen.dart';
import 'permission_screen.dart';

/// The opening screen: a near-black stage, one soft bloom, and the six-bar
/// Waveform mark drawn as a living equalizer. The bars breathe around the exact
/// silhouette of the brand mark, so the native launch logo hands off seamlessly.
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
    with TickerProviderStateMixin {
  static int _activeCount = 0;

  static const Color _ink = Color(0xFF04060A);
  static const Color _accent = Color(0xFF8FA3D9);

  late final AnimationController _intro;
  late final AnimationController _loop;

  late final Animation<double> _bloom;
  late final Animation<double> _markFade;
  late final Animation<double> _markScale;
  late final Animation<double> _markRise;
  late final Animation<double> _titleFade;
  late final Animation<double> _titleRise;
  late final Animation<double> _taglineFade;
  late final Animation<double> _loaderFade;

  late final Future<void> _introFuture;
  late final bool _still;

  String? _error;

  @override
  void initState() {
    super.initState();
    _activeCount++;
    _still = AppHelpers.reduceMotion;

    _intro = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1300),
    );
    _loop = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2600),
    );

    _bloom = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.0, 0.5, curve: Curves.easeOut),
    );
    _markFade = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.06, 0.55, curve: Curves.easeOut),
    );
    _markScale = Tween<double>(begin: 0.88, end: 1.0).animate(
      CurvedAnimation(
        parent: _intro,
        curve: const Interval(0.0, 0.66, curve: Curves.easeOutCubic),
      ),
    );
    _markRise = Tween<double>(begin: 12.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _intro,
        curve: const Interval(0.0, 0.66, curve: Curves.easeOutCubic),
      ),
    );
    _titleFade = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.34, 0.78, curve: Curves.easeOut),
    );
    _titleRise = Tween<double>(begin: 14.0, end: 0.0).animate(
      CurvedAnimation(
        parent: _intro,
        curve: const Interval(0.34, 0.82, curve: Curves.easeOutCubic),
      ),
    );
    _taglineFade = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.5, 0.92, curve: Curves.easeOut),
    );
    _loaderFade = CurvedAnimation(
      parent: _intro,
      curve: const Interval(0.66, 1.0, curve: Curves.easeOut),
    );

    if (_still) {
      _intro.value = 1.0;
      _introFuture = Future<void>.value();
    } else {
      _introFuture = _intro.forward();
      _loop.repeat();
    }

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

      Navigator.of(
        context,
      ).pushReplacement(MaterialPageRoute(builder: (_) => const HomeScreen()));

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
    _loop.dispose();
    _intro.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final taglineColor = theme.colorScheme.onSurfaceVariant.withValues(
      alpha: 0.62,
    );

    return Scaffold(
      backgroundColor: _ink,
      body: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.32),
            radius: 1.15,
            colors: [Color(0xFF0B1019), _ink],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const _Vignette(),
            SafeArea(
              child: Center(
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: AnimatedBuilder(
                      animation: _intro,
                      builder: (context, _) {
                        return Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Transform.translate(
                              offset: Offset(0, _markRise.value),
                              child: SizedBox(
                                width: 280,
                                height: 206,
                                child: Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    Center(
                                      child: Opacity(
                                        opacity: _bloom.value,
                                        child: Container(
                                          width: 240,
                                          height: 240,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            gradient: RadialGradient(
                                              colors: [
                                                _accent.withValues(alpha: 0.17),
                                                _accent.withValues(alpha: 0.05),
                                                Colors.transparent,
                                              ],
                                              stops: const [0.0, 0.5, 1.0],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                    Positioned(
                                      top: 40,
                                      left: 0,
                                      right: 0,
                                      child: Center(
                                        child: Opacity(
                                          opacity: _markFade.value,
                                          child: Transform.scale(
                                            scale: _markScale.value,
                                            child: Semantics(
                                              label: 'Waveform',
                                              image: true,
                                              child: _WaveformMark(
                                                motion: _loop,
                                              ),
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Transform.translate(
                              offset: Offset(0, _titleRise.value),
                              child: Opacity(
                                opacity: _titleFade.value,
                                child: const Text(
                                  'Waveform',
                                  style: TextStyle(
                                    fontFamily: 'Inter',
                                    fontSize: 38,
                                    fontWeight: FontWeight.w700,
                                    letterSpacing: -1.3,
                                    height: 1.0,
                                    color: Color(0xFFF7F8FA),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            Opacity(
                              opacity: _taglineFade.value,
                              child: Text(
                                'YOUR MUSIC, YOUR WAY',
                                style: TextStyle(
                                  fontFamily: 'Inter',
                                  fontSize: 10,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 3.2,
                                  color: taglineColor,
                                ),
                              ),
                            ),
                            const SizedBox(height: 46),
                            Opacity(
                              opacity: _loaderFade.value,
                              child: SizedBox(
                                height: 22,
                                child: Center(
                                  child: _error != null
                                      ? Text(
                                          'Setup error — opening app...',
                                          style: TextStyle(
                                            fontFamily: 'Inter',
                                            fontSize: 12,
                                            letterSpacing: 0.2,
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant
                                                .withValues(alpha: 0.7),
                                          ),
                                        )
                                      : _LoadingRail(
                                          motion: _loop,
                                          still: _still,
                                        ),
                                ),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Deepens the corners so the eye lands on the mark.
class _Vignette extends StatelessWidget {
  const _Vignette();

  @override
  Widget build(BuildContext context) {
    return const IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: RadialGradient(
            radius: 0.9,
            colors: [Color(0x00000000), Color(0x00000000), Color(0x66000000)],
            stops: [0.0, 0.55, 1.0],
          ),
        ),
      ),
    );
  }
}

/// The six-bar brand mark, animated as a slow equalizer, with a faint
/// reflection underneath.
class _WaveformMark extends StatelessWidget {
  final Animation<double> motion;

  const _WaveformMark({required this.motion});

  static const double _markWidth = 141;
  static const double _markHeight = 97;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: motion,
      builder: (context, _) {
        final t = motion.value;
        final mark = CustomPaint(
          size: const Size(_markWidth, _markHeight),
          painter: _MarkPainter(t: t),
        );

        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            mark,
            const SizedBox(height: 12),
            SizedBox(
              width: _markWidth,
              height: 34,
              child: ShaderMask(
                shaderCallback: (bounds) => const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0x38FFFFFF), Color(0x00FFFFFF)],
                ).createShader(bounds),
                blendMode: BlendMode.dstIn,
                child: ClipRect(
                  child: OverflowBox(
                    alignment: Alignment.topCenter,
                    minHeight: _markHeight,
                    maxHeight: _markHeight,
                    child: Transform.scale(scaleY: -1, child: mark),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _MarkPainter extends CustomPainter {
  final double t;

  const _MarkPainter({required this.t});

  /// Bar heights as a fraction of the tallest bar, measured from the official
  /// logo so the drawn mark matches it exactly at rest.
  static const List<double> _ratios = [0.253, 0.584, 1.0, 0.751, 0.418, 0.253];
  static const List<double> _phases = [0.02, 0.21, 0.44, 0.13, 0.33, 0.06];
  static const List<double> _amps = [0.16, 0.13, 0.09, 0.11, 0.14, 0.16];
  static const double _gapRatio = 0.55;

  static const LinearGradient _body = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [
      Color(0xFFFFFFFF),
      Color(0xFFF4F5F8),
      Color(0xFFD9DBE4),
      Color(0xFFA9ABB8),
    ],
    stops: [0.0, 0.18, 0.62, 1.0],
  );

  @override
  void paint(Canvas canvas, Size size) {
    const count = 6;
    final barWidth = size.width / (count + (count - 1) * _gapRatio);
    final step = barWidth * (1 + _gapRatio);
    final centerY = size.height / 2;
    final firstCenterX =
        (size.width - (count * barWidth + (count - 1) * barWidth * _gapRatio)) /
            2 +
        barWidth / 2;

    for (var i = 0; i < count; i++) {
      final wave = math.sin(2 * math.pi * (t + _phases[i]));
      final height = (size.height * _ratios[i] * (1 + _amps[i] * wave)).clamp(
        barWidth,
        size.height * 1.06,
      );
      final rect = RRect.fromRectAndRadius(
        Rect.fromCenter(
          center: Offset(firstCenterX + i * step, centerY),
          width: barWidth,
          height: height,
        ),
        Radius.circular(barWidth / 2),
      );

      canvas.drawRRect(
        rect,
        Paint()..shader = _body.createShader(rect.outerRect),
      );
    }
  }

  @override
  bool shouldRepaint(_MarkPainter oldDelegate) => oldDelegate.t != t;
}

/// A hairline track with a single glint sweeping across it.
class _LoadingRail extends StatelessWidget {
  final Animation<double> motion;
  final bool still;

  const _LoadingRail({required this.motion, required this.still});

  static const double _width = 132;
  static const double _height = 2;
  static const double _segment = 44;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: _width,
      height: _height,
      child: Stack(
        children: [
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.07),
                borderRadius: BorderRadius.circular(_height),
              ),
            ),
          ),
          AnimatedBuilder(
            animation: motion,
            builder: (context, _) {
              final eased = still
                  ? 0.5
                  : Curves.easeInOut.transform(motion.value);
              final fade = still
                  ? 1.0
                  : math.sin(math.pi * motion.value).clamp(0.0, 1.0);
              return Positioned(
                left: (_width - _segment) * eased,
                top: 0,
                bottom: 0,
                width: _segment,
                child: Opacity(
                  opacity: fade,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(_height),
                      gradient: LinearGradient(
                        colors: [
                          _SplashScreenState._accent.withValues(alpha: 0.0),
                          _SplashScreenState._accent.withValues(alpha: 0.9),
                          Colors.white.withValues(alpha: 0.85),
                          _SplashScreenState._accent.withValues(alpha: 0.0),
                        ],
                        stops: const [0.0, 0.38, 0.55, 1.0],
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

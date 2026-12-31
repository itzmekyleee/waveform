import 'dart:async';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/song_model.dart';
import '../services/scanner_service.dart';

/// Shared dark, frosted backdrop used by Now Playing, Lyrics and Up Next.
///
/// It layers a color wash over the pre-blurred album artwork and finishes with
/// a soft specular sheen and bottom shade so white content stays legible.
class GlassBackdrop extends StatelessWidget {
  final Color baseColor;
  final Widget? artwork;
  final bool bottomShade;

  const GlassBackdrop({
    super.key,
    required this.baseColor,
    this.artwork,
    this.bottomShade = true,
  });

  @override
  Widget build(BuildContext context) {
    final deep = Color.lerp(baseColor, const Color(0xFF05060B), 0.66)!;
    final glow = Color.lerp(baseColor, Colors.white, 0.12)!;

    return RepaintBoundary(
      child: Stack(
        fit: StackFit.expand,
        children: [
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  baseColor.withValues(alpha: 0.7),
                  deep,
                  const Color(0xFF05060A),
                ],
                stops: const [0.0, 0.58, 1.0],
              ),
            ),
          ),
          if (artwork != null)
            Positioned.fill(
              child: IgnorePointer(
                child: Opacity(opacity: 0.8, child: artwork),
              ),
            ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    center: const Alignment(-0.35, -0.68),
                    radius: 1.15,
                    colors: [
                      glow.withValues(alpha: 0.34),
                      baseColor.withValues(alpha: 0.1),
                      Colors.transparent,
                    ],
                    stops: const [0.0, 0.46, 1.0],
                  ),
                ),
              ),
            ),
          ),
          Positioned.fill(
            child: IgnorePointer(
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.white.withValues(alpha: 0.075),
                      Colors.white.withValues(alpha: 0.015),
                      Colors.black.withValues(alpha: 0.16),
                      Colors.black.withValues(alpha: bottomShade ? 0.46 : 0.24),
                    ],
                    stops: const [0.0, 0.26, 0.68, 1.0],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Translucent frosted panel that lets the blurred backdrop show through while
/// keeping content readable. Used for the lyrics, Up Next and queue surfaces.
class GlassPanel extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final BorderRadius borderRadius;
  final double blurSigma;
  final double tint;
  final bool shadow;

  const GlassPanel({
    super.key,
    required this.child,
    this.padding = EdgeInsets.zero,
    this.borderRadius = const BorderRadius.all(Radius.circular(24)),
    this.blurSigma = 18,
    this.tint = 0.24,
    this.shadow = true,
  });

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: borderRadius,
        boxShadow: shadow
            ? [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.34),
                  blurRadius: 30,
                  offset: const Offset(0, 14),
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: borderRadius,
        child: BackdropFilter(
          filter: ui.ImageFilter.blur(
            sigmaX: blurSigma,
            sigmaY: blurSigma,
            tileMode: TileMode.clamp,
          ),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: tint),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withValues(alpha: 0.115),
                  Colors.white.withValues(alpha: 0.035),
                  Colors.black.withValues(alpha: 0.1),
                ],
                stops: const [0.0, 0.42, 1.0],
              ),
              borderRadius: borderRadius,
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.16),
                width: 0.8,
              ),
            ),
            child: Padding(padding: padding, child: child),
          ),
        ),
      ),
    );
  }
}

/// Art-derived backdrop. Cached by song id so swiping does not re-decode.
class BlurredArtBackground extends StatefulWidget {
  final Song song;
  const BlurredArtBackground({super.key, required this.song});

  @override
  State<BlurredArtBackground> createState() => _BlurredArtBackgroundState();
}

class _BlurredArtBackgroundState extends State<BlurredArtBackground> {
  static const int _maxCacheEntries = 16;
  static final double _blurSigma = 40;

  static final Map<int, ui.Image> _blurCache = {};

  Future<ui.Image?>? _blurFuture;

  @override
  void initState() {
    super.initState();
    _loadBlur();
  }

  @override
  void didUpdateWidget(BlurredArtBackground oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.song.id != widget.song.id) {
      _loadBlur();
    }
  }

  void _loadBlur() {
    final cached = _blurCache[widget.song.id];
    if (cached != null) {
      _blurFuture = Future.value(cached);
      return;
    }
    _blurFuture = _renderBlur();
  }

  Future<ui.Image?> _renderBlur() async {
    final scanner = context.read<ScannerService>();
    final bytes = await _resolveArt(scanner);
    if (bytes == null || bytes.isEmpty) return null;

    final image = await _decode(bytes);
    if (image == null) return null;

    try {
      const width = 432;
      if (image.width <= 0) {
        image.dispose();
        return null;
      }
      final height = ((image.height * width) / image.width).round().clamp(
        1,
        432 * 4,
      );

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder);
      final paint = Paint()
        ..imageFilter = ui.ImageFilter.blur(
          sigmaX: _blurSigma,
          sigmaY: _blurSigma,
        )
        ..filterQuality = FilterQuality.low;
      canvas.drawImageRect(
        image,
        ui.Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        ui.Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
        paint,
      );
      final picture = recorder.endRecording();
      final blurred = await picture.toImage(width, height);
      picture.dispose();
      image.dispose();

      if (_blurCache.length >= _maxCacheEntries) {
        _blurCache.remove(_blurCache.keys.first)?.dispose();
      }
      _blurCache[widget.song.id] = blurred;
      return blurred;
    } catch (_) {
      image.dispose();
      return null;
    }
  }

  Future<ui.Image?> _decode(Uint8List bytes) {
    final completer = Completer<ui.Image?>();
    var errored = false;
    try {
      ui.decodeImageFromList(bytes, (image) {
        if (!errored && !completer.isCompleted) completer.complete(image);
      });
    } catch (_) {
      errored = true;
      if (!completer.isCompleted) completer.complete(null);
    }
    return completer.future;
  }

  Future<Uint8List?> _resolveArt(ScannerService scanner) async {
    final song = widget.song;
    final albumId = song.albumId;
    if (albumId != null && albumId > 0) {
      final art = await scanner.getAlbumArt(albumId, size: 1024);
      if (art != null && art.isNotEmpty) return art;
    }
    if (song.filePath.isNotEmpty) {
      final art = await scanner.getSongArtwork(
        song.filePath,
        contentUri: song.contentUri,
      );
      if (art != null && art.isNotEmpty) return art;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<ui.Image?>(
      future: _blurFuture,
      builder: (context, snapshot) {
        final img = snapshot.data;
        if (img == null) return const SizedBox.shrink();
        return RepaintBoundary(
          child: RawImage(image: img, fit: BoxFit.cover),
        );
      },
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../services/storage_service.dart';
import '../utils/constants.dart';
import 'app_toast.dart';
import 'confirm_dialog.dart';
import 'song_actions_sheet.dart';

String formatLyricsOffset(int offsetMs) {
  if (offsetMs == 0) return '0.0s';
  final sign = offsetMs > 0 ? '+' : '-';
  return '$sign${(offsetMs.abs() / 1000).toStringAsFixed(1)}s';
}

int clampLyricsOffset(int offsetMs) {
  return offsetMs
      .clamp(-AppConstants.lyricsMaxOffsetMs, AppConstants.lyricsMaxOffsetMs)
      .toInt();
}

double clampLyricsFontSize(double size) {
  return size
      .clamp(AppConstants.lyricsMinFontSize, AppConstants.lyricsMaxFontSize)
      .toDouble();
}

class LyricsFontSizeSlider extends StatelessWidget {
  final double value;
  final ValueChanged<double> onChanged;

  const LyricsFontSizeSlider({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = clampLyricsFontSize(value);
    const min = AppConstants.lyricsMinFontSize;
    const max = AppConstants.lyricsMaxFontSize;

    void step(int delta) {
      final next = clampLyricsFontSize(size + delta);
      if ((next - size).abs() < 0.001) return;
      HapticFeedback.selectionClick();
      onChanged(next);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Text size',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const Spacer(),
            Text(
              '${size.round()} pt',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: scheme.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 2),
        Row(
          children: [
            IconButton(
              onPressed: size > min ? () => step(-1) : null,
              tooltip: 'Smaller lyrics',
              icon: const Icon(Icons.text_decrease_rounded, size: 20),
              visualDensity: VisualDensity.compact,
            ),
            Expanded(
              child: Slider(
                value: size,
                min: min,
                max: max,
                divisions: (max - min).round(),
                label: '${size.round()} pt',
                onChanged: (next) {
                  HapticFeedback.selectionClick();
                  onChanged(clampLyricsFontSize(next));
                },
              ),
            ),
            IconButton(
              onPressed: size < max ? () => step(1) : null,
              tooltip: 'Larger lyrics',
              icon: const Icon(Icons.text_increase_rounded, size: 20),
              visualDensity: VisualDensity.compact,
            ),
          ],
        ),
      ],
    );
  }
}

class LyricsTimingControl extends StatelessWidget {
  final int offsetMs;
  final ValueChanged<int> onChanged;

  const LyricsTimingControl({
    super.key,
    required this.offsetMs,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final value = clampLyricsOffset(offsetMs);

    void apply(int next, {bool haptic = true}) {
      final clamped = clampLyricsOffset(next);
      if (clamped == value) return;
      if (haptic) HapticFeedback.selectionClick();
      onChanged(clamped);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Text(
              'Timing offset',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: scheme.onSurface,
              ),
            ),
            const Spacer(),
            Text(
              formatLyricsOffset(value),
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: scheme.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
          ),
          child: Slider(
            key: const ValueKey('lyrics_offset_slider'),
            value: value.toDouble(),
            min: -AppConstants.lyricsMaxOffsetMs.toDouble(),
            max: AppConstants.lyricsMaxOffsetMs.toDouble(),
            divisions: 240,
            label: formatLyricsOffset(value),
            onChanged: (next) => apply(next.round(), haptic: false),
          ),
        ),
        const SizedBox(height: 4),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (label, delta) in const [
              ('-10s', -10000),
              ('-1s', -1000),
              ('-0.1s', -100),
              ('Reset', 0),
              ('+0.1s', 100),
              ('+1s', 1000),
              ('+10s', 10000),
            ])
              _TimingChip(
                label: label,
                selected: delta == 0 ? value == 0 : false,
                onTap: delta == 0 ? () => apply(0) : () => apply(value + delta),
              ),
          ],
        ),
        const SizedBox(height: 10),
        Text(
          'Positive values delay the lyrics. Use +10s, +1s, or the slider '
          'for songs with a long intro.',
          style: TextStyle(
            fontSize: 11.5,
            height: 1.35,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _TimingChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _TimingChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(11),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: 0.16)
                : scheme.onSurface.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.35)
                  : scheme.onSurface.withValues(alpha: 0.08),
              width: 0.7,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: selected ? scheme.primary : scheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}

Future<void> showLyricsControlsSheet(
  BuildContext context, {
  required bool hasSyncedLyrics,
  required double fontSize,
  required int offsetMs,
  required ValueChanged<double> onFontSizeChanged,
  required ValueChanged<int> onOffsetChanged,
}) {
  return showGlassBottomSheet(
    context,
    builder: (_) => _LyricsControlsSheet(
      hasSyncedLyrics: hasSyncedLyrics,
      initialFontSize: fontSize,
      initialOffsetMs: offsetMs,
      onFontSizeChanged: onFontSizeChanged,
      onOffsetChanged: onOffsetChanged,
    ),
  );
}

class _LyricsControlsSheet extends StatefulWidget {
  final bool hasSyncedLyrics;
  final double initialFontSize;
  final int initialOffsetMs;
  final ValueChanged<double> onFontSizeChanged;
  final ValueChanged<int> onOffsetChanged;

  const _LyricsControlsSheet({
    required this.hasSyncedLyrics,
    required this.initialFontSize,
    required this.initialOffsetMs,
    required this.onFontSizeChanged,
    required this.onOffsetChanged,
  });

  @override
  State<_LyricsControlsSheet> createState() => _LyricsControlsSheetState();
}

class _LyricsControlsSheetState extends State<_LyricsControlsSheet> {
  late double _fontSize;
  late int _offsetMs;

  @override
  void initState() {
    super.initState();
    _fontSize = clampLyricsFontSize(widget.initialFontSize);
    _offsetMs = clampLyricsOffset(widget.initialOffsetMs);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888);

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.1),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: accent.withValues(alpha: isDark ? 0.26 : 0.18),
                    width: 0.6,
                  ),
                ),
                child: Icon(Icons.tune_rounded, size: 22, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LYRICS',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.8,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Timing & text size',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.hasSyncedLyrics && _offsetMs != 0)
                TextButton(
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    setState(() => _offsetMs = 0);
                    widget.onOffsetChanged(0);
                  },
                  style: TextButton.styleFrom(
                    foregroundColor: scheme.primary,
                    visualDensity: VisualDensity.compact,
                  ),
                  child: const Text('Reset'),
                ),
            ],
          ),
          const SizedBox(height: 18),
          LyricsFontSizeSlider(
            value: _fontSize,
            onChanged: (value) {
              setState(() => _fontSize = value);
              widget.onFontSizeChanged(value);
            },
          ),
          if (widget.hasSyncedLyrics) ...[
            const SizedBox(height: 16),
            Divider(
              height: 1,
              thickness: 0.6,
              color: scheme.onSurface.withValues(alpha: 0.08),
            ),
            const SizedBox(height: 16),
            LyricsTimingControl(
              offsetMs: _offsetMs,
              onChanged: (value) {
                setState(() => _offsetMs = value);
                widget.onOffsetChanged(value);
              },
            ),
          ],
        ],
      ),
    );
  }
}

Future<void> showLyricsPreferencesSheet(
  BuildContext context, {
  VoidCallback? onChanged,
}) {
  final storage = context.read<StorageService>();
  return showGlassBottomSheet(
    context,
    builder: (_) =>
        _LyricsPreferencesSheet(storage: storage, onChanged: onChanged),
  );
}

class _LyricsPreferencesSheet extends StatefulWidget {
  final StorageService storage;
  final VoidCallback? onChanged;

  const _LyricsPreferencesSheet({required this.storage, this.onChanged});

  @override
  State<_LyricsPreferencesSheet> createState() =>
      _LyricsPreferencesSheetState();
}

class _LyricsPreferencesSheetState extends State<_LyricsPreferencesSheet> {
  late double _fontSize;
  late int _cacheCount;
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    _fontSize = widget.storage.lyricsFontSize;
    _cacheCount = widget.storage.lyricsCacheCount;
  }

  Future<void> _clearCache() async {
    if (_clearing || _cacheCount == 0) return;
    final confirmed = await showWaveformConfirmDialog(
      context,
      title: 'Clear saved lyrics?',
      message:
          'This removes $_cacheCount cached lyrics from this device. Sidecar '
          '.lrc files stay untouched and lyrics can be fetched again later.',
      confirmLabel: 'Clear lyrics',
      destructive: true,
    );
    if (!confirmed || !mounted) return;
    setState(() => _clearing = true);
    try {
      await widget.storage.clearLyricsCache();
      if (!mounted) return;
      setState(() {
        _clearing = false;
        _cacheCount = widget.storage.lyricsCacheCount;
      });
      widget.onChanged?.call();
      showAppToast(
        context,
        'Saved lyrics cleared',
        icon: Icons.delete_sweep_rounded,
        severity: ToastSeverity.success,
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _clearing = false);
      showAppToast(
        context,
        'Could not clear saved lyrics',
        icon: Icons.error_outline_rounded,
        severity: ToastSeverity.error,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final accent = const Color(0xFF5BB8A6);

    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 4, 18, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.1),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: accent.withValues(alpha: isDark ? 0.26 : 0.18),
                    width: 0.6,
                  ),
                ),
                child: const Icon(
                  Icons.lyrics_rounded,
                  size: 22,
                  color: Color(0xFF5BB8A6),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'LYRICS',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.8,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Lyrics preferences',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        letterSpacing: -0.2,
                        color: scheme.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          LyricsFontSizeSlider(
            value: _fontSize,
            onChanged: (value) {
              setState(() => _fontSize = value);
              widget.storage.setLyricsFontSize(value);
              widget.onChanged?.call();
            },
          ),
          const SizedBox(height: 14),
          Divider(
            height: 1,
            thickness: 0.6,
            color: scheme.onSurface.withValues(alpha: 0.08),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Icon(
                Icons.offline_pin_rounded,
                size: 20,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Saved lyrics',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _cacheCount == 0
                          ? 'Nothing cached yet'
                          : '$_cacheCount track${_cacheCount == 1 ? '' : 's'} saved for offline use',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              TextButton(
                onPressed: _clearing || _cacheCount == 0 ? null : _clearCache,
                style: TextButton.styleFrom(
                  foregroundColor: scheme.error,
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(_clearing ? 'Clearing…' : 'Clear'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

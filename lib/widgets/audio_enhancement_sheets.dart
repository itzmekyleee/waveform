import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/player_provider.dart';
import '../utils/constants.dart';
import 'song_actions_sheet.dart';

/// Bottom sheet for adjusting playback speed and pitch.
Future<void> showSpeedPitchSheet(BuildContext context) {
  return showGlassBottomSheet(
    context,
    builder: (_) => const _SpeedPitchSheet(),
  );
}

/// Bottom sheet for choosing the crossfade duration between tracks.
Future<void> showCrossfadeSheet(BuildContext context) {
  return showGlassBottomSheet(
    context,
    builder: (_) => const _CrossfadeSheet(),
  );
}

String formatPlaybackSpeed(double speed) {
  final rounded = (speed * 100).round() / 100;
  final text = rounded == rounded.roundToDouble()
      ? rounded.toStringAsFixed(0)
      : rounded.toStringAsFixed(2).replaceFirst(RegExp(r'0+$'), '');
  return '$text×';
}

String formatPitchSemitones(double pitch) {
  final semitones = (12 * math.log(pitch) / math.ln2).round();
  if (semitones == 0) return 'Normal';
  final sign = semitones > 0 ? '+' : '';
  return '$sign$semitones st';
}

String formatCrossfadeLabel(int seconds) {
  if (seconds <= 0) return 'Off';
  return '$seconds sec';
}

class _SpeedPitchSheet extends StatelessWidget {
  const _SpeedPitchSheet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final player = context.watch<PlayerProvider>();
    final speed = player.playbackSpeed.clamp(0.5, 2.0).toDouble();
    final pitch = player.pitch.clamp(0.5, 2.0).toDouble();
    final semitones = (12 * math.log(pitch) / math.ln2).round().clamp(-12, 12);
    final accent = isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888);
    final supportsPitch = player.supportsAudioEffects;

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
                child: Icon(Icons.speed_rounded, size: 22, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'PLAYBACK',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.8,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Speed & pitch',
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
              TextButton(
                onPressed: () {
                  HapticFeedback.lightImpact();
                  player.setPlaybackSpeed(1.0);
                  player.setPitch(1.0);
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
          _SheetControlTitle(
            icon: Icons.play_arrow_rounded,
            label: 'Speed',
            value: formatPlaybackSpeed(speed),
          ),
          Slider(
            value: speed,
            min: 0.5,
            max: 2.0,
            divisions: 30,
            label: formatPlaybackSpeed(speed),
            onChanged: (value) {
              HapticFeedback.selectionClick();
              player.setPlaybackSpeed(value);
            },
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '0.5×',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                  ),
                ),
                Text(
                  '2×',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final option in const [0.75, 1.0, 1.25, 1.5, 2.0])
                _QuickValueChip(
                  label: formatPlaybackSpeed(option),
                  selected: (speed - option).abs() < 0.01,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    player.setPlaybackSpeed(option);
                  },
                ),
            ],
          ),
          const SizedBox(height: 22),
          _SheetControlTitle(
            icon: Icons.music_note_rounded,
            label: 'Pitch',
            value: supportsPitch ? formatPitchSemitones(pitch) : 'Android only',
          ),
          Slider(
            value: supportsPitch ? semitones.toDouble() : 0.0,
            min: -12,
            max: 12,
            divisions: 24,
            label: formatPitchSemitones(pitch),
            onChanged: supportsPitch
                ? (value) {
                    HapticFeedback.selectionClick();
                    final semitone = value.round();
                    final factor = math.pow(2, semitone / 12).toDouble();
                    player.setPitch(factor);
                  }
                : null,
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  '-12 st',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                  ),
                ),
                Text(
                  '+12 st',
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
                  ),
                ),
              ],
            ),
          ),
          if (!supportsPitch) ...[
            const SizedBox(height: 8),
            Text(
              'Pitch shifting is available on Android devices.',
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.85),
              ),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            'Speed and pitch stay active for every track you play.',
            style: TextStyle(
              fontSize: 12,
              height: 1.35,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.8),
            ),
          ),
        ],
      ),
    );
  }
}

class _CrossfadeSheet extends StatelessWidget {
  const _CrossfadeSheet();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final player = context.watch<PlayerProvider>();
    final selected = player.crossfadeSeconds;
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
                child: Icon(
                  Icons.compare_arrows_rounded,
                  size: 22,
                  color: accent,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'TRANSITIONS',
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 1.8,
                        color: accent,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      'Crossfade',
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
          const SizedBox(height: 12),
          Text(
            'Fade out the end of the current track and fade in the next one. '
            'Choose off for instant track changes.',
            style: TextStyle(
              fontSize: 12.5,
              height: 1.4,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.88),
            ),
          ),
          const SizedBox(height: 14),
          for (final option in AppConstants.crossfadeSecondsOptions)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: _CrossfadeOption(
                seconds: option,
                selected: selected == option,
                onTap: () {
                  HapticFeedback.lightImpact();
                  player.setCrossfadeSeconds(option);
                  Navigator.of(context).pop();
                },
              ),
            ),
        ],
      ),
    );
  }
}

class _CrossfadeOption extends StatelessWidget {
  final int seconds;
  final bool selected;
  final VoidCallback onTap;

  const _CrossfadeOption({
    required this.seconds,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary.withValues(alpha: isDark ? 0.18 : 0.1)
                : (isDark
                      ? Colors.white.withValues(alpha: 0.04)
                      : Colors.black.withValues(alpha: 0.03)),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected
                  ? scheme.primary.withValues(alpha: 0.4)
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.06)
                        : Colors.black.withValues(alpha: 0.05)),
              width: selected ? 1.0 : 0.6,
            ),
          ),
          child: Row(
            children: [
              Icon(
                seconds == 0 ? Icons.bolt_rounded : Icons.graphic_eq_rounded,
                size: 19,
                color: selected ? scheme.primary : scheme.onSurfaceVariant,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      seconds == 0 ? 'Off' : '$seconds seconds',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w600,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      seconds == 0
                          ? 'Tracks change immediately with no fade'
                          : 'Fade out and fade in over $seconds seconds',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
              if (selected)
                Icon(
                  Icons.check_circle_rounded,
                  size: 21,
                  color: scheme.primary,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SheetControlTitle extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _SheetControlTitle({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4),
      child: Row(
        children: [
          Icon(icon, size: 17, color: scheme.onSurfaceVariant),
          const SizedBox(width: 7),
          Text(
            label,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: scheme.onSurface,
            ),
          ),
          const Spacer(),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              value,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _QuickValueChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _QuickValueChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary
                : (isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.04)),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? scheme.onPrimary : scheme.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }
}

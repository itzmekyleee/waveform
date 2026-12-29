import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../providers/player_provider.dart';
import '../theme/tokens.dart';
import '../utils/equalizer_presets.dart';

class EqualizerScreen extends StatefulWidget {
  const EqualizerScreen({super.key});

  static Future<void> open(BuildContext context) {
    return Navigator.of(context).push(
      PageRouteBuilder(
        transitionDuration: AppDuration.page,
        reverseTransitionDuration: AppDuration.page,
        pageBuilder: (_, _, _) => const EqualizerScreen(),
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
      ),
    );
  }

  @override
  State<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends State<EqualizerScreen> {
  bool _refreshRequested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_refreshRequested) {
      _refreshRequested = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        context.read<PlayerProvider>().refreshEqualizerDevice();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final player = context.watch<PlayerProvider>();
    final accent = isDark ? const Color(0xFF9FB0E8) : const Color(0xFF314888);

    return Scaffold(
      backgroundColor: scheme.surface,
      body: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 8, 14, 0),
              child: Row(
                children: [
                  IconButton(
                    onPressed: () => Navigator.of(context).maybePop(),
                    tooltip: 'Back',
                    icon: Icon(
                      Icons.arrow_back_rounded,
                      color: scheme.onSurface,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Equalizer',
                          style: TextStyle(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.3,
                            color: scheme.onSurface,
                          ),
                        ),
                        const SizedBox(height: 1),
                        Text(
                          player.supportsAudioEffects
                              ? (player.equalizerEnabled
                                    ? '${player.equalizerPreset} • Active'
                                    : 'Off • ${player.equalizerPreset}')
                              : 'Not available on this device',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: player.equalizerEnabled
                                ? accent
                                : scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (player.supportsAudioEffects)
                    TextButton(
                      onPressed: () {
                        HapticFeedback.lightImpact();
                        player.selectEqualizerPreset(EqualizerCurve.flatName);
                      },
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.primary,
                        visualDensity: VisualDensity.compact,
                      ),
                      child: const Text('Reset'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: player.supportsAudioEffects
                  ? _buildEqualizerBody(context, theme, player, accent)
                  : _buildUnsupportedBody(context, theme),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildUnsupportedBody(BuildContext context, ThemeData theme) {
    final scheme = theme.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 76,
              height: 76,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.onSurfaceVariant.withValues(alpha: 0.08),
              ),
              child: Icon(
                Icons.equalizer_rounded,
                size: 34,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 18),
            Text(
              'Equalizer unavailable',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'The graphic equalizer uses Android audio effects. It works on '
              'Android devices; on other platforms playback continues with '
              'your presets saved for later.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13,
                height: 1.4,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEqualizerBody(
    BuildContext context,
    ThemeData theme,
    PlayerProvider player,
    Color accent,
  ) {
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final gains = player.equalizerGains;
    final frequencies = player.equalizerFrequencies;
    final minDb = player.equalizerMinDb;
    final maxDb = player.equalizerMaxDb;
    final isCustom = player.equalizerPreset == EqualizerCurve.customName;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 36),
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      children: [
        _EqualizerCard(
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.16 : 0.1),
                  borderRadius: BorderRadius.circular(13),
                  border: Border.all(
                    color: accent.withValues(alpha: isDark ? 0.26 : 0.18),
                    width: 0.6,
                  ),
                ),
                child: Icon(Icons.equalizer_rounded, size: 22, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Graphic equalizer',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        letterSpacing: -0.1,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      player.equalizerEnabled
                          ? 'Shaping the sound of every track'
                          : 'Turn on to use the selected curve',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant.withValues(alpha: 0.85),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _EqualizerSwitch(
                value: player.equalizerEnabled,
                onChanged: (value) {
                  HapticFeedback.lightImpact();
                  player.setEqualizerEnabled(value);
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        _SectionHeading(label: 'Presets'),
        const SizedBox(height: 10),
        SizedBox(
          height: 36,
          child: ListView(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            children: [
              if (isCustom) ...[
                _PresetChip(
                  label: EqualizerCurve.customName,
                  selected: true,
                  onTap: null,
                ),
                const SizedBox(width: 8),
              ],
              for (final preset in EqualizerCurve.presetNames) ...[
                _PresetChip(
                  label: preset,
                  selected: !isCustom && player.equalizerPreset == preset,
                  onTap: () {
                    HapticFeedback.lightImpact();
                    player.selectEqualizerPreset(preset);
                  },
                ),
                if (preset != EqualizerCurve.presetNames.last)
                  const SizedBox(width: 8),
              ],
            ],
          ),
        ),
        const SizedBox(height: 22),
        _SectionHeading(
          label: 'Bands',
          trailing:
              '${frequencies.length} bands • ${minDb.round()} to +${maxDb.round()} dB',
        ),
        const SizedBox(height: 10),
        if (!player.equalizerDeviceReady) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
            decoration: BoxDecoration(
              color: accent.withValues(alpha: isDark ? 0.1 : 0.07),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline_rounded, size: 16, color: accent),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Showing standard bands. Start a track to match this '
                    'device’s equalizer.',
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.3,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => player.refreshEqualizerDevice(),
                  style: TextButton.styleFrom(
                    foregroundColor: scheme.primary,
                    visualDensity: VisualDensity.compact,
                    minimumSize: const Size(0, 30),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text(
                    'Refresh',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
        _EqualizerCard(
          padding: const EdgeInsets.fromLTRB(8, 16, 8, 14),
          child: _buildBands(
            context,
            theme,
            player,
            gains,
            frequencies,
            minDb,
            maxDb,
          ),
        ),
        const SizedBox(height: 14),
        Text(
          'Adjust a band to create a custom curve. Presets are mapped onto '
          'the equalizer bands built into your device.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 12,
            height: 1.4,
            color: scheme.onSurfaceVariant.withValues(alpha: 0.85),
          ),
        ),
      ],
    );
  }

  Widget _buildBands(
    BuildContext context,
    ThemeData theme,
    PlayerProvider player,
    List<double> gains,
    List<double> frequencies,
    double minDb,
    double maxDb,
  ) {
    final count = math.min(gains.length, frequencies.length);
    final divisions = math.max(1, ((maxDb - minDb) * 2).round());

    Widget bandAt(int index) {
      final frequency = frequencies[index];
      final gain = gains[index].clamp(minDb, maxDb).toDouble();
      return _BandColumn(
        frequency: frequency,
        gain: gain,
        minDb: minDb,
        maxDb: maxDb,
        divisions: divisions,
        active: player.equalizerEnabled,
        onChanged: (value) => player.setEqualizerBandGain(index, value),
      );
    }

    if (count > 5) {
      return SizedBox(
        height: 196,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 6),
          itemCount: count,
          separatorBuilder: (_, _) => const SizedBox(width: 4),
          itemBuilder: (_, index) => SizedBox(width: 52, child: bandAt(index)),
        ),
      );
    }

    return SizedBox(
      height: 196,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [for (var i = 0; i < count; i++) Expanded(child: bandAt(i))],
      ),
    );
  }
}

class _BandColumn extends StatelessWidget {
  final double frequency;
  final double gain;
  final double minDb;
  final double maxDb;
  final int divisions;
  final bool active;
  final ValueChanged<double> onChanged;

  const _BandColumn({
    required this.frequency,
    required this.gain,
    required this.minDb,
    required this.maxDb,
    required this.divisions,
    required this.active,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final gainLabel = gain.abs() < 0.05
        ? '0'
        : '${gain > 0 ? '+' : ''}${gain.toStringAsFixed(1)}';

    return Column(
      children: [
        Text(
          '$gainLabel dB',
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w600,
            color: active ? scheme.primary : scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Expanded(
          child: RotatedBox(
            quarterTurns: 3,
            child: SliderTheme(
              data: SliderTheme.of(context).copyWith(
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(
                  enabledThumbRadius: 7.5,
                ),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 15),
                activeTrackColor: scheme.primary,
                inactiveTrackColor: scheme.onSurfaceVariant.withValues(
                  alpha: 0.16,
                ),
                thumbColor: scheme.primary,
                overlayColor: scheme.primary.withValues(alpha: 0.16),
              ),
              child: Slider(
                value: gain,
                min: minDb,
                max: maxDb,
                divisions: divisions,
                onChanged: (value) {
                  HapticFeedback.selectionClick();
                  onChanged(value);
                },
              ),
            ),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          EqualizerCurve.formatFrequency(frequency),
          style: TextStyle(
            fontSize: 10.5,
            fontWeight: FontWeight.w500,
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  final String label;
  final String? trailing;

  const _SectionHeading({required this.label, this.trailing});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Container(
          width: 3,
          height: 11,
          decoration: BoxDecoration(
            color: scheme.primary.withValues(alpha: 0.85),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 7),
        Text(
          label.toUpperCase(),
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            letterSpacing: 1.1,
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (trailing != null) ...[
          const Spacer(),
          Text(
            trailing!,
            style: TextStyle(
              fontSize: 11,
              color: scheme.onSurfaceVariant.withValues(alpha: 0.75),
            ),
          ),
        ],
      ],
    );
  }
}

class _EqualizerCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;

  const _EqualizerCard({
    required this.child,
    this.padding = const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final radius = BorderRadius.circular(18);

    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF131419) : Colors.white,
        borderRadius: radius,
        border: Border.all(
          color: isDark
              ? Colors.white.withValues(alpha: 0.07)
              : Colors.black.withValues(alpha: 0.06),
          width: 0.7,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.32 : 0.05),
            blurRadius: 18,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(padding: padding, child: child),
    );
  }
}

class _PresetChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  const _PresetChip({required this.label, required this.selected, this.onTap});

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
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: selected
                ? scheme.primary
                : (isDark
                      ? Colors.white.withValues(alpha: 0.06)
                      : Colors.black.withValues(alpha: 0.04)),
            borderRadius: BorderRadius.circular(999),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: scheme.primary.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : null,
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

class _EqualizerSwitch extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;

  const _EqualizerSwitch({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Semantics(
      toggled: value,
      child: GestureDetector(
        onTap: () => onChanged(!value),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 240),
          curve: Curves.easeOutCubic,
          width: 50,
          height: 30,
          padding: const EdgeInsets.all(2),
          decoration: BoxDecoration(
            color: value
                ? scheme.primary
                : (isDark ? const Color(0xFF2B2C31) : const Color(0xFFE3E3E8)),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: value
                  ? scheme.primary
                  : (isDark
                        ? Colors.white.withValues(alpha: 0.08)
                        : Colors.black.withValues(alpha: 0.06)),
              width: 0.6,
            ),
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 240),
            curve: Curves.easeOutCubic,
            alignment: value ? Alignment.centerRight : Alignment.centerLeft,
            child: Container(
              width: 25,
              height: 25,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: Colors.black.withValues(alpha: 0.22),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

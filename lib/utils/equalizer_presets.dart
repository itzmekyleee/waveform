import 'dart:math' as math;

/// One named equalizer curve. [anchorGains] holds gains in dB at
/// [EqualizerCurve.anchorFrequencies].
class EqualizerPreset {
  final String name;
  final List<double> anchorGains;

  const EqualizerPreset(this.name, this.anchorGains);
}

/// Equalizer presets and helpers for mapping curves onto whatever bands the
/// device's Android equalizer exposes.
class EqualizerCurve {
  EqualizerCurve._();

  static const String flatName = 'Flat';
  static const String customName = 'Custom';

  /// Standard ten-band anchor frequencies (Hz) used by the presets.
  static const List<double> anchorFrequencies = [
    31.25,
    62.5,
    125,
    250,
    500,
    1000,
    2000,
    4000,
    8000,
    16000,
  ];

  /// Bands shown before the device equalizer reports its real layout.
  static const List<double> fallbackFrequencies = [60, 230, 910, 3600, 14000];

  static const List<EqualizerPreset> presets = [
    EqualizerPreset(flatName, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0]),
    EqualizerPreset('Bass Boost', [7, 6, 5, 3, 1, 0, 0, 0, 0, 0]),
    EqualizerPreset('Bass Cut', [-5, -4, -3, -2, 0, 0, 0, 0, 0, 0]),
    EqualizerPreset('Treble Boost', [0, 0, 0, 0, 0, 0, 1, 3, 5, 6]),
    EqualizerPreset('Vocal', [-3, -2, -1, 1, 3, 4, 4, 2, 0, -1]),
    EqualizerPreset('Rock', [4, 3, 2, 0, -1, 0, 2, 4, 5, 5]),
    EqualizerPreset('Pop', [-1, 1, 2, 3, 2, 0, -1, 1, 2, 3]),
    EqualizerPreset('Jazz', [3, 2, 1, 2, -1, -1, 0, 2, 3, 4]),
    EqualizerPreset('Classical', [4, 3, 2, 0, -1, -1, 0, 2, 3, 4]),
    EqualizerPreset('Electronic', [4, 4, 2, 0, 0, -1, 2, 4, 5, 5]),
    EqualizerPreset('Hip-Hop', [6, 5, 3, 1, 0, 0, 1, 2, 3, 3]),
    EqualizerPreset('Acoustic', [3, 2, 1, 0, 2, 2, 3, 3, 2, 1]),
  ];

  static List<String> get presetNames =>
      presets.map((preset) => preset.name).toList(growable: false);

  static EqualizerPreset presetByName(String name) {
    for (final preset in presets) {
      if (preset.name == name) return preset;
    }
    return presets.first;
  }

  /// Interpolates a curve at [frequency] using the nearest points in
  /// [frequencies]/[gains]. Interpolation is linear in log-frequency space.
  static double interpolateAt(
    double frequency,
    List<double> frequencies,
    List<double> gains,
  ) {
    if (frequencies.isEmpty || gains.isEmpty) return 0.0;
    final count = math.min(frequencies.length, gains.length);
    if (count == 1) return gains.first;
    if (frequency <= frequencies.first) return gains.first;
    if (frequency >= frequencies[count - 1]) return gains[count - 1];
    for (var i = 0; i < count - 1; i++) {
      final f0 = frequencies[i];
      final f1 = frequencies[i + 1];
      if (frequency >= f0 && frequency <= f1) {
        final g0 = gains[i];
        final g1 = gains[i + 1];
        if (f1 <= f0 || f0 <= 0 || f1 <= 0) return g0;
        final t =
            (math.log(frequency) - math.log(f0)) /
            (math.log(f1) - math.log(f0));
        return g0 + (g1 - g0) * t;
      }
    }
    return gains[count - 1];
  }

  static List<double> gainsForPreset(
    String presetName,
    List<double> frequencies, {
    double minDb = -12.0,
    double maxDb = 12.0,
  }) {
    final preset = presetByName(presetName);
    return [
      for (final frequency in frequencies)
        interpolateAt(
          frequency,
          anchorFrequencies,
          preset.anchorGains,
        ).clamp(minDb, maxDb).toDouble(),
    ];
  }

  /// Re-maps a curve from one set of band frequencies to another.
  static List<double> mapGains({
    required List<double> fromFrequencies,
    required List<double> fromGains,
    required List<double> toFrequencies,
    double minDb = -12.0,
    double maxDb = 12.0,
  }) {
    if (fromFrequencies.isEmpty || fromGains.isEmpty) {
      return List<double>.filled(toFrequencies.length, 0.0);
    }
    return [
      for (final frequency in toFrequencies)
        interpolateAt(
          frequency,
          fromFrequencies,
          fromGains,
        ).clamp(minDb, maxDb).toDouble(),
    ];
  }

  static String formatFrequency(double hz) {
    if (hz >= 1000) {
      final khz = hz / 1000;
      return khz >= 10
          ? '${khz.toStringAsFixed(0)}k'
          : '${khz.toStringAsFixed(1).replaceFirst(RegExp(r'\.0$'), '')}k';
    }
    return hz.round().toString();
  }
}

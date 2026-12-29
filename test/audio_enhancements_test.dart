import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:waveform/services/replay_gain_service.dart';
import 'package:waveform/utils/equalizer_presets.dart';

void main() {
  group('EqualizerCurve', () {
    test('flat preset produces zero gains on any bands', () {
      final gains = EqualizerCurve.gainsForPreset(
        EqualizerCurve.flatName,
        EqualizerCurve.fallbackFrequencies,
      );
      expect(gains, everyElement(0.0));
      expect(gains.length, EqualizerCurve.fallbackFrequencies.length);
    });

    test('bass boost lifts lows more than highs', () {
      final gains = EqualizerCurve.gainsForPreset(
        'Bass Boost',
        EqualizerCurve.anchorFrequencies,
      );
      expect(gains.first, greaterThan(4));
      expect(gains.last, 0.0);
    });

    test('clamps gains to the requested range', () {
      final gains = EqualizerCurve.gainsForPreset(
        'Bass Boost',
        EqualizerCurve.fallbackFrequencies,
        minDb: -3,
        maxDb: 4,
      );
      expect(gains.every((g) => g >= -3 && g <= 4), isTrue);
      expect(gains.reduce((a, b) => a > b ? a : b), 4);
    });

    test('interpolates custom curves onto new band frequencies', () {
      final mapped = EqualizerCurve.mapGains(
        fromFrequencies: const [60, 1000, 14000],
        fromGains: const [6, 0, -3],
        toFrequencies: const [60, 1000, 14000, 8000],
      );
      expect(mapped[0], closeTo(6, 0.001));
      expect(mapped[1], closeTo(0, 0.001));
      expect(mapped[2], closeTo(-3, 0.001));
      expect(mapped[3], lessThan(0));
      expect(mapped[3], greaterThan(-3));
    });

    test('formats frequencies compactly', () {
      expect(EqualizerCurve.formatFrequency(60), '60');
      expect(EqualizerCurve.formatFrequency(910), '910');
      expect(EqualizerCurve.formatFrequency(3600), '3.6k');
      expect(EqualizerCurve.formatFrequency(14000), '14k');
    });
  });

  group('ReplayGainService', () {
    test('parses ID3 TXXX and Vorbis track gain tags', () {
      expect(
        ReplayGainService.parseGainText(
          'TXXX\u0000REPLAYGAIN_TRACK_GAIN\u0000\u0000-6.52 dB',
        ),
        closeTo(-6.52, 0.001),
      );
      expect(
        ReplayGainService.parseGainText('REPLAYGAIN_TRACK_GAIN=+3.25 dB'),
        closeTo(3.25, 0.001),
      );
      expect(
        ReplayGainService.parseGainText('replaygain_track_gain=1,5 dB'),
        closeTo(1.5, 0.001),
      );
    });

    test('falls back to album gain and ignores missing tags', () {
      expect(
        ReplayGainService.parseGainText('REPLAYGAIN_ALBUM_GAIN=-2.10 dB'),
        closeTo(-2.1, 0.001),
      );
      expect(
        ReplayGainService.parseGainText('REPLAYGAIN_TRACK_PEAK=0.98'),
        isNull,
      );
      expect(ReplayGainService.parseGainText('no tags here'), isNull);
    });

    test('parses raw latin1 tag bytes', () {
      final bytes = latin1.encode(
        'REPLAYGAIN_TRACK_GAIN\u0000+2.75 dB',
      );
      expect(ReplayGainService.parseGainBytes(bytes), closeTo(2.75, 0.001));
    });
  });
}

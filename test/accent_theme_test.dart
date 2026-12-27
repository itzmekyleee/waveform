import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:waveform/theme/app_theme.dart';

void main() {
  group('AppTheme.accentTone', () {
    test('keeps already legible colors untouched', () {
      const accent = Color(0xFF60A5FA);
      expect(
        AppTheme.accentTone(accent, isDark: true).toARGB32(),
        accent.toARGB32(),
      );
      const deep = Color(0xFF2563EB);
      expect(
        AppTheme.accentTone(deep, isDark: false).toARGB32(),
        deep.toARGB32(),
      );
    });

    test('lightens dark colors on dark surfaces', () {
      final toned = AppTheme.accentTone(
        const Color(0xFF101010),
        isDark: true,
      );
      expect(toned.computeLuminance(), greaterThanOrEqualTo(0.215));
    });

    test('darkens bright colors on light surfaces', () {
      final toned = AppTheme.accentTone(
        const Color(0xFFFDE047),
        isDark: false,
      );
      expect(toned.computeLuminance(), lessThanOrEqualTo(0.185));
    });
  });

  group('AppTheme.withAccent', () {
    test('replaces accent roles and picks readable foregrounds', () {
      const accent = Color(0xFFF472B6);
      final dark = AppTheme.withAccent(
        AppTheme.darkTheme.colorScheme,
        accent,
      );
      expect(dark.primary, AppTheme.accentTone(accent, isDark: true));
      expect(dark.onPrimary.computeLuminance(), lessThan(0.2));
      expect(dark.secondary, isNot(AppTheme.darkTheme.colorScheme.secondary));

      final light = AppTheme.withAccent(
        AppTheme.lightTheme.colorScheme,
        accent,
      );
      expect(light.primary, AppTheme.accentTone(accent, isDark: false));
      expect(light.onPrimary.computeLuminance(), greaterThan(0.8));
    });
  });
}

import 'package:flutter/material.dart';
import '../services/storage_service.dart';

class ThemeProvider extends ChangeNotifier {
  final StorageService _storage;
  ThemeMode _themeMode = ThemeMode.dark;
  Color? _accentColor;

  ThemeProvider(this._storage) {
    _loadTheme();
  }

  ThemeMode get themeMode => _themeMode;

  /// User-picked accent color, or null to follow the current album art.
  Color? get accentColor => _accentColor;

  void _loadTheme() {
    final mode = _storage.themeMode;
    switch (mode) {
      case 'light':
        _themeMode = ThemeMode.light;
        break;
      case 'dark':
        _themeMode = ThemeMode.dark;
        break;
      default:
        _themeMode = ThemeMode.system;
    }
    final accentValue = _storage.accentColorValue;
    _accentColor = accentValue == null ? null : Color(accentValue);
    notifyListeners();
  }

  void reloadFromStorage() => _loadTheme();

  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();
    switch (mode) {
      case ThemeMode.light:
        await _storage.setThemeMode('light');
        break;
      case ThemeMode.dark:
        await _storage.setThemeMode('dark');
        break;
      case ThemeMode.system:
        await _storage.setThemeMode('system');
        break;
    }
  }

  Future<void> setAccentColor(Color? color) async {
    if (_accentColor?.toARGB32() == color?.toARGB32()) return;
    _accentColor = color;
    notifyListeners();
    await _storage.setAccentColorValue(color?.toARGB32());
  }
}

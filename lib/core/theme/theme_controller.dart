import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The colour of buttons and highlights, picked in Me > Appearance.
enum AppAccent {
  classic('ক্লাছিক', 'Classic', Color(0xFF111111), Color(0xFFF2F0EA)),
  tea('চাহ সেউজীয়া', 'Tea green', Color(0xFF1E6B3C), Color(0xFF8FD3A6)),
  river('নদী নীলা', 'River blue', Color(0xFF1B5E8C), Color(0xFF8EC5EC)),
  gamosa('গামোচা ৰঙা', 'Gamosa red', Color(0xFFA4262C), Color(0xFFF2A7A3)),
  muga('মুগা সোণালী', 'Muga gold', Color(0xFF8A5A00), Color(0xFFE8C16A));

  const AppAccent(this.as, this.en, this.day, this.night);
  final String as;
  final String en;

  /// Shade used in light mode, and the lighter shade used in dark mode.
  final Color day;
  final Color night;
}

/// Remembers whether the reader chose light, dark, or "follow the phone",
/// and which colour they like.
class ThemeController extends ChangeNotifier {
  static const _key = 'theme_mode';
  static const _accentKey = 'theme_accent';
  ThemeMode _mode = ThemeMode.system;
  ThemeMode get mode => _mode;
  AppAccent _accent = AppAccent.classic;
  AppAccent get accent => _accent;

  Future<void> load() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_key);
    _mode = ThemeMode.values.firstWhere((m) => m.name == saved, orElse: () => ThemeMode.system);
    final colour = prefs.getString(_accentKey);
    _accent = AppAccent.values.firstWhere((a) => a.name == colour, orElse: () => AppAccent.classic);
    notifyListeners();
  }

  Future<void> setMode(ThemeMode mode) async {
    _mode = mode;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, mode.name);
  }

  Future<void> setAccent(AppAccent accent) async {
    _accent = accent;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_accentKey, accent.name);
  }
}

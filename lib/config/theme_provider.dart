// lib/config/theme_provider.dart
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

// Correspondance couleur accent
const Map<String, Color> kAccentColors = {
  'blue': Color.fromARGB(255, 107, 151, 227),
  'purple': Color(0xFFBF5AF2),
  'green': Color(0xFF30D158),
  'red': Color(0xFFFF375F),
  'orange': Color(0xFFFF9F0A),
};

class ThemeProvider extends ChangeNotifier {
  ThemeMode _themeMode = ThemeMode.dark;
  Color _accentColor = kAccentColors['blue']!;
  double _fontSize = 1.0;
  String _language = 'fr';
  bool _loaded = false;

  ThemeMode get themeMode => _themeMode;
  Color get accentColor => _accentColor;
  double get fontSize => _fontSize;
  String get language => _language;
  bool get loaded => _loaded;

  Future<void> loadFromSupabase() async {
    try {
      final userId = Supabase.instance.client.auth.currentUser?.id;
      if (userId == null) return;

      final data = await Supabase.instance.client
          .from('profiles')
          .select('theme_mode, accent_color, font_size, language')
          .eq('id', userId)
          .single();

      _applyPreferences(
        themeMode: data['theme_mode'] ?? 'dark',
        accentColor: data['accent_color'] ?? 'blue',
        fontSize: (data['font_size'] ?? 1.0).toDouble(),
        language: data['language'] ?? 'fr',
      );
      _loaded = true;
      notifyListeners();
    } catch (_) {}
  }

  void _applyPreferences({
    required String themeMode,
    required String accentColor,
    required double fontSize,
    required String language,
  }) {
    switch (themeMode) {
      case 'light':
        _themeMode = ThemeMode.light;
        break;
      case 'system':
        _themeMode = ThemeMode.system;
        break;
      default:
        _themeMode = ThemeMode.dark;
    }
    _accentColor = kAccentColors[accentColor] ?? kAccentColors['blue']!;
    _fontSize = fontSize;
    _language = language;
  }

  // Appelé depuis ThemesScreen après sauvegarde
  void updateTheme({
    required String themeMode,
    required String accentColor,
    required double fontSize,
    required String language,
  }) {
    _applyPreferences(
      themeMode: themeMode,
      accentColor: accentColor,
      fontSize: fontSize,
      language: language,
    );
    notifyListeners();
  }
}

// InheritedWidget pour accéder au provider depuis n'importe où
class ThemeProviderScope extends InheritedWidget {
  final ThemeProvider provider;

  const ThemeProviderScope({
    super.key,
    required this.provider,
    required super.child,
  });

  static ThemeProvider? of(BuildContext context) {
    return context
        .dependOnInheritedWidgetOfExactType<ThemeProviderScope>()
        ?.provider;
  }

  @override
  bool updateShouldNotify(ThemeProviderScope old) => provider != old.provider;
}

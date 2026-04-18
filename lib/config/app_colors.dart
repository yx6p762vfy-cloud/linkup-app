// lib/config/app_colors.dart
//
// Centralise toutes les couleurs de fond de l'app.
// Utilise AppColors.scaffold(context) au lieu de Color.fromARGB(255, 33, 33, 33)
// Utilise AppColors.surface(context) pour les cards/containers

import 'package:flutter/material.dart';
import 'theme_provider.dart';

class AppColors {
  AppColors._();

  // ── Couleurs dark (défaut) ─────────────────────────────────
  static const _darkScaffold = Color.fromARGB(255, 18, 18, 28);
  static const _darkSurface = Color.fromARGB(255, 33, 33, 33);
  static const _darkCard = Color(0xFF1A1A2E);
  static const _darkBorder = Color(0x1AFFFFFF); // white 10%

  // ── Couleurs light (fond sable clair chaleureux) ───────────
  static const _lightScaffold = Color(0xFFEAD9C4); // sable clair principal
  static const _lightSurface = Color(0xFFE0CBB0); // sable surface
  static const _lightCard = Color(0xFFD4BA99); // sable cards
  static const _lightBorder = Color(0x33000000); // black 20%

  // ── Accesseurs contextuels ─────────────────────────────────
  static bool _isDark(BuildContext context) {
    final provider = ThemeProviderScope.of(context);
    if (provider != null) {
      switch (provider.themeMode) {
        case ThemeMode.light:
          return false;
        case ThemeMode.dark:
          return true;
        case ThemeMode.system:
          return MediaQuery.platformBrightnessOf(context) == Brightness.dark;
      }
    }
    return true; // défaut dark
  }

  static Color scaffold(BuildContext context) =>
      _isDark(context) ? _darkScaffold : _lightScaffold;

  static Color surface(BuildContext context) =>
      _isDark(context) ? _darkSurface : _lightSurface;

  static Color card(BuildContext context) =>
      _isDark(context) ? _darkCard : _lightCard;

  static Color border(BuildContext context) =>
      _isDark(context) ? _darkBorder : _lightBorder;

  static Color text(BuildContext context) =>
      _isDark(context) ? Colors.white : const Color(0xFF1A1209);

  static Color textSecondary(BuildContext context) => _isDark(context)
      ? Colors.white.withOpacity(0.45)
      : const Color(0xFF1A1209).withOpacity(0.5);

  // Overlay glassmorphique — plus sombre en light pour contraster sur le beige
  static Color glassOverlay(BuildContext context) => _isDark(context)
      ? Colors.white.withOpacity(0.05)
      : Colors.black.withOpacity(0.12);

  static Color glassBorder(BuildContext context) => _isDark(context)
      ? Colors.white.withOpacity(0.1)
      : Colors.black.withOpacity(0.22);

  // Icône standard (back, search, notif, menu...)
  static Color icon(BuildContext context) =>
      _isDark(context) ? Colors.white : const Color(0xFF1A1209);

  // Icône secondaire (chevron, placeholder...)
  static Color iconSecondary(BuildContext context) => _isDark(context)
      ? Colors.white.withOpacity(0.45)
      : const Color(0xFF1A1209).withOpacity(0.4);

  // Fond input / champ de texte
  static Color inputFill(BuildContext context) => _isDark(context)
      ? Colors.white.withOpacity(0.07)
      : Colors.black.withOpacity(0.06);

  static Color inputBorder(BuildContext context) => _isDark(context)
      ? Colors.white.withOpacity(0.12)
      : Colors.black.withOpacity(0.15);

  // Hint text
  static Color hint(BuildContext context) => _isDark(context)
      ? Colors.white.withOpacity(0.35)
      : Colors.black.withOpacity(0.35);

  // Couleur d'accent depuis le provider
  static Color accent(BuildContext context) =>
      ThemeProviderScope.of(context)?.accentColor ??
      const Color.fromARGB(255, 107, 151, 227);
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';
import '../../config/theme_provider.dart';

class ThemesScreen extends StatefulWidget {
  const ThemesScreen({super.key});

  @override
  State<ThemesScreen> createState() => _ThemesScreenState();
}

class _ThemesScreenState extends State<ThemesScreen> {
  final _supabase = Supabase.instance.client;
  String get _userId => _supabase.auth.currentUser!.id;

  // Préférences
  String _themeMode = 'dark'; // dark | light | system
  String _accentColor = 'blue'; // blue | purple | green | red | orange
  double _fontSize = 1.0; // 0.8 | 1.0 | 1.2
  String _language = 'fr'; // fr | en
  bool _isSaving = false;

  final Map<String, Color> _accentColors = {
    'blue': const Color.fromARGB(255, 107, 151, 227),
    'purple': const Color(0xFFBF5AF2),
    'green': const Color(0xFF30D158),
    'red': const Color(0xFFFF375F),
    'orange': const Color(0xFFFF9F0A),
  };

  final Map<String, String> _accentLabels = {
    'blue': 'Bleu',
    'purple': 'Violet',
    'green': 'Vert',
    'red': 'Rouge',
    'orange': 'Orange',
  };

  @override
  void initState() {
    super.initState();
    _loadPreferences();
  }

  Future<void> _loadPreferences() async {
    try {
      final data = await _supabase
          .from('profiles')
          .select('theme_mode, accent_color, font_size, language')
          .eq('id', _userId)
          .single();
      if (mounted) {
        setState(() {
          _themeMode = data['theme_mode'] ?? 'dark';
          _accentColor = data['accent_color'] ?? 'blue';
          _fontSize = (data['font_size'] ?? 1.0).toDouble();
          _language = data['language'] ?? 'fr';
        });
      }
    } catch (_) {}
  }

  Future<void> _savePreferences() async {
    setState(() => _isSaving = true);
    HapticFeedback.lightImpact();
    try {
      await _supabase
          .from('profiles')
          .update({
            'theme_mode': _themeMode,
            'accent_color': _accentColor,
            'font_size': _fontSize,
            'language': _language,
          })
          .eq('id', _userId);
      if (mounted) {
        // Notifier le ThemeProvider pour appliquer immédiatement
        final provider = ThemeProviderScope.of(context);
        provider?.updateTheme(
          themeMode: _themeMode,
          accentColor: _accentColor,
          fontSize: _fontSize,
          language: _language,
        );
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Préférences enregistrées ✓'),
            backgroundColor: const Color(0xFF30D158).withOpacity(0.9),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            margin: const EdgeInsets.all(16),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur : $e'),
            backgroundColor: Colors.red.withOpacity(0.9),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            margin: const EdgeInsets.all(16),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 33, 33, 33),
      body: Column(
        children: [
          // AppBar
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withOpacity(0.08),
                      ),
                      child: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  const Text(
                    'Thèmes',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),

          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 28, 16, 40),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // ── Mode d'affichage ────────────────────────
                  _SectionTitle(label: 'MODE D\'AFFICHAGE'),
                  const SizedBox(height: 12),
                  _GlassCard(
                    child: Column(
                      children: [
                        _ThemeModeOption(
                          icon: Icons.dark_mode_rounded,
                          label: 'Sombre',
                          subtitle: 'Fond noir, idéal la nuit',
                          selected: _themeMode == 'dark',
                          color: const Color(0xFF5E5CE6),
                          onTap: () => setState(() => _themeMode = 'dark'),
                          isLast: false,
                        ),
                        _ThemeModeOption(
                          icon: Icons.light_mode_rounded,
                          label: 'Clair',
                          subtitle: 'Fond blanc, idéal en journée',
                          selected: _themeMode == 'light',
                          color: const Color(0xFFFFD60A),
                          onTap: () => setState(() => _themeMode = 'light'),
                          isLast: false,
                        ),
                        _ThemeModeOption(
                          icon: Icons.phone_android_rounded,
                          label: 'Système',
                          subtitle: 'Suit les réglages de ton téléphone',
                          selected: _themeMode == 'system',
                          color: const Color.fromARGB(255, 107, 151, 227),
                          onTap: () => setState(() => _themeMode = 'system'),
                          isLast: true,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 28),

                  // ── Couleur d'accent ────────────────────────
                  _SectionTitle(label: 'COULEUR D\'ACCENT'),
                  const SizedBox(height: 12),
                  _GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Personnalise la couleur principale de l\'app',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.5),
                              fontSize: 13,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: _accentColors.entries.map((entry) {
                              final isSelected = _accentColor == entry.key;
                              return GestureDetector(
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  setState(() => _accentColor = entry.key);
                                },
                                child: Column(
                                  children: [
                                    AnimatedContainer(
                                      duration: const Duration(
                                        milliseconds: 200,
                                      ),
                                      width: 46,
                                      height: 46,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: entry.value,
                                        border: Border.all(
                                          color: isSelected
                                              ? Colors.white
                                              : Colors.transparent,
                                          width: 3,
                                        ),
                                        boxShadow: isSelected
                                            ? [
                                                BoxShadow(
                                                  color: entry.value
                                                      .withOpacity(0.5),
                                                  blurRadius: 12,
                                                  spreadRadius: 2,
                                                ),
                                              ]
                                            : null,
                                      ),
                                      child: isSelected
                                          ? const Icon(
                                              Icons.check_rounded,
                                              color: Colors.white,
                                              size: 20,
                                            )
                                          : null,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      _accentLabels[entry.key]!,
                                      style: TextStyle(
                                        color: isSelected
                                            ? Colors.white
                                            : Colors.white.withOpacity(0.4),
                                        fontSize: 11,
                                        fontWeight: isSelected
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 28),

                  // ── Taille de police ────────────────────────
                  _SectionTitle(label: 'TAILLE DE POLICE'),
                  const SizedBox(height: 12),
                  _GlassCard(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        children: [
                          // Aperçu
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(12),
                              color: Colors.white.withOpacity(0.05),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.08),
                              ),
                            ),
                            child: Text(
                              'Aperçu du texte avec cette taille',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.85),
                                fontSize: 14 * _fontSize,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(height: 20),
                          Row(
                            children: [
                              Text(
                                'A',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.4),
                                  fontSize: 12,
                                ),
                              ),
                              Expanded(
                                child: SliderTheme(
                                  data: SliderTheme.of(context).copyWith(
                                    activeTrackColor:
                                        _accentColors[_accentColor],
                                    inactiveTrackColor: Colors.white
                                        .withOpacity(0.1),
                                    thumbColor: Colors.white,
                                    overlayColor: _accentColors[_accentColor]!
                                        .withOpacity(0.2),
                                  ),
                                  child: Slider(
                                    value: _fontSize,
                                    min: 0.8,
                                    max: 1.2,
                                    divisions: 2,
                                    onChanged: (v) =>
                                        setState(() => _fontSize = v),
                                  ),
                                ),
                              ),
                              Text(
                                'A',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.4),
                                  fontSize: 20,
                                ),
                              ),
                            ],
                          ),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: ['Petite', 'Normale', 'Grande']
                                .map(
                                  (l) => Text(
                                    l,
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.3),
                                      fontSize: 11,
                                    ),
                                  ),
                                )
                                .toList(),
                          ),
                        ],
                      ),
                    ),
                  ),

                  const SizedBox(height: 28),

                  // ── Langue ───────────────────────────────────
                  _SectionTitle(label: 'LANGUE'),
                  const SizedBox(height: 12),
                  _GlassCard(
                    child: Column(
                      children: [
                        _LangOption(
                          flag: '🇫🇷',
                          label: 'Français',
                          selected: _language == 'fr',
                          onTap: () => setState(() => _language = 'fr'),
                          isLast: false,
                        ),
                        _LangOption(
                          flag: '🇬🇧',
                          label: 'English',
                          selected: _language == 'en',
                          onTap: () => setState(() => _language = 'en'),
                          isLast: true,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 32),

                  // ── Bouton Enregistrer ───────────────────────
                  GestureDetector(
                    onTap: _isSaving ? null : _savePreferences,
                    child: Container(
                      width: double.infinity,
                      height: 52,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: const LinearGradient(
                          colors: [
                            Color.fromARGB(255, 0, 0, 2),
                            Color.fromARGB(255, 107, 151, 227),
                            Color.fromARGB(255, 0, 0, 2),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: _isSaving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(
                                color: Colors.white,
                                strokeWidth: 2.5,
                              ),
                            )
                          : const Text(
                              'Enregistrer',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Widgets utilitaires ───────────────────────────────────────
class _SectionTitle extends StatelessWidget {
  final String label;
  const _SectionTitle({required this.label});
  @override
  Widget build(BuildContext context) => Text(
    label,
    style: TextStyle(
      color: Colors.white.withOpacity(0.4),
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.2,
    ),
  );
}

class _GlassCard extends StatelessWidget {
  final Widget child;
  const _GlassCard({required this.child});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: Colors.white.withOpacity(0.05),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: child,
      ),
    ),
  );
}

class _ThemeModeOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  final bool isLast;
  const _ThemeModeOption({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.selected,
    required this.color,
    required this.onTap,
    required this.isLast,
  });
  @override
  Widget build(BuildContext context) => Column(
    children: [
      GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          color: Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: color.withOpacity(0.15),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.4),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? color : Colors.transparent,
                  border: Border.all(
                    color: selected ? color : Colors.white.withOpacity(0.3),
                    width: 2,
                  ),
                ),
                child: selected
                    ? const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 14,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
      if (!isLast)
        Divider(color: Colors.white.withOpacity(0.07), height: 1, indent: 74),
    ],
  );
}

class _LangOption extends StatelessWidget {
  final String flag;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool isLast;
  const _LangOption({
    required this.flag,
    required this.label,
    required this.selected,
    required this.onTap,
    required this.isLast,
  });
  @override
  Widget build(BuildContext context) => Column(
    children: [
      GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          color: Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Text(flag, style: const TextStyle(fontSize: 28)),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected
                      ? const Color.fromARGB(255, 107, 151, 227)
                      : Colors.transparent,
                  border: Border.all(
                    color: selected
                        ? const Color.fromARGB(255, 107, 151, 227)
                        : Colors.white.withOpacity(0.3),
                    width: 2,
                  ),
                ),
                child: selected
                    ? const Icon(
                        Icons.check_rounded,
                        color: Colors.white,
                        size: 14,
                      )
                    : null,
              ),
            ],
          ),
        ),
      ),
      if (!isLast)
        Divider(color: Colors.white.withOpacity(0.07), height: 1, indent: 74),
    ],
  );
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';
import '../main_screen.dart';

// ── Mots disponibles pour les 3 mots mystère ─────────────────
const List<String> _availableWords = [
  'Ambitieux',
  'Mystérieux',
  'Drôle',
  'Créatif',
  'Loyal',
  'Passionné',
  'Libre',
  'Intense',
  'Doux',
  'Rebelle',
  'Curieux',
  'Audacieux',
  'Sincère',
  'Rêveur',
  'Déterminé',
  'Élégant',
  'Sauvage',
  'Sage',
  'Discret',
  'Solaire',
  'Complexe',
  'Unique',
  'Nostalgique',
  'Puissant',
  'Sensible',
];

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen>
    with TickerProviderStateMixin {
  final _nameController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _phraseController = TextEditingController();

  bool _isLoading = false;
  bool _obscurePassword = true;
  int _currentStep = 0;

  final List<String> _selectedWords = [];
  String _seriesTitle = '';
  bool _isGenerating = false;

  late AnimationController _bgController;
  late AnimationController _fadeController;
  late AnimationController _slideController;
  late Animation<double> _fadeAnim;
  late Animation<Offset> _slideAnim;

  final _supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);
    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _slideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 500),
    );
    _fadeAnim = CurvedAnimation(parent: _fadeController, curve: Curves.easeOut);
    _slideAnim = Tween<Offset>(begin: const Offset(0.08, 0), end: Offset.zero)
        .animate(
          CurvedAnimation(parent: _slideController, curve: Curves.easeOutCubic),
        );
    _fadeController.forward();
    _slideController.forward();
  }

  void _animateToNext() {
    _slideController.reset();
    _slideController.forward();
    _fadeController.reset();
    _fadeController.forward();
  }

  void _nextStep() async {
    if (_currentStep == 0) {
      if (_nameController.text.trim().isEmpty ||
          _emailController.text.trim().isEmpty ||
          _passwordController.text.isEmpty) {
        _showError('Remplis tous les champs');
        return;
      }
      if (_passwordController.text.length < 6) {
        _showError('Mot de passe trop court (min. 6)');
        return;
      }
    }
    if (_currentStep == 1) {
      if (_selectedWords.length < 3) {
        _showError('Choisis exactement 3 mots');
        return;
      }
    }
    if (_currentStep == 2) {
      if (_phraseController.text.trim().isEmpty) {
        _showError('Écris ta phrase mystérieuse');
        return;
      }
      await _generateSeriesTitle();
    }
    if (_currentStep == 3) {
      await _createAccount();
      return;
    }

    setState(() => _currentStep++);
    _animateToNext();
  }

  Future<void> _generateSeriesTitle() async {
    setState(() => _isGenerating = true);
    // Génération locale basée sur les mots et la phrase
    await Future.delayed(const Duration(milliseconds: 800));
    final templates = [
      'L\'${_selectedWords[0].toLowerCase()} qui change tout',
      '${_nameController.text.trim()} : Saison 1',
      'Le monde selon ${_selectedWords[1].toLowerCase()}',
      'Chroniques d\'un esprit ${_selectedWords[0].toLowerCase()}',
      'La série que personne n\'attendait',
      '${_selectedWords[0]} & ${_selectedWords[2].toLowerCase()} : l\'origine',
      'Épisode 1 : ${_phraseController.text.trim().split(' ').take(4).join(' ')}...',
    ];
    final idx =
        (_selectedWords[0].length + _phraseController.text.length) %
        templates.length;
    _seriesTitle = templates[idx];
    if (mounted) setState(() => _isGenerating = false);
  }

  Future<void> _createAccount() async {
    setState(() => _isLoading = true);
    try {
      final res = await _supabase.auth.signUp(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      final userId = res.user?.id;
      if (userId == null) throw Exception('Erreur création compte');

      await _supabase.from('profiles').upsert({
        'id': userId,
        'name': _nameController.text.trim(),
        'email': _emailController.text.trim(),
        'three_words': _selectedWords,
        'mystery_phrase': _phraseController.text.trim(),
        'series_title': _seriesTitle,
        'sparks_balance': 100,
        'xp': 0,
        'mystery_level': 0,
        'followers': [],
        'following': [],
        'is_online': true,
      });

      if (mounted) {
        Navigator.pushReplacement(
          context,
          MaterialPageRoute(builder: (_) => const MainScreen()),
        );
      }
    } on AuthException catch (e) {
      _showError(e.message);
    } catch (e) {
      _showError(e.toString());
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg, style: const TextStyle(color: Colors.white)),
        backgroundColor: Colors.red.withOpacity(0.85),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  @override
  void dispose() {
    _bgController.dispose();
    _fadeController.dispose();
    _slideController.dispose();
    _nameController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _phraseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 33, 33, 33),
      resizeToAvoidBottomInset: true,
      body: AnimatedBuilder(
        animation: _bgController,
        builder: (_, child) => Stack(
          children: [
            Positioned(
              top: -120,
              right: -100,
              child: Container(
                width: 320,
                height: 320,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Color.lerp(
                        const Color.fromARGB(
                          255,
                          107,
                          151,
                          227,
                        ).withOpacity(0.18),
                        const Color.fromARGB(
                          255,
                          135,
                          107,
                          227,
                        ).withOpacity(0.22),
                        _bgController.value,
                      )!,
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: -100,
              left: -80,
              child: Container(
                width: 280,
                height: 280,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      Color.lerp(
                        const Color.fromARGB(
                          255,
                          135,
                          107,
                          227,
                        ).withOpacity(0.12),
                        const Color.fromARGB(
                          255,
                          107,
                          151,
                          227,
                        ).withOpacity(0.16),
                        _bgController.value,
                      )!,
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            child!,
          ],
        ),
        child: SafeArea(
          child: Column(
            children: [
              // ── Header progress ──────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () {
                        if (_currentStep > 0) {
                          setState(() => _currentStep--);
                          _animateToNext();
                        } else {
                          Navigator.pop(context);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: Colors.white.withOpacity(0.08),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.12),
                          ),
                        ),
                        child: Icon(
                          Icons.arrow_back_ios_new_rounded,
                          color: Colors.white.withOpacity(0.9),
                          size: 16,
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Row(
                        children: List.generate(
                          4,
                          (i) => Expanded(
                            child: Container(
                              height: 3,
                              margin: EdgeInsets.only(right: i < 3 ? 4 : 0),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(2),
                                color: i <= _currentStep
                                    ? const Color.fromARGB(255, 107, 151, 227)
                                    : Colors.white.withOpacity(0.12),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 16),
                    Text(
                      '${_currentStep + 1}/4',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.35),
                        fontSize: 12,
                      ),
                    ),
                  ],
                ),
              ),

              // ── Contenu étape ────────────────────────────
              Expanded(
                child: FadeTransition(
                  opacity: _fadeAnim,
                  child: SlideTransition(
                    position: _slideAnim,
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 32, 24, 16),
                      child: _buildCurrentStep(),
                    ),
                  ),
                ),
              ),

              // ── Bouton continuer ────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
                child: GestureDetector(
                  onTap: (_isLoading || _isGenerating) ? null : _nextStep,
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
                    child: (_isLoading || _isGenerating)
                        ? const SizedBox(
                            width: 22,
                            height: 22,
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2.5,
                            ),
                          )
                        : Text(
                            _currentStep == 3
                                ? 'Lancer mon histoire 🚀'
                                : 'Continuer →',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentStep() {
    switch (_currentStep) {
      case 0:
        return _buildStep0();
      case 1:
        return _buildStep1();
      case 2:
        return _buildStep2();
      case 3:
        return _buildStep3();
      default:
        return const SizedBox();
    }
  }

  // ── Étape 0 : Infos de base ──────────────────────────────
  Widget _buildStep0() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('👤', style: TextStyle(fontSize: 48)),
      const SizedBox(height: 16),
      const Text(
        'Qui es-tu ?',
        style: TextStyle(
          color: Colors.white,
          fontSize: 28,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        'Les bases, avant l\'aventure',
        style: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 14),
      ),
      const SizedBox(height: 32),
      _GlassField(
        controller: _nameController,
        hint: 'Ton prénom',
        icon: Icons.person_outline_rounded,
      ),
      const SizedBox(height: 10),
      _GlassField(
        controller: _emailController,
        hint: 'Email',
        icon: Icons.mail_outline_rounded,
        keyboardType: TextInputType.emailAddress,
      ),
      const SizedBox(height: 10),
      _GlassField(
        controller: _passwordController,
        hint: 'Mot de passe (min. 6)',
        icon: Icons.lock_outline_rounded,
        obscureText: _obscurePassword,
        onToggleObscure: () =>
            setState(() => _obscurePassword = !_obscurePassword),
      ),
      const SizedBox(height: 20),
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            'Déjà un compte ? ',
            style: TextStyle(
              color: Colors.white.withOpacity(0.45),
              fontSize: 13,
            ),
          ),
          GestureDetector(
            onTap: () => Navigator.pop(context),
            child: const Text(
              'Se connecter',
              style: TextStyle(
                color: Color.fromARGB(255, 107, 151, 227),
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    ],
  );

  // ── Étape 1 : 3 mots ────────────────────────────────────
  Widget _buildStep1() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('✨', style: TextStyle(fontSize: 48)),
      const SizedBox(height: 16),
      const Text(
        'En 3 mots,\nc\'est toi.',
        style: TextStyle(
          color: Colors.white,
          fontSize: 28,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          height: 1.2,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        'Ces mots forgeront ton identité mystérieuse',
        style: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 14),
      ),
      const SizedBox(height: 24),

      if (_selectedWords.isNotEmpty) ...[
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: _selectedWords
              .map(
                (w) => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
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
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        w,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 6),
                      GestureDetector(
                        onTap: () {
                          setState(() => _selectedWords.remove(w));
                          HapticFeedback.lightImpact();
                        },
                        child: Icon(
                          Icons.close_rounded,
                          color: Colors.white.withOpacity(0.7),
                          size: 14,
                        ),
                      ),
                    ],
                  ),
                ),
              )
              .toList(),
        ),
        const SizedBox(height: 16),
      ],

      Text(
        '${_selectedWords.length}/3 sélectionnés',
        style: TextStyle(
          color: _selectedWords.length == 3
              ? const Color.fromARGB(255, 107, 151, 227)
              : Colors.white.withOpacity(0.35),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 16),

      Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _availableWords.map((word) {
          final selected = _selectedWords.contains(word);
          return GestureDetector(
            onTap: () {
              HapticFeedback.lightImpact();
              if (selected) {
                setState(() => _selectedWords.remove(word));
              } else if (_selectedWords.length < 3)
                setState(() => _selectedWords.add(word));
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                color: selected ? null : Colors.white.withOpacity(0.07),
                gradient: selected
                    ? const LinearGradient(
                        colors: [
                          Color.fromARGB(255, 0, 0, 2),
                          Color.fromARGB(255, 107, 151, 227),
                          Color.fromARGB(255, 0, 0, 2),
                        ],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      )
                    : null,
                border: Border.all(
                  color: selected
                      ? Colors.transparent
                      : Colors.white.withOpacity(0.12),
                ),
              ),
              child: Text(
                word,
                style: TextStyle(
                  color: selected
                      ? Colors.white
                      : Colors.white.withOpacity(0.7),
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    ],
  );

  // ── Étape 2 : Phrase mystérieuse ─────────────────────────
  Widget _buildStep2() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      const Text('🌑', style: TextStyle(fontSize: 48)),
      const SizedBox(height: 16),
      const Text(
        'Ta phrase\nmystérieuse.',
        style: TextStyle(
          color: Colors.white,
          fontSize: 28,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          height: 1.2,
        ),
      ),
      const SizedBox(height: 6),
      Text(
        'Une phrase qui donne envie de te découvrir',
        style: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 14),
      ),
      const SizedBox(height: 32),
      ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: Colors.white.withOpacity(0.07),
              border: Border.all(color: Colors.white.withOpacity(0.12)),
            ),
            child: TextField(
              controller: _phraseController,
              maxLines: 4,
              maxLength: 120,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 15,
                height: 1.5,
              ),
              decoration: InputDecoration(
                hintText:
                    'Ex: "Je suis l\'histoire que personne n\'a encore lue..."',
                hintStyle: TextStyle(
                  color: Colors.white.withOpacity(0.25),
                  fontSize: 13,
                  height: 1.5,
                ),
                border: InputBorder.none,
                isDense: true,
                counterStyle: TextStyle(
                  color: Colors.white.withOpacity(0.25),
                  fontSize: 11,
                ),
              ),
            ),
          ),
        ),
      ),
      const SizedBox(height: 20),
      Text(
        'Besoin d\'inspiration ?',
        style: TextStyle(
          color: Colors.white.withOpacity(0.35),
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
      const SizedBox(height: 10),
      ...[
        '"Je construis en silence ce que les autres admirent à voix haute"',
        '"Mon histoire n\'a pas encore de titre"',
        '"Je suis à la fois le mystère et la réponse"',
      ].map(
        (ex) => GestureDetector(
          onTap: () {
            setState(() => _phraseController.text = ex.replaceAll('"', ''));
            HapticFeedback.lightImpact();
          },
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(12),
              color: Colors.white.withOpacity(0.04),
              border: Border.all(color: Colors.white.withOpacity(0.08)),
            ),
            child: Text(
              ex,
              style: TextStyle(
                color: Colors.white.withOpacity(0.5),
                fontSize: 13,
                fontStyle: FontStyle.italic,
              ),
            ),
          ),
        ),
      ),
    ],
  );

  // ── Étape 3 : Révélation titre de série ──────────────────
  Widget _buildStep3() => Column(
    crossAxisAlignment: CrossAxisAlignment.center,
    children: [
      const SizedBox(height: 10),
      const Text('🎬', style: TextStyle(fontSize: 64)),
      const SizedBox(height: 24),
      const Text(
        'Ton histoire\na un titre.',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white,
          fontSize: 28,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
          height: 1.2,
        ),
      ),
      const SizedBox(height: 8),
      Text(
        'L\'IA a lu entre tes mots',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white.withOpacity(0.4), fontSize: 14),
      ),
      const SizedBox(height: 36),

      // Carte titre
      ClipRRect(
        borderRadius: BorderRadius.circular(24),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(24),
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(0.1),
                  Colors.white.withOpacity(0.03),
                ],
              ),
              border: Border.all(
                color: const Color.fromARGB(
                  255,
                  107,
                  151,
                  227,
                ).withOpacity(0.35),
              ),
            ),
            child: Column(
              children: [
                Text(
                  'SÉRIE',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.4),
                    fontSize: 11,
                    letterSpacing: 3,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  '"$_seriesTitle"',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    letterSpacing: -0.3,
                    height: 1.3,
                  ),
                ),
                const SizedBox(height: 20),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  alignment: WrapAlignment.center,
                  children: _selectedWords
                      .map(
                        (w) => Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 5,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(20),
                            color: Colors.white.withOpacity(0.08),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.15),
                            ),
                          ),
                          child: Text(
                            w,
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.7),
                              fontSize: 12,
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
        ),
      ),

      const SizedBox(height: 20),

      // Preview profil mystère
      ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            color: Colors.white.withOpacity(0.04),
            border: Border.all(color: Colors.white.withOpacity(0.08)),
          ),
          child: Row(
            children: [
              Stack(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.white.withOpacity(0.1),
                      border: Border.all(
                        color: const Color.fromARGB(
                          255,
                          107,
                          151,
                          227,
                        ).withOpacity(0.4),
                        width: 2,
                      ),
                    ),
                    child: ClipOval(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                        child: const Icon(
                          Icons.person_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: 0,
                    right: 0,
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color.fromARGB(255, 107, 151, 227),
                        border: Border.all(
                          color: const Color.fromARGB(255, 33, 33, 33),
                          width: 2,
                        ),
                      ),
                      child: const Icon(
                        Icons.lock_rounded,
                        size: 8,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '???',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            color: const Color.fromARGB(
                              255,
                              107,
                              151,
                              227,
                            ).withOpacity(0.2),
                            border: Border.all(
                              color: const Color.fromARGB(
                                255,
                                107,
                                151,
                                227,
                              ).withOpacity(0.3),
                            ),
                          ),
                          child: const Text(
                            'Niveau 0',
                            style: TextStyle(
                              color: Color.fromARGB(255, 107, 151, 227),
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      _phraseController.text,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.45),
                        fontSize: 12,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),

      const SizedBox(height: 12),
      Text(
        'Voilà ce que les autres verront de toi au début 👁',
        textAlign: TextAlign.center,
        style: TextStyle(color: Colors.white.withOpacity(0.3), fontSize: 12),
      ),
    ],
  );
}

// ── Champ texte glassmorphique ────────────────────────────────
class _GlassField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final IconData icon;
  final bool obscureText;
  final TextInputType? keyboardType;
  final VoidCallback? onToggleObscure;

  const _GlassField({
    required this.controller,
    required this.hint,
    required this.icon,
    this.obscureText = false,
    this.keyboardType,
    this.onToggleObscure,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 50,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: Colors.white.withOpacity(0.07),
        border: Border.all(color: Colors.white.withOpacity(0.12)),
      ),
      child: TextField(
        controller: controller,
        obscureText: obscureText,
        keyboardType: keyboardType,
        style: const TextStyle(color: Colors.white, fontSize: 14),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(
            color: Colors.white.withOpacity(0.35),
            fontSize: 14,
          ),
          prefixIcon: Icon(
            icon,
            color: Colors.white.withOpacity(0.4),
            size: 18,
          ),
          suffixIcon: onToggleObscure != null
              ? IconButton(
                  icon: Icon(
                    obscureText
                        ? Icons.visibility_off_outlined
                        : Icons.visibility_outlined,
                    color: Colors.white.withOpacity(0.35),
                    size: 17,
                  ),
                  onPressed: onToggleObscure,
                )
              : null,
          border: InputBorder.none,
          isDense: true,
          contentPadding: const EdgeInsets.symmetric(
            vertical: 15,
            horizontal: 4,
          ),
        ),
      ),
    );
  }
}

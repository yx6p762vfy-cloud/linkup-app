import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';
import 'dart:async';
import 'dart:math' as math;

class LiveScreen extends StatefulWidget {
  const LiveScreen({super.key});

  @override
  State<LiveScreen> createState() => _LiveScreenState();
}

class _LiveScreenState extends State<LiveScreen> with TickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  String get _currentUserId => _supabase.auth.currentUser!.id;

  // ── État du live ─────────────────────────────────────────────
  bool _isLive = false;
  int _countdown = 0;
  bool _showCountdown = false;
  int _timerSeconds = 0;
  int _viewerCount = 842;
  int _rosesCount = 47;
  bool _isMuted = false;
  bool _isFrontCamera = true;
  String _liveTitle = 'Discussion du soir 🌙';
  bool _showEndModal = false;
  bool _showSettingsPanel = false;
  bool _showGiftsPanel = false;
  bool _showCoHostPanel = false;

  // ── Commentaires ─────────────────────────────────────────────
  final List<_LiveComment> _comments = [];
  final _commentController = TextEditingController();
  final _scrollController = ScrollController();

  // ── Cœurs flottants ──────────────────────────────────────────
  final List<_FloatingHeart> _hearts = [];
  int _heartIdCounter = 0;

  // ── Notifications join ────────────────────────────────────────
  final List<_JoinNotif> _joinNotifs = [];

  // ── Cadeau animé ──────────────────────────────────────────────
  _GiftAnimation? _currentGift;

  // ── Timers ────────────────────────────────────────────────────
  Timer? _timerTick;
  Timer? _viewerTick;
  Timer? _commentTick;
  Timer? _joinTick;
  Timer? _countdownTimer;

  // ── Animations ───────────────────────────────────────────────
  late AnimationController _bgPulseController;
  late AnimationController _liveBadgeController;
  late AnimationController _goLiveController;
  late Animation<double> _goLiveScale;
  late AnimationController _giftController;
  late Animation<double> _giftScale;
  late Animation<double> _giftOpacity;
  late AnimationController _settingsSlideController;
  late Animation<Offset> _settingsSlide;

  final _titleController = TextEditingController(text: 'Discussion du soir 🌙');

  // ── Mock data ─────────────────────────────────────────────────
  static const _mockComments = [
    ('marie_off', '🔥 trop bien ce live !!!', Color(0xFFFF6B9D)),
    ('kevin229', 'salut depuis Paris ! 👋', Color(0xFF4ECDC4)),
    ('zara.bk', 'tu fais quoi ce soir ?', Color(0xFFFFE66D)),
    ('lucas_vbx', '💯💯💯', Color(0xFFA8E6CF)),
    ('nadia_live', 'je te suis depuis 2 ans', Color(0xFFFF8B94)),
    ('djo.off', 'envoie la rose !!!', Color(0xFFC3A6FF)),
    ('amina_bj', '🌹🌹🌹', Color(0xFFFFD93D)),
    ('theo_xxx', "t'es trop stylé fréro", Color(0xFF6BCB77)),
    ('sofi.bk', 'on veut un feat 🎵', Color(0xFF5AC8FA)),
    ('ali.off', 'depuis le Maroc 🇲🇦', Color(0xFFFF9F0A)),
  ];

  static const _mockJoins = [
    '@marco_dz', '@sophie_b', '@ali.off', '@jen_lvp', '@rami_99', '@koffi.bj'
  ];

  static const _gifts = [
    ('🌹', 'Rose', 10),
    ('🦁', 'Lion', 50),
    ('🚀', 'Fusée', 100),
    ('💎', 'Diamant', 200),
    ('👑', 'Couronne', 500),
    ('🔥', 'Flamme', 30),
  ];

  @override
  void initState() {
    super.initState();

    _bgPulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 3),
    )..repeat(reverse: true);

    _liveBadgeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _goLiveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    )..repeat(reverse: true);
    _goLiveScale = Tween<double>(begin: 1.0, end: 1.04).animate(
      CurvedAnimation(parent: _goLiveController, curve: Curves.easeInOut),
    );

    _giftController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2800),
    );
    _giftScale = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.3, end: 1.15), weight: 20),
      TweenSequenceItem(tween: Tween(begin: 1.15, end: 1.0), weight: 10),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 50),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.7), weight: 20),
    ]).animate(_giftController);
    _giftOpacity = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 15),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 65),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 20),
    ]).animate(_giftController);

    _settingsSlideController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );
    _settingsSlide = Tween<Offset>(
      begin: const Offset(1, 0),
      end: Offset.zero,
    ).animate(CurvedAnimation(
      parent: _settingsSlideController,
      curve: Curves.easeOutCubic,
    ));
  }

  // ── Lancer le compte à rebours ────────────────────────────────
  void _startCountdown() {
    HapticFeedback.mediumImpact();
    setState(() {
      _showCountdown = true;
      _countdown = 3;
    });
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) return;
      setState(() => _countdown--);
      if (_countdown <= 0) {
        t.cancel();
        _countdownTimer = null;
        setState(() {
          _showCountdown = false;
          _isLive = true;
        });
        _startLive();
        HapticFeedback.heavyImpact();
      }
    });
  }

  void _startLive() {
    // Timer principal
    _timerTick = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _timerSeconds++);
    });

    // Fluctuation viewers
    _viewerTick = Timer.periodic(const Duration(seconds: 2), (_) {
      if (!mounted) return;
      final delta = math.Random().nextInt(11) - 3;
      setState(() => _viewerCount = math.max(100, _viewerCount + delta));
    });

    // Commentaires automatiques (mock)
    _commentTick = Timer.periodic(const Duration(milliseconds: 1800), (_) {
      if (!mounted) return;
      final r = math.Random();
      final mock = _mockComments[r.nextInt(_mockComments.length)];
      _addComment(mock.$1, mock.$2, mock.$3);
    });

    // Notifications de connexion
    _joinTick = Timer.periodic(const Duration(seconds: 5), (_) {
      if (!mounted) return;
      final user = _mockJoins[math.Random().nextInt(_mockJoins.length)];
      _addJoinNotif(user);
    });

    // Cadeau aléatoire toutes les 12s
    Timer.periodic(const Duration(seconds: 12), (t) {
      if (!mounted || !_isLive) { t.cancel(); return; }
      if (math.Random().nextBool()) _triggerRandomGift();
    });
  }

  void _addComment(String user, String text, Color color) {
    final id = DateTime.now().microsecondsSinceEpoch;
    setState(() {
      _comments.add(_LiveComment(id: id, user: user, text: text, color: color));
      if (_comments.length > 30) _comments.removeAt(0);
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 300),
          curve: Curves.easeOut,
        );
      }
    });
  }

  void _addJoinNotif(String user) {
    final id = DateTime.now().microsecondsSinceEpoch;
    setState(() => _joinNotifs.add(_JoinNotif(id: id, user: user)));
    Future.delayed(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() => _joinNotifs.removeWhere((j) => j.id == id));
    });
  }

  void _triggerRandomGift() {
    final gift = _gifts[math.Random().nextInt(_gifts.length)];
    final sender = _mockJoins[math.Random().nextInt(_mockJoins.length)];
    setState(() {
      _currentGift = _GiftAnimation(
        emoji: gift.$1, name: gift.$2, roses: gift.$3, sender: sender,
      );
      _rosesCount += gift.$3;
    });
    _giftController.forward(from: 0);
    Future.delayed(const Duration(milliseconds: 2800), () {
      if (!mounted) return;
      setState(() => _currentGift = null);
    });
    HapticFeedback.heavyImpact();
  }

  void _sendGift(String emoji, String name, int roses) {
    Navigator.pop(context);
    setState(() {
      _currentGift = _GiftAnimation(
        emoji: emoji, name: name, roses: roses,
        sender: 'Moi',
      );
      _rosesCount += roses;
    });
    _giftController.forward(from: 0);
    Future.delayed(const Duration(milliseconds: 2800), () {
      if (!mounted) return;
      setState(() => _currentGift = null);
    });
    HapticFeedback.heavyImpact();
  }

  void _onScreenTap(TapDownDetails details) {
    if (!_isLive) return;
    HapticFeedback.lightImpact();
    final id = _heartIdCounter++;
    final x = details.localPosition.dx;
    setState(() => _hearts.add(_FloatingHeart(id: id, x: x)));
    Future.delayed(const Duration(milliseconds: 2200), () {
      if (!mounted) return;
      setState(() => _hearts.removeWhere((h) => h.id == id));
    });
  }

  void _sendComment() {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;
    _commentController.clear();
    _addComment('Moi', text, const Color(0xFF6B7BF7));
    HapticFeedback.lightImpact();
  }

  void _endLive() {
    setState(() => _showEndModal = false);
    _timerTick?.cancel();
    _viewerTick?.cancel();
    _commentTick?.cancel();
    _joinTick?.cancel();
    _countdownTimer?.cancel();
    setState(() {
      _isLive = false;
      _timerSeconds = 0;
      _comments.clear();
      _hearts.clear();
      _joinNotifs.clear();
      _currentGift = null;
    });
  }

  String _formatTimer(int s) {
    final h = (s ~/ 3600).toString().padLeft(2, '0');
    final m = ((s % 3600) ~/ 60).toString().padLeft(2, '0');
    final sec = (s % 60).toString().padLeft(2, '0');
    return '$h:$m:$sec';
  }

  String _formatViewers(int v) {
    if (v >= 1000) return '${(v / 1000).toStringAsFixed(1)}K';
    return '$v';
  }

  @override
  void dispose() {
    _timerTick?.cancel();
    _viewerTick?.cancel();
    _commentTick?.cancel();
    _joinTick?.cancel();
    _countdownTimer?.cancel();
    _bgPulseController.dispose();
    _liveBadgeController.dispose();
    _goLiveController.dispose();
    _giftController.dispose();
    _settingsSlideController.dispose();
    _commentController.dispose();
    _scrollController.dispose();
    _titleController.dispose();
    super.dispose();
  }

  // ════════════════════════════════════════════════════════════════
  // BUILD
  // ════════════════════════════════════════════════════════════════
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: true,
      body: GestureDetector(
        onTapDown: _isLive ? _onScreenTap : null,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // ── Arrière-plan caméra simulé ──────────────────────
            _buildCameraBackground(),

            // ── Cœurs flottants ─────────────────────────────────
            ..._hearts.map((h) => _buildFloatingHeart(h)),

            // ── Animation cadeau ─────────────────────────────────
            if (_currentGift != null) _buildGiftOverlay(),

            // ── Compte à rebours ─────────────────────────────────
            if (_showCountdown) _buildCountdownOverlay(),

            // ── Modale de fin ────────────────────────────────────
            if (_showEndModal) _buildEndModal(),

            // ── Interface principale ─────────────────────────────
            if (_isLive) ...[
              _buildLiveTopBar(),
              _buildJoinNotifs(),
              _buildCommentsSection(),
              _buildRightControls(),
              _buildRosesCounter(),
              _buildCommentInput(),
            ] else if (!_showCountdown) ...[
              _buildPreLiveScreen(),
            ],

            // ── Panel settings ────────────────────────────────────
            if (_showSettingsPanel) _buildSettingsPanel(),
            if (_showGiftsPanel) _buildGiftsPanel(),
            if (_showCoHostPanel) _buildCoHostPanel(),
          ],
        ),
      ),
    );
  }

  // ── Arrière-plan caméra ───────────────────────────────────────
  Widget _buildCameraBackground() {
    return AnimatedBuilder(
      animation: _bgPulseController,
      builder: (_, __) => Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: _isLive
                ? [
                    Color.lerp(
                      const Color(0xFF0F0C29),
                      const Color(0xFF302B63),
                      _bgPulseController.value,
                    )!,
                    const Color(0xFF1A1A2E),
                    Color.lerp(
                      const Color(0xFF16213E),
                      const Color(0xFF0F3460),
                      _bgPulseController.value,
                    )!,
                  ]
                : [
                    const Color(0xFF1A1A2E),
                    const Color(0xFF16213E),
                    const Color(0xFF0F3460),
                  ],
          ),
        ),
        child: Stack(
          children: [
            // Grain de bruit simulant le flux vidéo
            Positioned(
              top: 0, left: 0, right: 0, bottom: 0,
              child: Opacity(
                opacity: 0.04,
                child: Container(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(-0.3, -0.2),
                      radius: 1.2,
                      colors: [
                        Colors.white.withOpacity(0.15),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
            ),
            // Silhouette caméra frontale simulée
            if (!_isLive)
              Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withOpacity(0.08),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.15),
                          width: 1.5,
                        ),
                      ),
                      child: const Icon(
                        Icons.videocam_rounded,
                        color: Colors.white54,
                        size: 36,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Aperçu caméra',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.3),
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              )
            else
              // Avatar simulant la présence en live
              Positioned(
                top: MediaQuery.of(context).size.height * 0.25,
                left: MediaQuery.of(context).size.width / 2 - 55,
                child: Container(
                  width: 110,
                  height: 110,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [Color(0xFF5E5CE6), Color(0xFF302B63)],
                    ),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.2),
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFF5E5CE6).withOpacity(0.4),
                        blurRadius: 30,
                        spreadRadius: 5,
                      ),
                    ],
                  ),
                  child: const Center(
                    child: Text('😊', style: TextStyle(fontSize: 52)),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ── Cœur flottant ─────────────────────────────────────────────
  Widget _buildFloatingHeart(_FloatingHeart heart) {
    return Positioned(
      left: heart.x - 14,
      bottom: 140,
      child: _FloatingHeartWidget(heart: heart),
    );
  }

  // ── Overlay cadeau ────────────────────────────────────────────
  Widget _buildGiftOverlay() {
    final gift = _currentGift!;
    return Positioned.fill(
      child: IgnorePointer(
        child: AnimatedBuilder(
          animation: _giftController,
          builder: (_, __) => Opacity(
            opacity: _giftOpacity.value,
            child: Center(
              child: Transform.scale(
                scale: _giftScale.value,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 140,
                      height: 140,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: RadialGradient(
                          colors: [
                            Colors.amber.withOpacity(0.3),
                            Colors.transparent,
                          ],
                        ),
                      ),
                      child: Center(
                        child: Text(
                          gift.emoji,
                          style: const TextStyle(fontSize: 80),
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20, vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [Color(0xFFFE2C55), Color(0xFFFF6B9D)],
                        ),
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFFE2C55).withOpacity(0.4),
                            blurRadius: 16,
                          ),
                        ],
                      ),
                      child: Text(
                        '${gift.sender} a envoyé ${gift.name} !',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '+${gift.roses} 🌹',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Compte à rebours ──────────────────────────────────────────
  Widget _buildCountdownOverlay() {
    return Positioned.fill(
      child: Container(
        color: Colors.black.withOpacity(0.5),
        child: Center(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 400),
            transitionBuilder: (child, anim) => ScaleTransition(
              scale: anim,
              child: FadeTransition(opacity: anim, child: child),
            ),
            child: Text(
              '$_countdown',
              key: ValueKey(_countdown),
              style: TextStyle(
                fontSize: 160,
                fontWeight: FontWeight.w900,
                color: const Color(0xFFFE2C55),
                shadows: [
                  Shadow(
                    color: const Color(0xFFFE2C55).withOpacity(0.6),
                    blurRadius: 40,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Modale de fin ─────────────────────────────────────────────
  Widget _buildEndModal() {
    return Positioned.fill(
      child: GestureDetector(
        onTap: () {},
        child: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
            child: Container(
              color: Colors.black.withOpacity(0.6),
              child: Center(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 32),
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A1A2E),
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(
                      color: Colors.white.withOpacity(0.1),
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('🎬', style: TextStyle(fontSize: 44)),
                      const SizedBox(height: 12),
                      const Text(
                        'Terminer le Live ?',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 8),
                      // Stats résumé
                      Container(
                        padding: const EdgeInsets.all(14),
                        margin: const EdgeInsets.symmetric(vertical: 12),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(14),
                          color: Colors.white.withOpacity(0.06),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.08),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceAround,
                          children: [
                            _StatItem(
                              icon: '⏱',
                              label: 'Durée',
                              value: _formatTimer(_timerSeconds),
                            ),
                            Container(
                              width: 1,
                              height: 36,
                              color: Colors.white.withOpacity(0.12),
                            ),
                            _StatItem(
                              icon: '👁',
                              label: 'Viewers',
                              value: _formatViewers(_viewerCount),
                            ),
                            Container(
                              width: 1,
                              height: 36,
                              color: Colors.white.withOpacity(0.12),
                            ),
                            _StatItem(
                              icon: '🌹',
                              label: 'Roses',
                              value: '$_rosesCount',
                            ),
                          ],
                        ),
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => setState(() => _showEndModal = false),
                              child: Container(
                                height: 48,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  color: Colors.white.withOpacity(0.08),
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.15),
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  'Annuler',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.7),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: GestureDetector(
                              onTap: _endLive,
                              child: Container(
                                height: 48,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  gradient: const LinearGradient(
                                    colors: [
                                      Color(0xFFFE2C55),
                                      Color(0xFFFF6B9D),
                                    ],
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(
                                        0xFFFE2C55,
                                      ).withOpacity(0.4),
                                      blurRadius: 12,
                                    ),
                                  ],
                                ),
                                alignment: Alignment.center,
                                child: const Text(
                                  'Terminer',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.w800,
                                    fontSize: 15,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Barre du haut (live) ──────────────────────────────────────
  Widget _buildLiveTopBar() {
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.black.withOpacity(0.65),
              Colors.transparent,
            ],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 14, 20),
            child: Row(
              children: [
                // Viewer + durée
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Badge LIVE
                    AnimatedBuilder(
                      animation: _liveBadgeController,
                      builder: (_, __) => Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          color: Colors.black.withOpacity(0.4),
                          border: Border.all(
                            color: Color.lerp(
                              const Color(0xFFFE2C55),
                              const Color(0xFFFF6B9D),
                              _liveBadgeController.value,
                            )!.withOpacity(0.8),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            AnimatedBuilder(
                              animation: _liveBadgeController,
                              builder: (_, __) => Container(
                                width: 7,
                                height: 7,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color.lerp(
                                    const Color(0xFFFE2C55),
                                    const Color(0xFFFF8B94),
                                    _liveBadgeController.value,
                                  ),
                                  boxShadow: [
                                    BoxShadow(
                                      color: const Color(
                                        0xFFFE2C55,
                                      ).withOpacity(0.6),
                                      blurRadius: 6,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(width: 5),
                            const Text(
                              'LIVE',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              _formatTimer(_timerSeconds),
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.7),
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10, vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        color: Colors.black.withOpacity(0.4),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.remove_red_eye_rounded,
                            color: Colors.white70,
                            size: 13,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _formatViewers(_viewerCount),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                // Titre centré
                Expanded(
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(20),
                        color: Colors.black.withOpacity(0.4),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.1),
                        ),
                      ),
                      child: Text(
                        _liveTitle,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),

                // Bascule caméra + fermer
                Row(
                  children: [
                    GestureDetector(
                      onTap: () {
                        setState(() => _isFrontCamera = !_isFrontCamera);
                        HapticFeedback.lightImpact();
                      },
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: Colors.black.withOpacity(0.4),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.15),
                          ),
                        ),
                        child: const Icon(
                          Icons.flip_camera_ios_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () => setState(() => _showEndModal = true),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(0xFFFE2C55).withOpacity(0.25),
                          border: Border.all(
                            color: const Color(0xFFFE2C55).withOpacity(0.5),
                          ),
                        ),
                        child: const Icon(
                          Icons.close_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Notifications de connexion ────────────────────────────────
  Widget _buildJoinNotifs() {
    return Positioned(
      bottom: 230,
      left: 14,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: _joinNotifs.map((j) => _buildJoinNotifItem(j)).toList(),
      ),
    );
  }

  Widget _buildJoinNotifItem(_JoinNotif notif) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          color: const Color(0xFFFE2C55).withOpacity(0.12),
          border: Border.all(
            color: const Color(0xFFFE2C55).withOpacity(0.3),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('👋 ', style: TextStyle(fontSize: 12)),
            Text(
              notif.user,
              style: const TextStyle(
                color: Color(0xFFFE2C55),
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              ' a rejoint le live',
              style: TextStyle(
                color: Colors.white.withOpacity(0.8),
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Section commentaires ──────────────────────────────────────
  Widget _buildCommentsSection() {
    return Positioned(
      bottom: 90,
      left: 12,
      right: 72,
      child: SizedBox(
        height: 200,
        child: ListView.builder(
          controller: _scrollController,
          itemCount: _comments.length,
          itemBuilder: (_, i) {
            final c = _comments[i];
            return _buildCommentBubble(c);
          },
        ),
      ),
    );
  }

  Widget _buildCommentBubble(_LiveComment comment) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: comment.color,
            ),
            child: Center(
              child: Text(
                comment.user[0].toUpperCase(),
                style: const TextStyle(
                  color: Colors.black,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ),
          const SizedBox(width: 7),
          Flexible(
            child: GestureDetector(
              onLongPress: () => _showModerationOptions(comment),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10, vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.45),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: Colors.white.withOpacity(0.08),
                      ),
                    ),
                    child: RichText(
                      text: TextSpan(
                        children: [
                          TextSpan(
                            text: '${comment.user}  ',
                            style: TextStyle(
                              color: comment.color,
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          TextSpan(
                            text: comment.text,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                              fontWeight: FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Contrôles droite ─────────────────────────────────────────
  Widget _buildRightControls() {
    final controls = [
      _ControlItem(
        icon: Icons.chat_bubble_rounded,
        label: 'Chat',
        onTap: () => HapticFeedback.lightImpact(),
      ),
      _ControlItem(
        icon: Icons.card_giftcard_rounded,
        label: 'Cadeaux',
        color: const Color(0xFFFE2C55),
        onTap: () {
          HapticFeedback.lightImpact();
          setState(() => _showGiftsPanel = true);
        },
      ),
      _ControlItem(
        icon: Icons.group_add_rounded,
        label: 'Co-hôte',
        color: const Color(0xFF5E5CE6),
        onTap: () {
          HapticFeedback.lightImpact();
          setState(() => _showCoHostPanel = true);
        },
      ),
      _ControlItem(
        icon: Icons.ios_share_rounded,
        label: 'Partager',
        onTap: () => HapticFeedback.lightImpact(),
      ),
      _ControlItem(
        icon: _isMuted ? Icons.music_off_rounded : Icons.music_note_rounded,
        label: 'Musique',
        color: _isMuted ? Colors.white38 : const Color(0xFF30D158),
        onTap: () {
          setState(() => _isMuted = !_isMuted);
          HapticFeedback.lightImpact();
        },
      ),
      _ControlItem(
        icon: Icons.tune_rounded,
        label: 'Réglages',
        onTap: () {
          setState(() => _showSettingsPanel = true);
          _settingsSlideController.forward();
          HapticFeedback.lightImpact();
        },
      ),
    ];

    return Positioned(
      right: 10,
      bottom: 100,
      child: Column(
        children: controls.map((c) {
          return Padding(
            padding: const EdgeInsets.only(bottom: 14),
            child: GestureDetector(
              onTap: c.onTap,
              child: Column(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black.withOpacity(0.45),
                      border: Border.all(
                        color: c.color != null
                            ? c.color!.withOpacity(0.5)
                            : Colors.white.withOpacity(0.15),
                      ),
                    ),
                    child: Icon(
                      c.icon,
                      color: c.color ?? Colors.white,
                      size: 22,
                    ),
                  ),
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ── Compteur roses ────────────────────────────────────────────
  Widget _buildRosesCounter() {
    return Positioned(
      right: 10,
      bottom: 500,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: LinearGradient(
            colors: [
              const Color(0xFFFE2C55).withOpacity(0.25),
              Colors.black.withOpacity(0.4),
            ],
          ),
          border: Border.all(
            color: const Color(0xFFFE2C55).withOpacity(0.35),
          ),
        ),
        child: Text(
          '🌹 $_rosesCount',
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  // ── Input commentaire ─────────────────────────────────────────
  Widget _buildCommentInput() {
    return Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.bottomCenter,
            end: Alignment.topCenter,
            colors: [
              Colors.black.withOpacity(0.6),
              Colors.transparent,
            ],
          ),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              12,
              8,
              12,
              MediaQuery.of(context).viewInsets.bottom > 0 ? 8 : 16,
            ),
            child: Row(
              children: [
                Expanded(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(22),
                          color: Colors.white.withOpacity(0.12),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.18),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: _commentController,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Commenter...',
                                  hintStyle: TextStyle(
                                    color: Colors.white.withOpacity(0.4),
                                    fontSize: 13,
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding:
                                      const EdgeInsets.symmetric(
                                        horizontal: 14,
                                        vertical: 11,
                                      ),
                                ),
                                onSubmitted: (_) => _sendComment(),
                              ),
                            ),
                            GestureDetector(
                              onTap: () => HapticFeedback.lightImpact(),
                              child: Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: Text(
                                  '😊',
                                  style: TextStyle(
                                    fontSize: 18,
                                    color: Colors.white.withOpacity(0.7),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () {
                    setState(() => _showGiftsPanel = true);
                    HapticFeedback.mediumImpact();
                  },
                  child: Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [Color(0xFFFE2C55), Color(0xFFFF6B9D)],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFFFE2C55).withOpacity(0.4),
                          blurRadius: 12,
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Text('🎁', style: TextStyle(fontSize: 20)),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Écran pré-live ────────────────────────────────────────────
  Widget _buildPreLiveScreen() {
    return Positioned.fill(
      child: Column(
        children: [
          // Header
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withOpacity(0.4),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.15),
                        ),
                      ),
                      child: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                  ),
                  const Spacer(),
                  const Text(
                    'Créer un Live',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Spacer(),
                  // Basculer caméra
                  GestureDetector(
                    onTap: () {
                      setState(() => _isFrontCamera = !_isFrontCamera);
                      HapticFeedback.lightImpact();
                    },
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withOpacity(0.4),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.15),
                        ),
                      ),
                      child: const Icon(
                        Icons.flip_camera_ios_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const Spacer(),

          // Contrôles bas
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 40),
            child: Column(
              children: [
                // Champ titre
                ClipRRect(
                  borderRadius: BorderRadius.circular(16),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        color: Colors.white.withOpacity(0.1),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.18),
                        ),
                      ),
                      child: Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(left: 14),
                            child: Text(
                              '✏️',
                              style: TextStyle(
                                fontSize: 16,
                                color: Colors.white.withOpacity(0.7),
                              ),
                            ),
                          ),
                          Expanded(
                            child: TextField(
                              controller: _titleController,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                              decoration: InputDecoration(
                                hintText: 'Titre de ton live...',
                                hintStyle: TextStyle(
                                  color: Colors.white.withOpacity(0.35),
                                  fontSize: 14,
                                ),
                                border: InputBorder.none,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 14,
                                ),
                              ),
                              onChanged: (v) => setState(() => _liveTitle = v),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                const SizedBox(height: 14),

                // Options rapides
                Row(
                  children: [
                    _QuickOption(emoji: '🎵', label: 'Musique'),
                    const SizedBox(width: 8),
                    _QuickOption(emoji: '✨', label: 'Filtres'),
                    const SizedBox(width: 8),
                    _QuickOption(emoji: '👥', label: 'Co-hôte'),
                    const SizedBox(width: 8),
                    _QuickOption(emoji: '🔒', label: 'Confidentialité'),
                  ],
                ),

                const SizedBox(height: 20),

                // Bouton GO LIVE
                AnimatedBuilder(
                  animation: _goLiveScale,
                  builder: (_, child) => Transform.scale(
                    scale: _goLiveScale.value,
                    child: child,
                  ),
                  child: GestureDetector(
                    onTap: _startCountdown,
                    child: Container(
                      width: double.infinity,
                      height: 58,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(29),
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFFFE2C55),
                            Color(0xFFFF6B9D),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: const Color(0xFFFE2C55).withOpacity(0.5),
                            blurRadius: 24,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.radio_button_checked_rounded,
                            color: Colors.white,
                            size: 22,
                          ),
                          SizedBox(width: 10),
                          Text(
                            'Démarrer le Live',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.3,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ── Panel Paramètres ──────────────────────────────────────────
  Widget _buildSettingsPanel() {
    return Positioned.fill(
      child: GestureDetector(
        onTap: () {
          _settingsSlideController.reverse().then(
            (_) => setState(() => _showSettingsPanel = false),
          );
        },
        child: Container(
          color: Colors.black.withOpacity(0.5),
          child: Align(
            alignment: Alignment.centerRight,
            child: GestureDetector(
              onTap: () {}, // Bloque le tap
              child: SlideTransition(
                position: _settingsSlide,
                child: Container(
                  width: MediaQuery.of(context).size.width * 0.78,
                  height: double.infinity,
                  decoration: BoxDecoration(
                    color: const Color(0xFF1A1A2E),
                    border: Border(
                      left: BorderSide(
                        color: Colors.white.withOpacity(0.1),
                      ),
                    ),
                  ),
                  child: SafeArea(
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 16, 8),
                          child: Row(
                            children: [
                              const Text(
                                'Paramètres du Live',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              GestureDetector(
                                onTap: () {
                                  _settingsSlideController.reverse().then(
                                    (_) => setState(
                                      () => _showSettingsPanel = false,
                                    ),
                                  );
                                },
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withOpacity(0.08),
                                  ),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Divider(
                          color: Colors.white.withOpacity(0.08),
                          height: 1,
                        ),
                        Expanded(
                          child: ListView(
                            padding: const EdgeInsets.all(16),
                            children: [
                              _SettingsItem(
                                icon: Icons.lock_outline_rounded,
                                label: 'Confidentialité',
                                subtitle: 'Tout le monde',
                                color: const Color(0xFF5E5CE6),
                              ),
                              _SettingsItem(
                                icon: Icons.comment_bank_outlined,
                                label: 'Commentaires',
                                subtitle: 'Activés',
                                color: const Color(0xFF30D158),
                              ),
                              _SettingsItem(
                                icon: Icons.block_rounded,
                                label: 'Mots filtrés',
                                subtitle: '0 mot',
                                color: const Color(0xFFFF375F),
                              ),
                              _SettingsItem(
                                icon: Icons.brightness_4_rounded,
                                label: 'Qualité vidéo',
                                subtitle: 'HD (1080p)',
                                color: const Color(0xFFFFD60A),
                              ),
                              _SettingsItem(
                                icon: Icons.mic_rounded,
                                label: 'Micro',
                                subtitle: _isMuted ? 'Muet' : 'Actif',
                                color: const Color(0xFF5AC8FA),
                                onTap: () => setState(() => _isMuted = !_isMuted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Panel Cadeaux ─────────────────────────────────────────────
  Widget _buildGiftsPanel() {
    return Positioned.fill(
      child: GestureDetector(
        onTap: () => setState(() => _showGiftsPanel = false),
        child: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: Container(
              color: Colors.black.withOpacity(0.45),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: GestureDetector(
                  onTap: () {},
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Color(0xFF1A1A2E),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 6),
                          child: Row(
                            children: [
                              const Text(
                                '🎁 Envoyer un cadeau',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10, vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  color: const Color(
                                    0xFFFE2C55,
                                  ).withOpacity(0.15),
                                  border: Border.all(
                                    color: const Color(
                                      0xFFFE2C55,
                                    ).withOpacity(0.3),
                                  ),
                                ),
                                child: Text(
                                  '🌹 $_rosesCount',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 16, 20),
                          child: GridView.count(
                            crossAxisCount: 3,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            mainAxisSpacing: 12,
                            crossAxisSpacing: 12,
                            childAspectRatio: 0.85,
                            children: _gifts.map((g) {
                              return GestureDetector(
                                onTap: () => _sendGift(g.$1, g.$2, g.$3),
                                child: Container(
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(16),
                                    color: Colors.white.withOpacity(0.06),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.1),
                                    ),
                                  ),
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Text(
                                        g.$1,
                                        style: const TextStyle(fontSize: 38),
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        g.$2,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Text(
                                            '🌹 ',
                                            style: TextStyle(fontSize: 10),
                                          ),
                                          Text(
                                            '${g.$3}',
                                            style: TextStyle(
                                              color: Colors.white.withOpacity(
                                                0.5,
                                              ),
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        SizedBox(height: MediaQuery.of(context).padding.bottom),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Panel Co-hôte ─────────────────────────────────────────────
  Widget _buildCoHostPanel() {
    final mockFollowers = [
      ('sophie_b', const Color(0xFF5E5CE6)),
      ('marco_dz', const Color(0xFF30D158)),
      ('ali.off', const Color(0xFFFF9F0A)),
      ('koffi.bj', const Color(0xFFFE2C55)),
      ('rami_99', const Color(0xFF5AC8FA)),
    ];

    return Positioned.fill(
      child: GestureDetector(
        onTap: () => setState(() => _showCoHostPanel = false),
        child: ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
            child: Container(
              color: Colors.black.withOpacity(0.45),
              child: Align(
                alignment: Alignment.bottomCenter,
                child: GestureDetector(
                  onTap: () {},
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Color(0xFF1A1A2E),
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(28),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Padding(
                          padding: const EdgeInsets.only(top: 10),
                          child: Container(
                            width: 36,
                            height: 4,
                            decoration: BoxDecoration(
                              color: Colors.white.withOpacity(0.2),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                        ),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                          child: Row(
                            children: [
                              const Text(
                                '👥 Inviter un co-hôte',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              const Spacer(),
                              GestureDetector(
                                onTap: () =>
                                    setState(() => _showCoHostPanel = false),
                                child: Icon(
                                  Icons.close_rounded,
                                  color: Colors.white.withOpacity(0.5),
                                  size: 20,
                                ),
                              ),
                            ],
                          ),
                        ),
                        ListView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                          itemCount: mockFollowers.length,
                          itemBuilder: (_, i) {
                            final f = mockFollowers[i];
                            return Container(
                              margin: const EdgeInsets.only(bottom: 8),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14, vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                color: Colors.white.withOpacity(0.05),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.08),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: f.$2,
                                    ),
                                    child: Center(
                                      child: Text(
                                        f.$1[0].toUpperCase(),
                                        style: const TextStyle(
                                          color: Colors.black,
                                          fontWeight: FontWeight.w800,
                                          fontSize: 16,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Text(
                                    '@${f.$1}',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  const Spacer(),
                                  GestureDetector(
                                    onTap: () {
                                      setState(() => _showCoHostPanel = false);
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            'Invitation envoyée à @${f.$1}',
                                          ),
                                          backgroundColor: const Color(
                                            0xFF5E5CE6,
                                          ).withOpacity(0.9),
                                          behavior: SnackBarBehavior.floating,
                                          shape: RoundedRectangleBorder(
                                            borderRadius: BorderRadius.circular(
                                              14,
                                            ),
                                          ),
                                          margin: const EdgeInsets.all(16),
                                        ),
                                      );
                                    },
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 14, vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        gradient: const LinearGradient(
                                          colors: [
                                            Color(0xFF5E5CE6),
                                            Color(0xFF302B63),
                                          ],
                                        ),
                                      ),
                                      child: const Text(
                                        'Inviter',
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                        SizedBox(height: MediaQuery.of(context).padding.bottom + 8),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Modération commentaire ────────────────────────────────────
  void _showModerationOptions(_LiveComment comment) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1A2E),
              border: Border(
                top: BorderSide(color: Colors.white.withOpacity(0.08)),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36, height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  '@${comment.user}',
                  style: TextStyle(
                    color: comment.color,
                    fontWeight: FontWeight.w700,
                    fontSize: 15,
                  ),
                ),
                const SizedBox(height: 14),
                _ModerationItem(
                  icon: Icons.visibility_off_rounded,
                  label: 'Masquer ce commentaire',
                  color: Colors.white,
                  onTap: () {
                    Navigator.pop(context);
                    setState(() => _comments.removeWhere((c) => c.id == comment.id));
                  },
                ),
                _ModerationItem(
                  icon: Icons.block_rounded,
                  label: 'Bannir cet utilisateur',
                  color: const Color(0xFFFF375F),
                  onTap: () => Navigator.pop(context),
                ),
                _ModerationItem(
                  icon: Icons.flag_rounded,
                  label: 'Signaler',
                  color: const Color(0xFFFFD60A),
                  onTap: () => Navigator.pop(context),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ══════════════════════════════════════════════════════════════════
// WIDGETS AUXILIAIRES
// ══════════════════════════════════════════════════════════════════

// ── Cœur flottant animé ───────────────────────────────────────
class _FloatingHeartWidget extends StatefulWidget {
  final _FloatingHeart heart;
  const _FloatingHeartWidget({required this.heart});

  @override
  State<_FloatingHeartWidget> createState() => _FloatingHeartWidgetState();
}

class _FloatingHeartWidgetState extends State<_FloatingHeartWidget>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _y;
  late Animation<double> _opacity;
  late Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..forward();
    _y = Tween<double>(begin: 0, end: -180).animate(
      CurvedAnimation(parent: _ctrl, curve: Curves.easeOut),
    );
    _opacity = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.0, end: 1.0), weight: 10),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 70),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 0.0), weight: 20),
    ]).animate(_ctrl);
    _scale = TweenSequence([
      TweenSequenceItem(tween: Tween(begin: 0.5, end: 1.3), weight: 15),
      TweenSequenceItem(tween: Tween(begin: 1.3, end: 1.0), weight: 15),
      TweenSequenceItem(tween: Tween(begin: 1.0, end: 1.0), weight: 70),
    ]).animate(_ctrl);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (_, __) => Transform.translate(
        offset: Offset(0, _y.value),
        child: Opacity(
          opacity: _opacity.value.clamp(0.0, 1.0),
          child: Transform.scale(
            scale: _scale.value,
            child: const Text('❤️', style: TextStyle(fontSize: 28)),
          ),
        ),
      ),
    );
  }
}

// ── Item stat résumé ──────────────────────────────────────────
class _StatItem extends StatelessWidget {
  final String icon;
  final String label;
  final String value;
  const _StatItem({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(icon, style: const TextStyle(fontSize: 18)),
        const SizedBox(height: 4),
        Text(
          value,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 14,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          label,
          style: TextStyle(
            color: Colors.white.withOpacity(0.4),
            fontSize: 10,
          ),
        ),
      ],
    );
  }
}

// ── Option rapide pré-live ─────────────────────────────────────
class _QuickOption extends StatelessWidget {
  final String emoji;
  final String label;
  const _QuickOption({required this.emoji, required this.label});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: () => HapticFeedback.lightImpact(),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 9),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: Colors.white.withOpacity(0.08),
                border: Border.all(color: Colors.white.withOpacity(0.1)),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(emoji, style: const TextStyle(fontSize: 16)),
                  const SizedBox(height: 2),
                  Text(
                    label,
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.8),
                      fontSize: 9,
                      fontWeight: FontWeight.w500,
                    ),
                    textAlign: TextAlign.center,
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

// ── Item paramètre ─────────────────────────────────────────────
class _SettingsItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final String subtitle;
  final Color color;
  final VoidCallback? onTap;

  const _SettingsItem({
    required this.icon,
    required this.label,
    required this.subtitle,
    required this.color,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap ?? () {},
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: Colors.white.withOpacity(0.05),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: color.withOpacity(0.15),
              ),
              child: Icon(icon, color: color, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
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
            Icon(
              Icons.chevron_right_rounded,
              color: Colors.white.withOpacity(0.2),
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Item modération ───────────────────────────────────────────
class _ModerationItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ModerationItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: color.withOpacity(0.08),
          border: Border.all(color: color.withOpacity(0.2)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 18),
            const SizedBox(width: 12),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Modèles de données ────────────────────────────────────────
class _LiveComment {
  final int id;
  final String user;
  final String text;
  final Color color;
  _LiveComment({
    required this.id,
    required this.user,
    required this.text,
    required this.color,
  });
}

class _FloatingHeart {
  final int id;
  final double x;
  _FloatingHeart({required this.id, required this.x});
}

class _JoinNotif {
  final int id;
  final String user;
  _JoinNotif({required this.id, required this.user});
}

class _GiftAnimation {
  final String emoji;
  final String name;
  final int roses;
  final String sender;
  _GiftAnimation({
    required this.emoji,
    required this.name,
    required this.roses,
    required this.sender,
  });
}

class _ControlItem {
  final IconData icon;
  final String label;
  final Color? color;
  final VoidCallback onTap;
  _ControlItem({
    required this.icon,
    required this.label,
    this.color,
    required this.onTap,
  });
}

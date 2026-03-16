import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';
import '../post/post_screen.dart';
import '../chat/chat_screen.dart';
import '../video/video_screen.dart';

// ── Coût en Sparks par niveau ─────────────────────────────────
const Map<int, int> _levelCost = {1: 50, 2: 150, 3: 300, 4: 500, 5: 1000};
const Map<int, String> _levelLabel = {
  0: 'Silhouette',
  1: 'Prénom dévoilé',
  2: 'Photo mi-dévoilée',
  3: 'Profil complet',
  4: 'Contenu privé',
  5: 'Accès VIP',
};

class UserProfileScreen extends StatefulWidget {
  final String userId;
  const UserProfileScreen({super.key, required this.userId});

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen>
    with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  String get _currentUserId => _supabase.auth.currentUser!.id;

  Map<String, dynamic>? _profile;
  Map<String, dynamic>? _myProfile;
  List<Map<String, dynamic>> _posts = [];
  bool _isLoading = true;
  bool _isFollowing = false;
  int _unlockedLevel = 0; // Niveau débloqué par le viewer sur ce profil
  bool _isUnlocking = false;

  late TabController _tabController;

  List<Map<String, dynamic>> get _textPosts =>
      _posts.where((p) => p['media_type'] == 'text').toList();
  List<Map<String, dynamic>> get _mediaPosts => _posts
      .where((p) => p['media_type'] == 'image' || p['media_type'] == 'video')
      .toList();

  bool get _isOwnProfile => widget.userId == _currentUserId;

  // Niveau mystère du propriétaire du profil (0-5)
  int get _profileMysteryLevel => (_profile?['mystery_level'] ?? 0) as int;

  // Ce que le viewer peut voir = min(niveau débloqué, niveau max du profil)
  int get _visibleLevel => _isOwnProfile ? 5 : _unlockedLevel;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    try {
      final profile = await _supabase
          .from('profiles')
          .select()
          .eq('id', widget.userId)
          .single();
      final myProfileRaw = await _supabase
          .from('profiles')
          .select()
          .eq('id', _currentUserId)
          .single();

      final postsRaw = await _supabase
          .from('posts')
          .select()
          .eq('user_id', widget.userId)
          .order('created_at', ascending: false);
      final posts = <Map<String, dynamic>>[];
      for (final item in postsRaw) {
        posts.add(Map<String, dynamic>.from(item));
      }

      // Charger le niveau débloqué par le viewer
      int unlockedLevel = 0;
      if (!_isOwnProfile) {
        try {
          final unlock = await _supabase
              .from('profile_unlocks')
              .select('level_unlocked')
              .eq('unlocker_id', _currentUserId)
              .eq('target_id', widget.userId)
              .maybeSingle();
          if (unlock != null) {
            unlockedLevel = (unlock['level_unlocked'] ?? 0) as int;
          }
        } catch (_) {}
      }

      final followers = profile['followers'];
      final isFollowing =
          followers is List && followers.contains(_currentUserId);

      if (mounted) {
        setState(() {
          _profile = Map<String, dynamic>.from(profile);
          _myProfile = Map<String, dynamic>.from(myProfileRaw);
          _posts = posts;
          _isFollowing = isFollowing;
          _unlockedLevel = unlockedLevel;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  int get _followersCount {
    final f = _profile?['followers'];
    return f is List ? f.length : 0;
  }

  int get _followingCount {
    final f = _profile?['following'];
    return f is List ? f.length : 0;
  }

  int get _mySparks => (_myProfile?['sparks_balance'] ?? 0) as int;

  Future<void> _toggleFollow() async {
    HapticFeedback.mediumImpact();
    try {
      final followers = List<dynamic>.from(_profile?['followers'] ?? []);
      if (_isFollowing) {
        followers.remove(_currentUserId);
      } else {
        followers.add(_currentUserId);
        try {
          await _supabase.from('notifications').insert({
            'user_id': widget.userId,
            'from_user_id': _currentUserId,
            'post_id': null,
            'type': 'follow',
            'is_read': false,
          });
        } catch (_) {}
      }
      await _supabase
          .from('profiles')
          .update({'followers': followers})
          .eq('id', widget.userId);
      final myProfile = await _supabase
          .from('profiles')
          .select('following')
          .eq('id', _currentUserId)
          .single();
      final following = List<dynamic>.from(myProfile['following'] ?? []);
      if (_isFollowing) {
        following.remove(widget.userId);
      } else {
        following.add(widget.userId);
      }
      await _supabase
          .from('profiles')
          .update({'following': following})
          .eq('id', _currentUserId);
      setState(() {
        _profile!['followers'] = followers;
        _isFollowing = !_isFollowing;
      });
    } catch (_) {}
  }

  // ── Débloquer le niveau suivant avec des Sparks ──────────
  Future<void> _unlockNextLevel() async {
    final nextLevel = _unlockedLevel + 1;
    final cost = _levelCost[nextLevel];
    if (cost == null) return;

    if (_mySparks < cost) {
      _showNotEnoughSparks(cost);
      return;
    }

    // Confirmation
    final confirmed = await _showUnlockDialog(nextLevel, cost);
    if (!confirmed) return;

    setState(() => _isUnlocking = true);
    try {
      // Déduire les Sparks
      final newBalance = _mySparks - cost;
      await _supabase
          .from('profiles')
          .update({'sparks_balance': newBalance})
          .eq('id', _currentUserId);

      // Sauvegarder le niveau débloqué
      await _supabase.from('profile_unlocks').upsert({
        'unlocker_id': _currentUserId,
        'target_id': widget.userId,
        'level_unlocked': nextLevel,
      });

      // Log transaction
      await _supabase.from('sparks_transactions').insert({
        'user_id': _currentUserId,
        'amount': -cost,
        'type': 'spend',
        'reason': 'unlock_profile_level_$nextLevel',
      });

      setState(() {
        _unlockedLevel = nextLevel;
        if (_myProfile != null) _myProfile!['sparks_balance'] = newBalance;
        _isUnlocking = false;
      });
      HapticFeedback.heavyImpact();
    } catch (_) {
      setState(() => _isUnlocking = false);
    }
  }

  Future<bool> _showUnlockDialog(int level, int cost) async {
    return await showDialog<bool>(
          context: context,
          builder: (_) => Dialog(
            backgroundColor: Colors.transparent,
            child: ClipRRect(
              borderRadius: BorderRadius.circular(24),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                child: Container(
                  padding: const EdgeInsets.all(28),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(24),
                    color: const Color.fromARGB(220, 25, 25, 25),
                    border: Border.all(color: Colors.white.withOpacity(0.12)),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('✨', style: TextStyle(fontSize: 40)),
                      const SizedBox(height: 12),
                      Text(
                        'Débloquer ${_levelLabel[level]}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Coût : $cost Sparks\nTon solde : $_mySparks Sparks',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.55),
                          fontSize: 14,
                          height: 1.5,
                        ),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 24),
                      Row(
                        children: [
                          Expanded(
                            child: GestureDetector(
                              onTap: () => Navigator.pop(context, false),
                              child: Container(
                                height: 44,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  color: Colors.white.withOpacity(0.08),
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.15),
                                  ),
                                ),
                                alignment: Alignment.center,
                                child: Text(
                                  'Annuler',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.6),
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: GestureDetector(
                              onTap: () => Navigator.pop(context, true),
                              child: Container(
                                height: 44,
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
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
                                child: const Text(
                                  'Débloquer',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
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
        ) ??
        false;
  }

  void _showNotEnoughSparks(int cost) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Pas assez de Sparks (il te faut $cost, tu as $_mySparks)',
          style: const TextStyle(color: Colors.white),
        ),
        backgroundColor: Colors.orange.withOpacity(0.85),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  List<String> _parseParticipants(dynamic raw) {
    if (raw == null) return [];
    if (raw is List) return raw.map((e) => e.toString().trim()).toList();
    if (raw is String) {
      return raw
          .replaceAll('{', '')
          .replaceAll('}', '')
          .replaceAll('[', '')
          .replaceAll(']', '')
          .replaceAll('"', '')
          .split(',')
          .map((e) => e.trim())
          .where((e) => e.isNotEmpty)
          .toList();
    }
    return [];
  }

  Future<void> _openChat(BuildContext context) async {
    HapticFeedback.lightImpact();
    try {
      final all = await _supabase.from('conversations').select();
      String? conversationId;
      for (final item in all) {
        final conv = Map<String, dynamic>.from(item);
        final parts = _parseParticipants(conv['participants']);
        if (parts.contains(_currentUserId) && parts.contains(widget.userId)) {
          conversationId = conv['id'].toString();
          break;
        }
      }
      if (conversationId == null) {
        final created = await _supabase
            .from('conversations')
            .insert({
              'participants': [_currentUserId, widget.userId],
            })
            .select()
            .single();
        conversationId = created['id'].toString();
      }
      if (!context.mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatScreen(
            conversationId: conversationId!,
            otherUserName: _visibleLevel >= 1
                ? (_profile?['name'] ?? 'Utilisateur')
                : '???',
            otherUserId: widget.userId,
            isOnline: _profile?['is_online'] ?? false,
          ),
        ),
      );
    } catch (_) {}
  }

  // ── Données visibles selon le niveau ─────────────────────
  String get _visibleName {
    if (_visibleLevel >= 1) return _profile?['name'] ?? 'Utilisateur';
    return '???';
  }

  Widget _buildAvatar(double size) {
    final photoUrl = _profile?['photo_url'];
    Widget base = photoUrl != null
        ? ClipOval(
            child: Image.network(
              photoUrl,
              fit: BoxFit.cover,
              width: size,
              height: size,
              errorBuilder: (_, __, ___) => Icon(
                Icons.person_rounded,
                color: Colors.white,
                size: size * 0.5,
              ),
            ),
          )
        : Icon(Icons.person_rounded, color: Colors.white, size: size * 0.5);

    // Floutage selon le niveau
    double blurAmount = 0;
    if (!_isOwnProfile) {
      if (_visibleLevel == 0) {
        blurAmount = 20;
      } else if (_visibleLevel == 1)
        blurAmount = 14;
      else if (_visibleLevel == 2)
        blurAmount = 6;
      // niveau 3+ = pas de flou
    }

    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(
          color: _visibleLevel >= 3
              ? Colors.white.withOpacity(0.2)
              : const Color.fromARGB(255, 107, 151, 227).withOpacity(0.4),
          width: 2,
        ),
      ),
      child: ClipOval(
        child: blurAmount > 0
            ? Stack(
                children: [
                  SizedBox(width: size, height: size, child: base),
                  BackdropFilter(
                    filter: ImageFilter.blur(
                      sigmaX: blurAmount,
                      sigmaY: blurAmount,
                    ),
                    child: Container(color: Colors.transparent),
                  ),
                ],
              )
            : base,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final mysteryPhrase = _profile?['mystery_phrase'] ?? '';
    final seriesTitle = _profile?['series_title'] ?? '';
    final threeWords = _profile?['three_words'];
    final List<String> words = threeWords is List
        ? List<String>.from(threeWords)
        : [];

    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 33, 33, 33),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator(color: Colors.white))
          : NestedScrollView(
              headerSliverBuilder: (context, _) => [
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // ── AppBar ────────────────────────────────
                      SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 16, 0),
                          child: Row(
                            children: [
                              GestureDetector(
                                onTap: () => Navigator.pop(context),
                                child: Container(
                                  width: 38,
                                  height: 38,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withOpacity(0.08),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.12),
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
                              // Solde Sparks
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  color: Colors.white.withOpacity(0.07),
                                  border: Border.all(
                                    color: const Color.fromARGB(
                                      255,
                                      107,
                                      151,
                                      227,
                                    ).withOpacity(0.3),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      '⚡',
                                      style: TextStyle(fontSize: 13),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '$_mySparks Sparks',
                                      style: const TextStyle(
                                        color: Color.fromARGB(
                                          255,
                                          107,
                                          151,
                                          227,
                                        ),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),

                      const SizedBox(height: 20),

                      // ── Avatar + Identité ─────────────────────
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            // Avatar
                            Stack(
                              clipBehavior: Clip.none,
                              alignment: Alignment.center,
                              children: [
                                _buildAvatar(90),
                                // Badge niveau
                                Positioned(
                                  bottom: -4,
                                  right: -4,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(10),
                                      gradient: const LinearGradient(
                                        colors: [
                                          Color.fromARGB(255, 0, 0, 2),
                                          Color.fromARGB(255, 107, 151, 227),
                                        ],
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                      ),
                                      border: Border.all(
                                        color: const Color.fromARGB(
                                          255,
                                          33,
                                          33,
                                          33,
                                        ),
                                        width: 2,
                                      ),
                                    ),
                                    child: Text(
                                      'Niv. $_visibleLevel',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 9,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 14),

                            // Nom (flouté si niveau 0)
                            _visibleLevel >= 1
                                ? Text(
                                    _visibleName,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 22,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  )
                                : ClipRRect(
                                    borderRadius: BorderRadius.circular(8),
                                    child: BackdropFilter(
                                      filter: ImageFilter.blur(
                                        sigmaX: 8,
                                        sigmaY: 8,
                                      ),
                                      child: Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                          vertical: 4,
                                        ),
                                        color: Colors.white.withOpacity(0.05),
                                        child: const Text(
                                          '??? ???',
                                          style: TextStyle(
                                            color: Colors.transparent,
                                            fontSize: 22,
                                            fontWeight: FontWeight.w800,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),

                            const SizedBox(height: 6),

                            // 3 mots
                            if (words.isNotEmpty)
                              Wrap(
                                spacing: 6,
                                children: words
                                    .map(
                                      (w) => Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                          color: Colors.white.withOpacity(0.07),
                                          border: Border.all(
                                            color: Colors.white.withOpacity(
                                              0.12,
                                            ),
                                          ),
                                        ),
                                        child: Text(
                                          w,
                                          style: TextStyle(
                                            color: Colors.white.withOpacity(
                                              0.65,
                                            ),
                                            fontSize: 11,
                                          ),
                                        ),
                                      ),
                                    )
                                    .toList(),
                              ),

                            const SizedBox(height: 12),

                            // Phrase mystérieuse (toujours visible)
                            if (mysteryPhrase.isNotEmpty)
                              Text(
                                '"$mysteryPhrase"',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.55),
                                  fontSize: 13,
                                  fontStyle: FontStyle.italic,
                                  height: 1.5,
                                ),
                              ),

                            // Titre de série (niveau 1+)
                            if (seriesTitle.isNotEmpty &&
                                _visibleLevel >= 1) ...[
                              const SizedBox(height: 10),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(10),
                                  color: const Color.fromARGB(
                                    255,
                                    107,
                                    151,
                                    227,
                                  ).withOpacity(0.1),
                                  border: Border.all(
                                    color: const Color.fromARGB(
                                      255,
                                      107,
                                      151,
                                      227,
                                    ).withOpacity(0.25),
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Text(
                                      '🎬',
                                      style: TextStyle(fontSize: 12),
                                    ),
                                    const SizedBox(width: 6),
                                    Flexible(
                                      child: Text(
                                        seriesTitle,
                                        style: const TextStyle(
                                          color: Color.fromARGB(
                                            255,
                                            107,
                                            151,
                                            227,
                                          ),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],

                            const SizedBox(height: 16),

                            // Stats
                            Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                _StatChip(
                                  count: _followersCount,
                                  label: 'abonnés',
                                ),
                                Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  child: Text(
                                    '·',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.3),
                                    ),
                                  ),
                                ),
                                _StatChip(
                                  count: _followingCount,
                                  label: 'abonnements',
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 20),

                      // ── Barre de progression des niveaux ──────
                      if (!_isOwnProfile)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: _LevelProgressBar(
                            currentLevel: _visibleLevel,
                            onUnlock: _isUnlocking ? null : _unlockNextLevel,
                            isUnlocking: _isUnlocking,
                            mySparks: _mySparks,
                          ),
                        ),

                      const SizedBox(height: 16),

                      // ── Boutons actions ───────────────────────
                      if (!_isOwnProfile)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 20),
                          child: Row(
                            children: [
                              Expanded(
                                child: GestureDetector(
                                  onTap: _toggleFollow,
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 250),
                                    height: 42,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(13),
                                      gradient: _isFollowing
                                          ? null
                                          : const LinearGradient(
                                              colors: [
                                                Color.fromARGB(255, 0, 0, 2),
                                                Color.fromARGB(
                                                  255,
                                                  107,
                                                  151,
                                                  227,
                                                ),
                                                Color.fromARGB(255, 0, 0, 2),
                                              ],
                                              begin: Alignment.topLeft,
                                              end: Alignment.bottomRight,
                                            ),
                                      color: _isFollowing
                                          ? Colors.white.withOpacity(0.08)
                                          : null,
                                      border: _isFollowing
                                          ? Border.all(
                                              color: Colors.white.withOpacity(
                                                0.2,
                                              ),
                                            )
                                          : null,
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      _isFollowing ? 'Abonné ✓' : 'Suivre',
                                      style: TextStyle(
                                        color: _isFollowing
                                            ? Colors.white.withOpacity(0.7)
                                            : Colors.white,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: GestureDetector(
                                  onTap: () => _openChat(context),
                                  child: Container(
                                    height: 42,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(13),
                                      color: Colors.white.withOpacity(0.08),
                                      border: Border.all(
                                        color: Colors.white.withOpacity(0.2),
                                      ),
                                    ),
                                    alignment: Alignment.center,
                                    child: Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        Icon(
                                          Icons.chat_bubble_outline_rounded,
                                          color: Colors.white.withOpacity(0.8),
                                          size: 15,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Écrire',
                                          style: TextStyle(
                                            color: Colors.white.withOpacity(
                                              0.8,
                                            ),
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Bouton Sparks
                              GestureDetector(
                                onTap: () => showSparksTransferDialog(
                                  context: context,
                                  supabase: _supabase,
                                  currentUserId: _currentUserId,
                                  targetUserId: widget.userId,
                                  targetName: _visibleName,
                                  onSuccess: (amount) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '⚡ $amount Sparks envoyés à $_visibleName !',
                                        ),
                                        backgroundColor: const Color(
                                          0xFFFFD60A,
                                        ).withOpacity(0.9),
                                        behavior: SnackBarBehavior.floating,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        margin: const EdgeInsets.all(16),
                                      ),
                                    );
                                  },
                                ),
                                child: Container(
                                  width: 42,
                                  height: 42,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(13),
                                    color: const Color(
                                      0xFFFFD60A,
                                    ).withOpacity(0.12),
                                    border: Border.all(
                                      color: const Color(
                                        0xFFFFD60A,
                                      ).withOpacity(0.35),
                                    ),
                                  ),
                                  child: const Center(
                                    child: Text(
                                      '⚡',
                                      style: TextStyle(fontSize: 20),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                      const SizedBox(height: 20),
                    ],
                  ),
                ),

                // TabBar
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _TabBarDelegate(
                    TabBar(
                      controller: _tabController,
                      labelColor: Colors.white,
                      unselectedLabelColor: Colors.white38,
                      indicatorColor: Colors.white,
                      indicatorWeight: 2,
                      labelStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      dividerColor: Colors.white12,
                      tabs: [
                        Tab(
                          icon: const Icon(Icons.notes_rounded, size: 16),
                          text: 'Textes (${_textPosts.length})',
                        ),
                        Tab(
                          icon: const Icon(
                            Icons.photo_library_outlined,
                            size: 16,
                          ),
                          text: 'Médias (${_mediaPosts.length})',
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              body: _visibleLevel < 3
                  ? _buildLockedContent()
                  : TabBarView(
                      controller: _tabController,
                      children: [
                        _textPosts.isEmpty
                            ? _emptyState(
                                Icons.notes_rounded,
                                'Aucun post écrit',
                              )
                            : ListView.builder(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 12,
                                  horizontal: 16,
                                ),
                                itemCount: _textPosts.length,
                                itemBuilder: (_, i) {
                                  final post = _textPosts[i];
                                  return GestureDetector(
                                    onTap: () => Navigator.push(
                                      context,
                                      PageRouteBuilder(
                                        pageBuilder: (_, animation, __) =>
                                            FadeTransition(
                                              opacity: animation,
                                              child: PostScreen(
                                                post: post,
                                                author: _profile,
                                              ),
                                            ),
                                        transitionDuration: const Duration(
                                          milliseconds: 300,
                                        ),
                                      ),
                                    ),
                                    child: Container(
                                      margin: const EdgeInsets.only(bottom: 10),
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(16),
                                        gradient: const LinearGradient(
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                          colors: [
                                            Color.fromARGB(255, 0, 0, 2),
                                            Color.fromARGB(255, 123, 122, 122),
                                          ],
                                        ),
                                        border: Border.all(
                                          color: Colors.white.withOpacity(0.1),
                                        ),
                                      ),
                                      child: Text(
                                        post['content'] ?? '',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.9),
                                          fontSize: 14,
                                          height: 1.5,
                                        ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                        _mediaPosts.isEmpty
                            ? _emptyState(
                                Icons.photo_library_outlined,
                                'Aucun média',
                              )
                            : SingleChildScrollView(
                                padding: const EdgeInsets.fromLTRB(
                                  10,
                                  10,
                                  10,
                                  40,
                                ),
                                child: _ProfileMasonryGrid(posts: _mediaPosts),
                              ),
                      ],
                    ),
            ),
    );
  }

  // Contenu verrouillé (niveau < 3)
  Widget _buildLockedContent() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(0.06),
              border: Border.all(
                color: const Color.fromARGB(
                  255,
                  107,
                  151,
                  227,
                ).withOpacity(0.3),
              ),
            ),
            child: const Icon(
              Icons.lock_rounded,
              color: Color.fromARGB(255, 107, 151, 227),
              size: 30,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Contenu verrouillé',
            style: TextStyle(
              color: Colors.white,
              fontSize: 17,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Débloque le niveau 3 pour voir\nles posts de cet utilisateur',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withOpacity(0.4),
              fontSize: 13,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: _isUnlocking ? null : _unlockNextLevel,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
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
                  const Text('⚡', style: TextStyle(fontSize: 14)),
                  const SizedBox(width: 6),
                  Text(
                    'Débloquer — ${_levelCost[_unlockedLevel + 1] ?? 0} Sparks',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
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

  Widget _emptyState(IconData icon, String label) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, color: Colors.white.withOpacity(0.2), size: 44),
          const SizedBox(height: 12),
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withOpacity(0.35),
              fontSize: 15,
            ),
          ),
        ],
      ),
    );
  }
}

// ── Barre de progression des niveaux ─────────────────────────
class _LevelProgressBar extends StatelessWidget {
  final int currentLevel;
  final VoidCallback? onUnlock;
  final bool isUnlocking;
  final int mySparks;
  const _LevelProgressBar({
    required this.currentLevel,
    this.onUnlock,
    required this.isUnlocking,
    required this.mySparks,
  });

  @override
  Widget build(BuildContext context) {
    final nextLevel = currentLevel + 1;
    final cost = _levelCost[nextLevel];
    final canUnlock = cost != null && mySparks >= cost;

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: Colors.white.withOpacity(0.05),
            border: Border.all(color: Colors.white.withOpacity(0.1)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    'Niveau débloqué',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.5),
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.5,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    '$currentLevel / 5',
                    style: const TextStyle(
                      color: Color.fromARGB(255, 107, 151, 227),
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Barre niveaux
              Row(
                children: List.generate(5, (i) {
                  final level = i + 1;
                  final unlocked = level <= currentLevel;
                  return Expanded(
                    child: Container(
                      height: 5,
                      margin: EdgeInsets.only(right: i < 4 ? 4 : 0),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(3),
                        color: unlocked
                            ? const Color.fromARGB(255, 107, 151, 227)
                            : Colors.white.withOpacity(0.1),
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _levelLabel[currentLevel] ?? '',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (nextLevel <= 5)
                          Text(
                            'Prochain : ${_levelLabel[nextLevel] ?? ''} — $cost Sparks',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.35),
                              fontSize: 11,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (nextLevel <= 5)
                    GestureDetector(
                      onTap: onUnlock,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          gradient: canUnlock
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
                          color: canUnlock
                              ? null
                              : Colors.white.withOpacity(0.06),
                          border: Border.all(
                            color: canUnlock
                                ? Colors.transparent
                                : Colors.white.withOpacity(0.1),
                          ),
                        ),
                        child: isUnlocking
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Text(
                                    '⚡',
                                    style: TextStyle(fontSize: 11),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    '$cost',
                                    style: TextStyle(
                                      color: canUnlock
                                          ? Colors.white
                                          : Colors.white.withOpacity(0.3),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ],
                              ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Widgets utilitaires ───────────────────────────────────────
class _StatChip extends StatelessWidget {
  final int count;
  final String label;
  const _StatChip({required this.count, required this.label});

  @override
  Widget build(BuildContext context) {
    return RichText(
      text: TextSpan(
        children: [
          TextSpan(
            text: '$count ',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
              fontSize: 14,
            ),
          ),
          TextSpan(
            text: label,
            style: TextStyle(
              color: Colors.white.withOpacity(0.45),
              fontSize: 14,
            ),
          ),
        ],
      ),
    );
  }
}

class _TabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  const _TabBarDelegate(this.tabBar);
  @override
  double get minExtent => tabBar.preferredSize.height;
  @override
  double get maxExtent => tabBar.preferredSize.height;
  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) => Container(color: const Color.fromARGB(255, 33, 33, 33), child: tabBar);
  @override
  bool shouldRebuild(_TabBarDelegate old) => false;
}

class _ProfileMasonryGrid extends StatelessWidget {
  final List<Map<String, dynamic>> posts;
  const _ProfileMasonryGrid({required this.posts});

  @override
  Widget build(BuildContext context) {
    final left = <Map<String, dynamic>>[];
    final right = <Map<String, dynamic>>[];
    for (var i = 0; i < posts.length; i++) {
      if (i.isEven) {
        left.add(posts[i]);
      } else {
        right.add(posts[i]);
      }
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            children: left.map((p) => _MediaCard(post: p)).toList(),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            children: right.map((p) => _MediaCard(post: p)).toList(),
          ),
        ),
      ],
    );
  }
}

class _MediaCard extends StatelessWidget {
  final Map<String, dynamic> post;
  const _MediaCard({required this.post});

  @override
  Widget build(BuildContext context) {
    final mediaUrl = post['media_url'];
    final content = post['content'] ?? '';

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        if (post['media_type'] == 'video') {
          Navigator.push(
            context,
            PageRouteBuilder(
              pageBuilder: (_, animation, __) => FadeTransition(
                opacity: animation,
                child: VideoScreen(
                  onBack: () => Navigator.pop(context),
                  initialVideoId: post['id'],
                ),
              ),
              transitionDuration: const Duration(milliseconds: 300),
            ),
          );
        } else {
          Navigator.push(
            context,
            PageRouteBuilder(
              pageBuilder: (_, animation, __) => FadeTransition(
                opacity: animation,
                child: PostScreen(post: post),
              ),
              transitionDuration: const Duration(milliseconds: 300),
            ),
          );
        }
      },
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Hero(
          tag: 'post_${post['id']}',
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withOpacity(0.08)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (mediaUrl != null && post['media_type'] == 'video')
                    Container(
                      width: double.infinity,
                      height: 120,
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [Color(0xFF1A1A2E), Color(0xFF16213E)],
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          Icon(
                            Icons.smart_display_rounded,
                            color: Colors.white.withOpacity(0.15),
                            size: 48,
                          ),
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withOpacity(0.15),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.3),
                              ),
                            ),
                            child: const Icon(
                              Icons.play_arrow_rounded,
                              color: Colors.white,
                              size: 22,
                            ),
                          ),
                          Positioned(
                            bottom: 6,
                            left: 8,
                            child: _ViewsBadge(views: post['views_count'] ?? 0),
                          ),
                        ],
                      ),
                    )
                  else if (mediaUrl != null)
                    Stack(
                      children: [
                        Image.network(
                          mediaUrl,
                          width: double.infinity,
                          fit: BoxFit.cover,
                          loadingBuilder: (_, child, progress) =>
                              progress == null
                              ? child
                              : Container(
                                  height: 100,
                                  color: Colors.white.withOpacity(0.05),
                                  child: const Center(
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2,
                                    ),
                                  ),
                                ),
                          errorBuilder: (_, __, ___) => Container(
                            height: 80,
                            color: Colors.white.withOpacity(0.05),
                            child: Center(
                              child: Icon(
                                Icons.broken_image_rounded,
                                color: Colors.white.withOpacity(0.2),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 6,
                          left: 8,
                          child: _ViewsBadge(views: post['views_count'] ?? 0),
                        ),
                      ],
                    ),
                  if (content.isNotEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.fromLTRB(8, 6, 8, 8),
                      color: Colors.black.withOpacity(0.3),
                      child: Text(
                        content,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.75),
                          fontSize: 11,
                          height: 1.4,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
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

class _ViewsBadge extends StatelessWidget {
  final int views;
  const _ViewsBadge({required this.views});
  String _format(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
    return '$n';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.55),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.remove_red_eye_rounded,
            color: Colors.white.withOpacity(0.9),
            size: 11,
          ),
          const SizedBox(width: 3),
          Text(
            _format(views),
            style: TextStyle(
              color: Colors.white.withOpacity(0.9),
              fontSize: 10,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

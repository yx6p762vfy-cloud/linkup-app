import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';
import '../../utils/platform_helper.dart';
import '../../services/auth_services.dart';
import '../../services/sparks_service.dart';
import '../creator/creator_dashboard_screen.dart';

class SettingsScreen extends StatefulWidget {
  final AuthService authService;
  const SettingsScreen({super.key, required this.authService});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  final _supabase = Supabase.instance.client;
  String get _userId => _supabase.auth.currentUser!.id;

  Map<String, dynamic>? _profile;
  Map<String, dynamic> _missions = {};
  bool _isLoading = true;

  int get _sparks => (_profile?['sparks_balance'] ?? 0) as int;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final profile = await _supabase
          .from('profiles')
          .select()
          .eq('id', _userId)
          .single();
      final missions = await SparksService.getTodayMissions();
      if (mounted) {
        setState(() {
          _profile = Map<String, dynamic>.from(profile);
          _missions = missions;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final name = _profile?['name'] ?? 'Mon compte';
    final photoUrl = _profile?['photo_url'];

    final sections = [
      {
        'icon': Icons.palette_outlined,
        'label': 'Thèmes',
        'subtitle': 'Apparence, couleurs, police',
        'color': const Color.fromARGB(255, 107, 151, 227),
        'onTap': () {},
      },
      {
        'icon': Icons.bar_chart_rounded,
        'label': 'Statistiques',
        'subtitle': 'Activité, messages envoyés',
        'color': const Color(0xFF30D158),
        'onTap': () {},
      },
      {
        'icon': Icons.diamond_outlined,
        'label': 'Espace Créateur',
        'subtitle': 'Gains, retraits, transactions',
        'color': const Color(0xFFFF9F0A),
        'onTap': () => Navigator.push(
          context,
          MaterialPageRoute(builder: (_) => const CreatorDashboardScreen()),
        ),
      },
      {
        'icon': Icons.bookmark_outline_rounded,
        'label': 'Enregistrements',
        'subtitle': 'Posts sauvegardés',
        'color': const Color(0xFFBF5AF2),
        'onTap': () {},
      },
      {
        'icon': Icons.lock_outline_rounded,
        'label': 'Confidentialité',
        'subtitle': 'Visibilité, blocages, données',
        'color': const Color(0xFF64D2FF),
        'onTap': () {},
      },
      {
        'icon': Icons.manage_accounts_rounded,
        'label': 'Espace compte',
        'subtitle': 'Gérer et changer de compte',
        'color': const Color(0xFFFF375F),
        'onTap': () => _showCompteSheet(context),
      },
    ];

    return Scaffold(
      body: Container(
        color: const Color.fromARGB(255, 33, 33, 33),
        child: _isLoading
            ? const Center(
                child: CircularProgressIndicator(color: Colors.white),
              )
            : SingleChildScrollView(
                child: Column(
                  children: [
                    // ── AppBar ──────────────────────────────────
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
                                margin: const EdgeInsets.only(right: 12),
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
                            const Text(
                              'Paramètres',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 28,
                                fontWeight: FontWeight.w700,
                                letterSpacing: -0.5,
                              ),
                            ),
                            const Spacer(),
                            // Solde Sparks appbar
                            GestureDetector(
                              onTap: () => _showSparksSheet(context),
                              child: Container(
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
                                      '$_sparks',
                                      style: const TextStyle(
                                        color: Color.fromARGB(
                                          255,
                                          107,
                                          151,
                                          227,
                                        ),
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    const SizedBox(height: 28),

                    // ── Avatar ──────────────────────────────────
                    Container(
                      width: 80,
                      height: 80,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: photoUrl == null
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
                        boxShadow: [
                          BoxShadow(
                            color: const Color.fromARGB(
                              255,
                              107,
                              151,
                              227,
                            ).withOpacity(0.3),
                            blurRadius: 24,
                            spreadRadius: 2,
                          ),
                        ],
                      ),
                      child: photoUrl != null
                          ? ClipOval(
                              child: Image.network(
                                photoUrl,
                                fit: BoxFit.cover,
                                width: 80,
                                height: 80,
                              ),
                            )
                          : const Icon(
                              Icons.person_rounded,
                              color: Colors.white,
                              size: 38,
                            ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      name,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Gérer mes paramètres',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.4),
                        fontSize: 13,
                      ),
                    ),

                    const SizedBox(height: 24),

                    // ── Bloc Sparks + Missions ──────────────────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: _SparksMissionsCard(
                        sparks: _sparks,
                        missions: _missions,
                        onTapSparks: () => _showSparksSheet(context),
                      ),
                    ),

                    const SizedBox(height: 16),

                    // ── Sections paramètres ─────────────────────
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                          child: Container(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(24),
                              gradient: LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: [
                                  Colors.white.withOpacity(0.08),
                                  Colors.white.withOpacity(0.03),
                                ],
                              ),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.1),
                              ),
                            ),
                            child: Column(
                              children: sections.asMap().entries.map((entry) {
                                final i = entry.key;
                                final item = entry.value;
                                final isLast = i == sections.length - 1;
                                return Column(
                                  children: [
                                    GestureDetector(
                                      onTap: () {
                                        HapticFeedback.lightImpact();
                                        (item['onTap'] as VoidCallback)();
                                      },
                                      child: Container(
                                        color: Colors.transparent,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 20,
                                          vertical: 16,
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 40,
                                              height: 40,
                                              decoration: BoxDecoration(
                                                borderRadius:
                                                    BorderRadius.circular(12),
                                                color: (item['color'] as Color)
                                                    .withOpacity(0.15),
                                              ),
                                              child: Icon(
                                                item['icon'] as IconData,
                                                color: item['color'] as Color,
                                                size: 20,
                                              ),
                                            ),
                                            const SizedBox(width: 16),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    item['label'] as String,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    item['subtitle'] as String,
                                                    style: TextStyle(
                                                      color: Colors.white
                                                          .withOpacity(0.4),
                                                      fontSize: 12,
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            Icon(
                                              Icons.chevron_right_rounded,
                                              color: Colors.white.withOpacity(
                                                0.25,
                                              ),
                                              size: 20,
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                    if (!isLast)
                                      Divider(
                                        color: Colors.white.withOpacity(0.07),
                                        height: 1,
                                        indent: 76,
                                        endIndent: 20,
                                      ),
                                  ],
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 40),
                  ],
                ),
              ),
      ),
    );
  }

  // ── Sheet Sparks (historique) ───────────────────────────────
  void _showSparksSheet(BuildContext context) {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _SparksHistorySheet(sparks: _sparks),
    );
  }

  void _showCompteSheet(BuildContext context) {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 40),
            decoration: BoxDecoration(
              color: const Color(0xFF1A1A1A),
              border: Border(
                top: BorderSide(color: Colors.white.withOpacity(0.1)),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'Espace compte',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Gère tes comptes LinkUp',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.4),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 24),
                GestureDetector(
                  onTap: () {
                    Navigator.pop(context);
                    HapticFeedback.lightImpact();
                  },
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: Colors.white.withOpacity(0.06),
                      border: Border.all(color: Colors.white.withOpacity(0.1)),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              colors: [
                                Color.fromARGB(255, 0, 0, 2),
                                Color.fromARGB(255, 107, 151, 227),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: const Icon(
                            Icons.person_add_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Ajouter un compte',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Connecte un autre compte LinkUp',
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
                          color: Colors.white.withOpacity(0.25),
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () async {
                    Navigator.pop(context);
                    HapticFeedback.mediumImpact();
                    final confirm = await showDialog<bool>(
                      context: context,
                      builder: (_) => BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                        child: AlertDialog(
                          backgroundColor: const Color(0xFF1C1C1E),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                          ),
                          title: const Text(
                            'Déconnexion',
                            style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          content: Text(
                            'Tu veux vraiment te déconnecter ?',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.6),
                            ),
                          ),
                          actions: [
                            TextButton(
                              onPressed: () => Navigator.pop(context, false),
                              child: Text(
                                'Annuler',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.5),
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => Navigator.pop(context, true),
                              child: const Text(
                                'Déconnexion',
                                style: TextStyle(
                                  color: Color(0xFFFF375F),
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                    if (confirm == true) {
                      await widget.authService.signOut();
                      if (context.mounted) {
                        Navigator.pushReplacementNamed(context, '/');
                      }
                    }
                  },
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: const Color(0xFFFF375F).withOpacity(0.07),
                      border: Border.all(
                        color: const Color(0xFFFF375F).withOpacity(0.2),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: const Color(0xFFFF375F).withOpacity(0.15),
                          ),
                          child: const Icon(
                            Icons.logout_rounded,
                            color: Color(0xFFFF375F),
                            size: 20,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Déconnexion',
                                style: TextStyle(
                                  color: Color(0xFFFF375F),
                                  fontSize: 15,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Quitter ce compte',
                                style: TextStyle(
                                  color: const Color(
                                    0xFFFF375F,
                                  ).withOpacity(0.5),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(
                          Icons.chevron_right_rounded,
                          color: const Color(0xFFFF375F).withOpacity(0.3),
                          size: 20,
                        ),
                      ],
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
}

// ── Carte Sparks + Missions ───────────────────────────────────
class _SparksMissionsCard extends StatelessWidget {
  final int sparks;
  final Map<String, dynamic> missions;
  final VoidCallback onTapSparks;

  const _SparksMissionsCard({
    required this.sparks,
    required this.missions,
    required this.onTapSparks,
  });

  @override
  Widget build(BuildContext context) {
    final likedDone = missions['liked_post'] == true;
    final commentedDone = missions['commented_post'] == true;
    final postedDone = missions['posted_content'] == true;
    final conversationDone = missions['started_conversation'] == true;
    final bonusClaimed = missions['bonus_claimed'] == true;
    final allDone =
        likedDone && commentedDone && postedDone && conversationDone;

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                const Color.fromARGB(255, 107, 151, 227).withOpacity(0.12),
                Colors.white.withOpacity(0.04),
              ],
            ),
            border: Border.all(
              color: const Color.fromARGB(255, 107, 151, 227).withOpacity(0.25),
            ),
          ),
          child: Column(
            children: [
              // ── Solde Sparks ──────────────────────────────
              GestureDetector(
                onTap: onTapSparks,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 14),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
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
                        child: const Center(
                          child: Text('⚡', style: TextStyle(fontSize: 22)),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Mes Sparks',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Tap pour voir l\'historique',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.35),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Text(
                            '$sparks',
                            style: const TextStyle(
                              color: Color.fromARGB(255, 107, 151, 227),
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            'Sparks',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.35),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        Icons.chevron_right_rounded,
                        color: Colors.white.withOpacity(0.25),
                        size: 18,
                      ),
                    ],
                  ),
                ),
              ),

              Divider(color: Colors.white.withOpacity(0.07), height: 1),

              // ── Missions du jour ──────────────────────────
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Missions du jour',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        if (allDone && bonusClaimed)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: const Color(0xFF30D158).withOpacity(0.15),
                            ),
                            child: const Text(
                              '+25 Sparks bonus ✓',
                              style: TextStyle(
                                color: Color(0xFF30D158),
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          )
                        else if (allDone)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(8),
                              color: const Color.fromARGB(
                                255,
                                107,
                                151,
                                227,
                              ).withOpacity(0.15),
                            ),
                            child: const Text(
                              'Bonus en cours...',
                              style: TextStyle(
                                color: Color.fromARGB(255, 107, 151, 227),
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _MissionTile(
                      label: 'Liker un post',
                      reward: '+2',
                      done: likedDone,
                      icon: Icons.favorite_rounded,
                    ),
                    const SizedBox(height: 8),
                    _MissionTile(
                      label: 'Commenter un post',
                      reward: '+5',
                      done: commentedDone,
                      icon: Icons.chat_bubble_rounded,
                    ),
                    const SizedBox(height: 8),
                    _MissionTile(
                      label: 'Publier un contenu',
                      reward: '+10',
                      done: postedDone,
                      icon: Icons.add_box_rounded,
                    ),
                    const SizedBox(height: 8),
                    _MissionTile(
                      label: 'Commencer une discussion',
                      reward: '+8',
                      done: conversationDone,
                      icon: Icons.forum_rounded,
                    ),
                    if (!allDone) ...[
                      const SizedBox(height: 10),
                      Text(
                        'Complete les 4 missions → +25 Sparks bonus 🎁',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.3),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _MissionTile extends StatelessWidget {
  final String label;
  final String reward;
  final bool done;
  final IconData icon;
  const _MissionTile({
    required this.label,
    required this.reward,
    required this.done,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            color: done
                ? const Color(0xFF30D158).withOpacity(0.15)
                : Colors.white.withOpacity(0.06),
          ),
          child: Icon(
            done ? Icons.check_rounded : icon,
            color: done
                ? const Color(0xFF30D158)
                : Colors.white.withOpacity(0.3),
            size: 16,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: TextStyle(
              color: done ? Colors.white.withOpacity(0.5) : Colors.white,
              fontSize: 13,
              decoration: done ? TextDecoration.lineThrough : null,
              decorationColor: Colors.white.withOpacity(0.3),
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            color: done
                ? const Color(0xFF30D158).withOpacity(0.1)
                : const Color.fromARGB(255, 107, 151, 227).withOpacity(0.1),
          ),
          child: Text(
            reward,
            style: TextStyle(
              color: done
                  ? const Color(0xFF30D158)
                  : const Color.fromARGB(255, 107, 151, 227),
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );
  }
}

// ── Sheet historique Sparks ───────────────────────────────────
class _SparksHistorySheet extends StatefulWidget {
  final int sparks;
  const _SparksHistorySheet({required this.sparks});

  @override
  State<_SparksHistorySheet> createState() => _SparksHistorySheetState();
}

class _SparksHistorySheetState extends State<_SparksHistorySheet> {
  List<Map<String, dynamic>> _history = [];
  bool _isLoading = true;
  final _supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    _loadHistory();
    _checkPaymentReturn();
  }

  // Détecte si l'utilisateur revient d'un paiement Stripe réussi
  void _checkPaymentReturn() {
    if (!kIsWeb) return;
    final url = getCurrentUrl();
    if (url.contains('payment=success')) {
      Future.delayed(const Duration(milliseconds: 500), () {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                '✅ Paiement réussi ! Tes Sparks arrivent dans quelques secondes.',
              ),
              backgroundColor: const Color(0xFF30D158).withOpacity(0.9),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              margin: const EdgeInsets.all(16),
              duration: const Duration(seconds: 4),
            ),
          );
          replaceUrl('/');
        }
      });
    }
  }

  Future<void> _buyPack(int sparks, int priceCents) async {
    try {
      final userId = _supabase.auth.currentUser!.id;

      final response = await _supabase.functions.invoke(
        'create-payment',
        body: {
          'sparks_amount': sparks,
          'price_cents': priceCents,
          'user_id': userId,
        },
        headers: {'Content-Type': 'application/json'},
      );

      final url = response.data?['url'];
      if (url != null) {
        openExternalUrl(url);
      } else {
        throw Exception(response.data?['error'] ?? 'Pas d\'URL reçue');
      }
    } catch (e) {
      print('Exception: $e');
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur : $e'),
            backgroundColor: Colors.red.withOpacity(0.85),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            margin: const EdgeInsets.all(16),
          ),
        );
      }
    }
  }

  void _showBuySheet() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 40),
            decoration: BoxDecoration(
              color: const Color.fromARGB(240, 16, 16, 24),
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(28),
              ),
              border: Border(
                top: BorderSide(color: Colors.white.withOpacity(0.1)),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  '⚡ Acheter des Sparks',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Soutiens tes créateurs favoris',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.4),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 24),
                // Packs
                ...[
                  {'sparks': 100, 'price': 99, 'label': 'Starter', 'bonus': ''},
                  {
                    'sparks': 500,
                    'price': 449,
                    'label': 'Popular',
                    'bonus': '+50 offerts',
                  },
                  {
                    'sparks': 1000,
                    'price': 799,
                    'label': 'Pro',
                    'bonus': '+150 offerts',
                  },
                  {
                    'sparks': 5000,
                    'price': 3499,
                    'label': 'Elite',
                    'bonus': '+1000 offerts',
                  },
                ].map((pack) {
                  final sparks = pack['sparks'] as int;
                  final price = pack['price'] as int;
                  final label = pack['label'] as String;
                  final bonus = pack['bonus'] as String;
                  final isPopular = label == 'Popular';
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: GestureDetector(
                      onTap: () {
                        Navigator.pop(context);
                        _buyPack(sparks, price);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
                          gradient: isPopular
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
                          color: isPopular
                              ? null
                              : Colors.white.withOpacity(0.06),
                          border: Border.all(
                            color: isPopular
                                ? Colors.transparent
                                : Colors.white.withOpacity(0.1),
                          ),
                        ),
                        child: Row(
                          children: [
                            const Text('⚡', style: TextStyle(fontSize: 22)),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        '$sparks Sparks',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      if (bonus.isNotEmpty) ...[
                                        const SizedBox(width: 8),
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 6,
                                            vertical: 2,
                                          ),
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              6,
                                            ),
                                            color: const Color(
                                              0xFF30D158,
                                            ).withOpacity(0.2),
                                          ),
                                          child: Text(
                                            bonus,
                                            style: const TextStyle(
                                              color: Color(0xFF30D158),
                                              fontSize: 10,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                  Text(
                                    label,
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.45),
                                      fontSize: 12,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            Text(
                              '${(price / 100).toStringAsFixed(2)} €',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Icon(
                              Icons.chevron_right_rounded,
                              color: Colors.white.withOpacity(0.4),
                              size: 18,
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                }),
                const SizedBox(height: 8),
                Text(
                  'Paiement sécurisé par Stripe 🔒',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.25),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _loadHistory() async {
    final h = await SparksService.getHistory();
    if (mounted) {
      setState(() {
        _history = h;
        _isLoading = false;
      });
    }
  }

  String _reasonLabel(String reason) {
    switch (reason) {
      case 'liked_post':
        return 'Tu as aimé un post';
      case 'commented_post':
        return 'Tu as commenté un post';
      case 'posted_content':
        return 'Tu as publié un contenu';
      case 'received_like':
        return 'Ton post a été aimé';
      case 'daily_missions_bonus':
        return 'Bonus missions quotidiennes 🎁';
      default:
        if (reason.startsWith('unlock_profile')) return 'Débloquage de profil';
        return reason;
    }
  }

  IconData _reasonIcon(String reason) {
    if (reason.contains('like')) return Icons.favorite_rounded;
    if (reason.contains('comment')) return Icons.chat_bubble_rounded;
    if (reason.contains('post')) return Icons.add_box_rounded;
    if (reason.contains('unlock')) return Icons.lock_open_rounded;
    if (reason.contains('bonus')) return Icons.card_giftcard_rounded;
    return Icons.bolt_rounded;
  }

  String _formatTime(String? raw) {
    if (raw == null) return '';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return "À l'instant";
    if (diff.inHours < 1) return 'Il y a ${diff.inMinutes} min';
    if (diff.inDays < 1) return 'Il y a ${diff.inHours} h';
    return 'Il y a ${diff.inDays} j';
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
        child: Container(
          height: MediaQuery.of(context).size.height * 0.75,
          decoration: BoxDecoration(
            color: const Color.fromARGB(230, 20, 20, 20),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(color: Colors.white.withOpacity(0.12)),
            ),
          ),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Colors.white.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
                child: Row(
                  children: [
                    const Text('⚡', style: TextStyle(fontSize: 22)),
                    const SizedBox(width: 10),
                    const Text(
                      'Mes Sparks',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    GestureDetector(
                      onTap: _showBuySheet,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(12),
                          color: const Color(0xFF30D158).withOpacity(0.15),
                          border: Border.all(
                            color: const Color(0xFF30D158).withOpacity(0.3),
                          ),
                        ),
                        child: const Row(
                          children: [
                            Icon(
                              Icons.add_rounded,
                              color: Color(0xFF30D158),
                              size: 14,
                            ),
                            SizedBox(width: 4),
                            Text(
                              'Acheter',
                              style: TextStyle(
                                color: Color(0xFF30D158),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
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
                      child: Text(
                        '${widget.sparks} Sparks',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Comment gagner
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: Colors.white.withOpacity(0.04),
                    border: Border.all(color: Colors.white.withOpacity(0.08)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _SparkBadge(
                        icon: Icons.favorite_rounded,
                        label: '+2',
                        sublabel: 'Liker',
                      ),
                      _SparkBadge(
                        icon: Icons.chat_bubble_rounded,
                        label: '+5',
                        sublabel: 'Commenter',
                      ),
                      _SparkBadge(
                        icon: Icons.add_box_rounded,
                        label: '+10',
                        sublabel: 'Publier',
                      ),
                      _SparkBadge(
                        icon: Icons.star_rounded,
                        label: '+3',
                        sublabel: 'Reçu like',
                      ),
                    ],
                  ),
                ),
              ),

              Divider(color: Colors.white.withOpacity(0.08)),

              Padding(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
                child: Row(
                  children: [
                    Text(
                      'Historique',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.5),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),

              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : _history.isEmpty
                    ? Center(
                        child: Text(
                          'Aucune transaction',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.3),
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: _history.length,
                        separatorBuilder: (_, __) => Divider(
                          color: Colors.white.withOpacity(0.05),
                          height: 1,
                          indent: 60,
                        ),
                        itemBuilder: (_, i) {
                          final tx = _history[i];
                          final amount = (tx['amount'] ?? 0) as int;
                          final reason = tx['reason']?.toString() ?? '';
                          final isEarn = amount > 0;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 4,
                            ),
                            leading: Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                color: isEarn
                                    ? const Color(0xFF30D158).withOpacity(0.12)
                                    : const Color(0xFFFF375F).withOpacity(0.12),
                              ),
                              child: Icon(
                                _reasonIcon(reason),
                                color: isEarn
                                    ? const Color(0xFF30D158)
                                    : const Color(0xFFFF375F),
                                size: 18,
                              ),
                            ),
                            title: Text(
                              _reasonLabel(reason),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            subtitle: Text(
                              _formatTime(tx['created_at']?.toString()),
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.3),
                                fontSize: 11,
                              ),
                            ),
                            trailing: Text(
                              '${isEarn ? '+' : ''}$amount ⚡',
                              style: TextStyle(
                                color: isEarn
                                    ? const Color(0xFF30D158)
                                    : const Color(0xFFFF375F),
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SparkBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  final String sublabel;
  const _SparkBadge({
    required this.icon,
    required this.label,
    required this.sublabel,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Icon(icon, color: const Color.fromARGB(255, 107, 151, 227), size: 18),
        const SizedBox(height: 3),
        Text(
          label,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 13,
            fontWeight: FontWeight.w800,
          ),
        ),
        Text(
          sublabel,
          style: TextStyle(color: Colors.white.withOpacity(0.35), fontSize: 10),
        ),
      ],
    );
  }
}

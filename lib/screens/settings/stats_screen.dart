import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  final _supabase = Supabase.instance.client;
  String get _userId => _supabase.auth.currentUser!.id;

  bool _isLoading = true;

  // Stats posts
  int _totalPosts = 0;
  int _totalLikesReceived = 0;
  int _totalViews = 0;
  int _totalComments = 0;

  // Stats messages
  int _totalMessagesSent = 0;
  int _totalConversations = 0;

  // Stats profil
  int _followers = 0;
  int _following = 0;

  @override
  void initState() {
    super.initState();
    _loadStats();
  }

  Future<void> _loadStats() async {
    try {
      // Posts
      final posts = await _supabase
          .from('posts')
          .select('likes, views_count, comments_count')
          .eq('user_id', _userId);

      int likesReceived = 0;
      int views = 0;
      int comments = 0;
      for (final p in posts as List) {
        final likes = p['likes'];
        if (likes is List) likesReceived += likes.length;
        views += (p['views_count'] ?? 0) as int;
        comments += (p['comments_count'] ?? 0) as int;
      }

      // Messages envoyés
      final msgs = await _supabase
          .from('messages')
          .select('id')
          .eq('sender_id', _userId);

      // Conversations
      final convos = await _supabase
          .from('conversations')
          .select('participants');
      int myConvos = 0;
      for (final c in convos as List) {
        final parts = c['participants'];
        if (parts is List && parts.contains(_userId)) myConvos++;
      }

      // Profil
      final profile = await _supabase
          .from('profiles')
          .select('followers, following')
          .eq('id', _userId)
          .single();

      final followers = profile['followers'];
      final following = profile['following'];

      if (mounted) {
        setState(() {
          _totalPosts = (posts as List).length;
          _totalLikesReceived = likesReceived;
          _totalViews = views;
          _totalComments = comments;
          _totalMessagesSent = (msgs as List).length;
          _totalConversations = myConvos;
          _followers = followers is List ? followers.length : 0;
          _following = following is List ? following.length : 0;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 33, 33, 33),
      body: Column(
        children: [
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
                    'Statistiques',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: _loadStats,
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withOpacity(0.08),
                      ),
                      child: Icon(
                        Icons.refresh_rounded,
                        color: Colors.white.withOpacity(0.7),
                        size: 18,
                      ),
                    ),
                  ),
                ],
              ),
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
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 28, 16, 40),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Profil ──────────────────────────────
                        _SectionTitle(label: 'PROFIL'),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _StatCard(
                                icon: Icons.people_rounded,
                                label: 'Abonnés',
                                value: _format(_followers),
                                color: const Color.fromARGB(255, 107, 151, 227),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _StatCard(
                                icon: Icons.person_add_rounded,
                                label: 'Abonnements',
                                value: _format(_following),
                                color: const Color(0xFFBF5AF2),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 28),

                        // ── Posts ───────────────────────────────
                        _SectionTitle(label: 'CONTENU'),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _StatCard(
                                icon: Icons.grid_view_rounded,
                                label: 'Posts publiés',
                                value: _format(_totalPosts),
                                color: const Color(0xFF30D158),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _StatCard(
                                icon: Icons.favorite_rounded,
                                label: 'Likes reçus',
                                value: _format(_totalLikesReceived),
                                color: const Color(0xFFFF375F),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _StatCard(
                                icon: Icons.remove_red_eye_rounded,
                                label: 'Vues totales',
                                value: _format(_totalViews),
                                color: const Color(0xFFFFD60A),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _StatCard(
                                icon: Icons.chat_bubble_rounded,
                                label: 'Commentaires',
                                value: _format(_totalComments),
                                color: const Color(0xFFFF9F0A),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 28),

                        // ── Messages ────────────────────────────
                        _SectionTitle(label: 'MESSAGES'),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            Expanded(
                              child: _StatCard(
                                icon: Icons.send_rounded,
                                label: 'Messages envoyés',
                                value: _format(_totalMessagesSent),
                                color: const Color(0xFF5E5CE6),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _StatCard(
                                icon: Icons.forum_rounded,
                                label: 'Conversations',
                                value: _format(_totalConversations),
                                color: const Color(0xFF64D2FF),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 28),

                        // ── Taux d'engagement ────────────────────
                        if (_totalPosts > 0) ...[
                          _SectionTitle(label: 'ENGAGEMENT'),
                          const SizedBox(height: 12),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                              child: Container(
                                padding: const EdgeInsets.all(20),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  color: Colors.white.withOpacity(0.05),
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.1),
                                  ),
                                ),
                                child: Column(
                                  children: [
                                    _EngagementRow(
                                      label: 'Likes par post',
                                      value: (_totalLikesReceived / _totalPosts)
                                          .toStringAsFixed(1),
                                      icon: Icons.favorite_rounded,
                                      color: const Color(0xFFFF375F),
                                    ),
                                    const SizedBox(height: 12),
                                    _EngagementRow(
                                      label: 'Vues par post',
                                      value: (_totalViews / _totalPosts)
                                          .toStringAsFixed(0),
                                      icon: Icons.remove_red_eye_rounded,
                                      color: const Color(0xFFFFD60A),
                                    ),
                                    const SizedBox(height: 12),
                                    _EngagementRow(
                                      label: 'Commentaires par post',
                                      value: (_totalComments / _totalPosts)
                                          .toStringAsFixed(1),
                                      icon: Icons.chat_bubble_rounded,
                                      color: const Color(0xFFFF9F0A),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  String _format(int n) {
    if (n >= 1000000) return '${(n / 1000000).toStringAsFixed(1)}M';
    if (n >= 1000) return '${(n / 1000).toStringAsFixed(1)}k';
    return '$n';
  }
}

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

class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;
  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(16),
    child: BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Colors.white.withOpacity(0.05),
          border: Border.all(color: Colors.white.withOpacity(0.1)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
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
            const SizedBox(height: 12),
            Text(
              value,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              label,
              style: TextStyle(
                color: Colors.white.withOpacity(0.4),
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _EngagementRow extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color color;
  const _EngagementRow({
    required this.label,
    required this.value,
    required this.icon,
    required this.color,
  });
  @override
  Widget build(BuildContext context) => Row(
    children: [
      Icon(icon, color: color, size: 16),
      const SizedBox(width: 10),
      Expanded(
        child: Text(
          label,
          style: TextStyle(color: Colors.white.withOpacity(0.7), fontSize: 13),
        ),
      ),
      Text(
        value,
        style: const TextStyle(
          color: Colors.white,
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
      ),
    ],
  );
}

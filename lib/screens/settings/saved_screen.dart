import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../post/post_screen.dart';
import '../profile/user_profile_screen.dart';

class SavedScreen extends StatefulWidget {
  const SavedScreen({super.key});

  @override
  State<SavedScreen> createState() => _SavedScreenState();
}

class _SavedScreenState extends State<SavedScreen>
    with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  String get _userId => _supabase.auth.currentUser!.id;

  late TabController _tabController;
  List<Map<String, dynamic>> _savedPosts = [];
  List<Map<String, dynamic>> _visitedProfiles = [];
  bool _isLoadingPosts = true;
  bool _isLoadingProfiles = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _loadSavedPosts();
    _loadVisitedProfiles();
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _loadSavedPosts() async {
    try {
      final data = await _supabase
          .from('saved_posts')
          .select('post_id, created_at')
          .eq('user_id', _userId)
          .order('created_at', ascending: false);

      final postIds = (data as List)
          .map((s) => s['post_id'].toString())
          .toList();
      if (postIds.isEmpty) {
        if (mounted) setState(() => _isLoadingPosts = false);
        return;
      }

      final posts = await _supabase
          .from('posts')
          .select()
          .inFilter('id', postIds);

      if (mounted) {
        setState(() {
          _savedPosts = List<Map<String, dynamic>>.from(posts);
          _isLoadingPosts = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingPosts = false);
    }
  }

  Future<void> _loadVisitedProfiles() async {
    try {
      final data = await _supabase
          .from('profile_visits')
          .select('visited_id, visited_at')
          .eq('visitor_id', _userId)
          .order('visited_at', ascending: false)
          .limit(50);

      final visitedIds = (data as List)
          .map((v) => v['visited_id'].toString())
          .toSet()
          .toList();

      if (visitedIds.isEmpty) {
        if (mounted) setState(() => _isLoadingProfiles = false);
        return;
      }

      final profiles = await _supabase
          .from('profiles')
          .select('id, name, photo_url, mystery_phrase')
          .inFilter('id', visitedIds);

      if (mounted) {
        setState(() {
          _visitedProfiles = List<Map<String, dynamic>>.from(profiles);
          _isLoadingProfiles = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoadingProfiles = false);
    }
  }

  Future<void> _unsavePost(String postId) async {
    try {
      await _supabase
          .from('saved_posts')
          .delete()
          .eq('user_id', _userId)
          .eq('post_id', postId);
      setState(
        () => _savedPosts.removeWhere((p) => p['id'].toString() == postId),
      );
      HapticFeedback.lightImpact();
    } catch (_) {}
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
                    'Enregistrements',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),

          // TabBar
          Padding(
            padding: const EdgeInsets.only(top: 16),
            child: TabBar(
              controller: _tabController,
              labelColor: Colors.white,
              unselectedLabelColor: Colors.white38,
              indicatorColor: const Color.fromARGB(255, 107, 151, 227),
              indicatorWeight: 2,
              dividerColor: Colors.white12,
              labelStyle: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
              tabs: [
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.bookmark_rounded, size: 15),
                      const SizedBox(width: 6),
                      Text('Posts (${_savedPosts.length})'),
                    ],
                  ),
                ),
                Tab(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.history_rounded, size: 15),
                      const SizedBox(width: 6),
                      Text('Visités (${_visitedProfiles.length})'),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Contenu
          Expanded(
            child: TabBarView(
              controller: _tabController,
              children: [
                // ── Posts sauvegardés ─────────────────────────
                _isLoadingPosts
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : _savedPosts.isEmpty
                    ? _EmptyState(
                        icon: Icons.bookmark_border_rounded,
                        title: 'Aucun post sauvegardé',
                        subtitle:
                            'Appuie sur 🔖 sur un post pour le sauvegarder',
                      )
                    : RefreshIndicator(
                        onRefresh: _loadSavedPosts,
                        color: const Color.fromARGB(255, 107, 151, 227),
                        backgroundColor: const Color.fromARGB(255, 33, 33, 33),
                        child: ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                          itemCount: _savedPosts.length,
                          itemBuilder: (_, i) {
                            final post = _savedPosts[i];
                            final mediaUrl = post['media_url'];
                            final content = post['content'] ?? '';
                            final isImage =
                                post['media_type'] == 'image' &&
                                mediaUrl != null;
                            return GestureDetector(
                              onTap: () => Navigator.push(
                                context,
                                PageRouteBuilder(
                                  pageBuilder: (_, anim, __) => FadeTransition(
                                    opacity: anim,
                                    child: PostScreen(post: post),
                                  ),
                                  transitionDuration: const Duration(
                                    milliseconds: 250,
                                  ),
                                ),
                              ),
                              child: Container(
                                margin: const EdgeInsets.only(bottom: 10),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(16),
                                  color: Colors.white.withOpacity(0.05),
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.08),
                                  ),
                                ),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.circular(16),
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      if (isImage)
                                        Image.network(
                                          mediaUrl,
                                          width: double.infinity,
                                          height: 180,
                                          fit: BoxFit.cover,
                                        ),
                                      Padding(
                                        padding: const EdgeInsets.all(12),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Text(
                                                content.isEmpty
                                                    ? (isImage
                                                          ? '📷 Photo'
                                                          : 'Post')
                                                    : content,
                                                style: TextStyle(
                                                  color: Colors.white
                                                      .withOpacity(0.85),
                                                  fontSize: 13,
                                                  height: 1.4,
                                                ),
                                                maxLines: 2,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            GestureDetector(
                                              onTap: () => _unsavePost(
                                                post['id'].toString(),
                                              ),
                                              child: Container(
                                                padding: const EdgeInsets.all(
                                                  6,
                                                ),
                                                decoration: BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: Colors.white
                                                      .withOpacity(0.08),
                                                ),
                                                child: Icon(
                                                  Icons.bookmark_remove_rounded,
                                                  color: const Color(
                                                    0xFFBF5AF2,
                                                  ),
                                                  size: 18,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            );
                          },
                        ),
                      ),

                // ── Profils visités ───────────────────────────
                _isLoadingProfiles
                    ? const Center(
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      )
                    : _visitedProfiles.isEmpty
                    ? _EmptyState(
                        icon: Icons.history_rounded,
                        title: 'Aucun profil visité',
                        subtitle: 'Les profils que tu visites apparaîtront ici',
                      )
                    : RefreshIndicator(
                        onRefresh: _loadVisitedProfiles,
                        color: const Color.fromARGB(255, 107, 151, 227),
                        backgroundColor: const Color.fromARGB(255, 33, 33, 33),
                        child: ListView.separated(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 40),
                          itemCount: _visitedProfiles.length,
                          separatorBuilder: (_, __) => Divider(
                            color: Colors.white.withOpacity(0.06),
                            height: 1,
                          ),
                          itemBuilder: (_, i) {
                            final profile = _visitedProfiles[i];
                            final name = profile['name'] ?? 'Utilisateur';
                            final photo = profile['photo_url'];
                            final phrase = profile['mystery_phrase'] ?? '';
                            return GestureDetector(
                              onTap: () {
                                HapticFeedback.lightImpact();
                                Navigator.push(
                                  context,
                                  PageRouteBuilder(
                                    pageBuilder: (_, anim, __) =>
                                        FadeTransition(
                                          opacity: anim,
                                          child: UserProfileScreen(
                                            userId: profile['id'],
                                          ),
                                        ),
                                    transitionDuration: const Duration(
                                      milliseconds: 250,
                                    ),
                                  ),
                                );
                              },
                              child: Container(
                                color: Colors.transparent,
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 4,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 46,
                                      height: 46,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white.withOpacity(0.08),
                                      ),
                                      child: photo != null
                                          ? ClipOval(
                                              child: Image.network(
                                                photo,
                                                fit: BoxFit.cover,
                                              ),
                                            )
                                          : Center(
                                              child: Text(
                                                name[0].toUpperCase(),
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 18,
                                                ),
                                              ),
                                            ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            name,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 15,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          if (phrase.isNotEmpty)
                                            Text(
                                              phrase,
                                              style: TextStyle(
                                                color: Colors.white.withOpacity(
                                                  0.4,
                                                ),
                                                fontSize: 12,
                                                fontStyle: FontStyle.italic,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      Icons.arrow_forward_ios_rounded,
                                      color: Colors.white.withOpacity(0.2),
                                      size: 14,
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  const _EmptyState({
    required this.icon,
    required this.title,
    required this.subtitle,
  });
  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon, color: Colors.white.withOpacity(0.15), size: 52),
        const SizedBox(height: 14),
        Text(
          title,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 17,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 40),
          child: Text(
            subtitle,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withOpacity(0.4),
              fontSize: 13,
            ),
          ),
        ),
      ],
    ),
  );
}

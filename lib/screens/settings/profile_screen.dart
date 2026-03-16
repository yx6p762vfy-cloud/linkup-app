import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';
import '../feed/image_helper.dart';
import '../post/post_screen.dart';
import '../video/video_screen.dart';
import 'settings_screen.dart';
import '../../services/auth_services.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  final _imageHelper = ImageHelper();
  String get _userId => _supabase.auth.currentUser!.id;

  Map<String, dynamic>? _profile;
  List<Map<String, dynamic>> _posts = [];
  bool _isLoading = true;

  late TabController _tabController;

  List<Map<String, dynamic>> get _textPosts =>
      _posts.where((p) => p['media_type'] == 'text').toList();

  List<Map<String, dynamic>> get _mediaPosts => _posts
      .where((p) => p['media_type'] == 'image' || p['media_type'] == 'video')
      .toList();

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
          .eq('id', _userId)
          .single();
      final posts = await _supabase
          .from('posts')
          .select()
          .eq('user_id', _userId)
          .order('created_at', ascending: false);
      if (mounted) {
        setState(() {
          _profile = profile;
          _posts = List<Map<String, dynamic>>.from(posts);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  int get _followersCount {
    final f = _profile?['followers'];
    if (f is List) return f.length;
    return 0;
  }

  int get _followingCount {
    final f = _profile?['following'];
    if (f is List) return f.length;
    return 0;
  }

  void _openEditSheet() {
    final nameCtrl = TextEditingController(text: _profile?['name'] ?? '');
    final bioCtrl = TextEditingController(text: _profile?['bio'] ?? '');
    Uint8List? newAvatarBytes;
    String? newAvatarMime;
    bool isSaving = false;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setModal) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
              child: Container(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 36),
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
                      'Modifier le profil',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 24),
                    Center(
                      child: GestureDetector(
                        onTap: () async {
                          final picked = await _imageHelper.pickImage();
                          if (picked != null) {
                            setModal(() {
                              newAvatarBytes = (picked as PlatformFile).bytes;
                              newAvatarMime =
                                  (picked as PlatformFile).extension;
                            });
                          }
                        },
                        child: Stack(
                          children: [
                            Container(
                              width: 80,
                              height: 80,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withOpacity(0.1),
                              ),
                              child: newAvatarBytes != null
                                  ? ClipOval(
                                      child: Image.memory(
                                        newAvatarBytes!,
                                        fit: BoxFit.cover,
                                        width: 80,
                                        height: 80,
                                      ),
                                    )
                                  : _profile?['photo_url'] != null
                                  ? ClipOval(
                                      child: Image.network(
                                        _profile!['photo_url'],
                                        fit: BoxFit.cover,
                                        width: 80,
                                        height: 80,
                                        errorBuilder: (_, __, ___) =>
                                            const Icon(
                                              Icons.person_rounded,
                                              color: Colors.white,
                                              size: 36,
                                            ),
                                      ),
                                    )
                                  : const Icon(
                                      Icons.person_rounded,
                                      color: Colors.white,
                                      size: 36,
                                    ),
                            ),
                            Positioned(
                              bottom: 0,
                              right: 0,
                              child: Container(
                                width: 26,
                                height: 26,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white,
                                  border: Border.all(
                                    color: const Color(0xFF1A1A1A),
                                    width: 2,
                                  ),
                                ),
                                child: const Icon(
                                  Icons.add_rounded,
                                  color: Colors.black,
                                  size: 16,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _EditField(
                      controller: nameCtrl,
                      label: "Nom d'utilisateur",
                      icon: Icons.person_outline_rounded,
                    ),
                    const SizedBox(height: 12),
                    _EditField(
                      controller: bioCtrl,
                      label: 'Bio',
                      icon: Icons.edit_note_rounded,
                      maxLines: 3,
                    ),
                    const SizedBox(height: 24),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: GestureDetector(
                        onTap: isSaving
                            ? null
                            : () async {
                                setModal(() => isSaving = true);
                                HapticFeedback.mediumImpact();
                                try {
                                  String? photoUrl = _profile?['photo_url'];
                                  if (newAvatarBytes != null) {
                                    final ext = newAvatarMime == 'image/png'
                                        ? 'png'
                                        : 'jpg';
                                    final fileName = '${_userId}_avatar.$ext';
                                    await _supabase.storage
                                        .from('avatars')
                                        .uploadBinary(
                                          fileName,
                                          newAvatarBytes!,
                                          fileOptions: FileOptions(
                                            contentType:
                                                newAvatarMime ?? 'image/jpeg',
                                            upsert: true,
                                          ),
                                        );
                                    photoUrl = _supabase.storage
                                        .from('avatars')
                                        .getPublicUrl(fileName);
                                  }
                                  await _supabase
                                      .from('profiles')
                                      .update({
                                        'name': nameCtrl.text.trim(),
                                        'bio': bioCtrl.text.trim(),
                                        'photo_url': ?photoUrl,
                                      })
                                      .eq('id', _userId);
                                  Navigator.pop(context);
                                  _loadData();
                                } catch (e) {
                                  setModal(() => isSaving = false);
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Erreur: $e'),
                                      backgroundColor: Colors.red.withOpacity(
                                        0.85,
                                      ),
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(16),
                                      ),
                                      margin: const EdgeInsets.all(16),
                                    ),
                                  );
                                }
                              },
                        child: Container(
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(14),
                            color: Colors.white,
                          ),
                          alignment: Alignment.center,
                          child: isSaving
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    color: Colors.black,
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : const Text(
                                  'Enregistrer',
                                  style: TextStyle(
                                    color: Colors.black,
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
          ),
        ),
      ),
    );
  }

  Widget _buildProfileSkeleton(BuildContext context) {
    return Container(
      color: const Color.fromARGB(255, 18, 18, 28),
      child: SingleChildScrollView(
        physics: const NeverScrollableScrollPhysics(),
        child: Column(
          children: [
            Shimmer.fromColors(
              baseColor: Colors.white.withOpacity(0.07),
              highlightColor: Colors.white.withOpacity(0.15),
              child: Container(
                height: 200,
                color: Colors.white.withOpacity(0.1),
              ),
            ),
            const SizedBox(height: 16),
            Center(
              child: Shimmer.fromColors(
                baseColor: Colors.white.withOpacity(0.07),
                highlightColor: Colors.white.withOpacity(0.15),
                child: Container(
                  width: 80,
                  height: 80,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white10,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Center(
              child: Shimmer.fromColors(
                baseColor: Colors.white.withOpacity(0.07),
                highlightColor: Colors.white.withOpacity(0.15),
                child: Container(
                  width: 140,
                  height: 16,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    color: Colors.white10,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Center(
              child: Shimmer.fromColors(
                baseColor: Colors.white.withOpacity(0.07),
                highlightColor: Colors.white.withOpacity(0.15),
                child: Container(
                  width: 200,
                  height: 12,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(6),
                    color: Colors.white10,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 24),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: GridView.count(
                crossAxisCount: 3,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                crossAxisSpacing: 4,
                mainAxisSpacing: 4,
                children: List.generate(
                  9,
                  (_) => Shimmer.fromColors(
                    baseColor: Colors.white.withOpacity(0.07),
                    highlightColor: Colors.white.withOpacity(0.15),
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white10,
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final name = _profile?['name'] ?? 'Utilisateur';
    final bio = _profile?['bio'] ?? '';
    final photoUrl = _profile?['photo_url'];

    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 33, 33, 33),
      body: _isLoading
          ? _buildProfileSkeleton(context)
          : NestedScrollView(
              headerSliverBuilder: (context, _) => [
                // ── Header profil ───────────────────────────
                SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SafeArea(
                        bottom: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 22,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      name.toLowerCase().replaceAll(' ', '_'),
                                      style: TextStyle(
                                        color: Colors.white.withOpacity(0.45),
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              // Icône paramètres
                              GestureDetector(
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (_) => SettingsScreen(
                                        authService: AuthService(),
                                      ),
                                    ),
                                  );
                                },
                                child: Container(
                                  width: 38,
                                  height: 38,
                                  margin: const EdgeInsets.only(
                                    right: 8,
                                    top: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withOpacity(0.08),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.12),
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.settings_rounded,
                                    color: Colors.white.withOpacity(0.7),
                                    size: 18,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Stack(
                                children: [
                                  Container(
                                    width: 72,
                                    height: 72,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white.withOpacity(0.15),
                                        width: 1.5,
                                      ),
                                    ),
                                    child: photoUrl != null
                                        ? ClipOval(
                                            child: Image.network(
                                              photoUrl,
                                              fit: BoxFit.cover,
                                              width: 72,
                                              height: 72,
                                              errorBuilder: (_, __, ___) =>
                                                  const Icon(
                                                    Icons.person_rounded,
                                                    color: Colors.white,
                                                    size: 32,
                                                  ),
                                            ),
                                          )
                                        : const Icon(
                                            Icons.person_rounded,
                                            color: Colors.white,
                                            size: 32,
                                          ),
                                  ),
                                  Positioned(
                                    bottom: 0,
                                    right: 0,
                                    child: GestureDetector(
                                      onTap: _openEditSheet,
                                      child: Container(
                                        width: 22,
                                        height: 22,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: const Color.fromARGB(
                                            255,
                                            33,
                                            33,
                                            33,
                                          ),
                                          border: Border.all(
                                            color: Colors.white.withOpacity(
                                              0.3,
                                            ),
                                            width: 1.5,
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.add_rounded,
                                          color: Colors.white,
                                          size: 14,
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

                      if (bio.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                          child: Text(
                            bio,
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.85),
                              fontSize: 14,
                              height: 1.5,
                            ),
                          ),
                        ),

                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
                        child: Row(
                          children: [
                            SizedBox(
                              width: 44,
                              height: 24,
                              child: Stack(
                                children: [
                                  Positioned(
                                    left: 0,
                                    child: Container(
                                      width: 24,
                                      height: 24,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white.withOpacity(0.2),
                                        border: Border.all(
                                          color: const Color.fromARGB(
                                            255,
                                            33,
                                            33,
                                            33,
                                          ),
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 16,
                                    child: Container(
                                      width: 24,
                                      height: 24,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Colors.white.withOpacity(0.15),
                                        border: Border.all(
                                          color: const Color.fromARGB(
                                            255,
                                            33,
                                            33,
                                            33,
                                          ),
                                          width: 1.5,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              '$_followersCount abonné${_followersCount > 1 ? 's' : ''}',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.45),
                                fontSize: 14,
                              ),
                            ),
                            const SizedBox(width: 16),
                            Text(
                              '· $_followingCount abonnement${_followingCount > 1 ? 's' : ''}',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.45),
                                fontSize: 14,
                              ),
                            ),
                          ],
                        ),
                      ),

                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
                        child: Row(
                          children: [
                            Expanded(
                              child: GestureDetector(
                                onTap: _openEditSheet,
                                child: Container(
                                  height: 38,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.2),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Row(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      Icon(
                                        Icons.edit_rounded,
                                        color: Colors.white.withOpacity(0.85),
                                        size: 14,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        'Modifier le profil',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.85),
                                          fontSize: 14,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: GestureDetector(
                                onTap: () {},
                                child: Container(
                                  height: 38,
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.2),
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: Text(
                                    'Partager le profil',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.85),
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 24),
                      Divider(color: Colors.white.withOpacity(0.08), height: 1),
                    ],
                  ),
                ),

                // ── TabBar fixe ─────────────────────────────
                SliverPersistentHeader(
                  pinned: true,
                  delegate: _TabBarDelegate(
                    TabBar(
                      controller: _tabController,
                      indicatorColor: Colors.white,
                      indicatorWeight: 1.5,
                      labelColor: Colors.white,
                      unselectedLabelColor: Colors.white38,
                      labelStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      unselectedLabelStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w400,
                      ),
                      tabs: [
                        Tab(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.notes_rounded, size: 16),
                              const SizedBox(width: 6),
                              Text('Textes (${_textPosts.length})'),
                            ],
                          ),
                        ),
                        Tab(
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(
                                Icons.photo_library_outlined,
                                size: 16,
                              ),
                              const SizedBox(width: 6),
                              Text('Médias (${_mediaPosts.length})'),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],

              // ── Corps swipable ──────────────────────────────
              body: TabBarView(
                controller: _tabController,
                children: [
                  // ── Onglet Textes ──────────────────────────
                  _textPosts.isEmpty
                      ? _emptyState(Icons.notes_rounded, 'Aucun post écrit')
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(
                            vertical: 12,
                            horizontal: 16,
                          ),
                          itemCount: _textPosts.length,
                          itemBuilder: (context, index) {
                            final post = _textPosts[index];
                            final content = post['content'] ?? '';
                            final time = _formatTime(post['created_at']);
                            return Container(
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
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    content,
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.9),
                                      fontSize: 14,
                                      height: 1.5,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    time,
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.3),
                                      fontSize: 11,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),

                  // ── Onglet Médias ──────────────────────────
                  _mediaPosts.isEmpty
                      ? _emptyState(Icons.photo_library_outlined, 'Aucun média')
                      : SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(10, 10, 10, 40),
                          child: _ProfileMasonryGrid(posts: _mediaPosts),
                        ),
                ],
              ),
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

  String _formatTime(String? raw) {
    if (raw == null) return '';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return "À l'instant";
    if (diff.inHours < 1) return 'Il y a ${diff.inMinutes} min';
    if (diff.inDays < 1) return 'Il y a ${diff.inHours} h';
    if (diff.inDays < 7) return 'Il y a ${diff.inDays} j';
    return '${dt.day}/${dt.month}/${dt.year}';
  }
}

// ── Delegate pour TabBar pinné ────────────────────────────────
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
  ) {
    return Container(
      color: const Color.fromARGB(255, 33, 33, 33),
      child: tabBar,
    );
  }

  @override
  bool shouldRebuild(_TabBarDelegate oldDelegate) => false;
}

// ── Champ d'édition ───────────────────────────────────────────
class _EditField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final IconData icon;
  final int maxLines;

  const _EditField({
    required this.controller,
    required this.label,
    required this.icon,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(14),
        color: Colors.white.withOpacity(0.07),
        border: Border.all(color: Colors.white.withOpacity(0.1)),
      ),
      child: TextField(
        controller: controller,
        maxLines: maxLines,
        style: const TextStyle(color: Colors.white, fontSize: 15),
        decoration: InputDecoration(
          labelText: label,
          labelStyle: TextStyle(
            color: Colors.white.withOpacity(0.35),
            fontSize: 13,
          ),
          prefixIcon: Icon(
            icon,
            color: Colors.white.withOpacity(0.25),
            size: 18,
          ),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 14,
          ),
        ),
      ),
    );
  }
}

// ── Grille Masonry profil ─────────────────────────────────────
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
            children: left.map((p) => _ProfileMediaCard(post: p)).toList(),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            children: right.map((p) => _ProfileMediaCard(post: p)).toList(),
          ),
        ),
      ],
    );
  }
}

class _ProfileMediaCard extends StatelessWidget {
  final Map<String, dynamic> post;
  const _ProfileMediaCard({required this.post});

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
                    // Miniature vidéo avec icône play
                    Container(
                      width: double.infinity,
                      height: 120,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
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
                          // Durée si disponible
                          Positioned(
                            bottom: 6,
                            right: 8,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withOpacity(0.6),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.videocam_rounded,
                                    color: Colors.white.withOpacity(0.8),
                                    size: 10,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    'Vidéo',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.8),
                                      fontSize: 9,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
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
                    )
                  else
                    Container(
                      height: 80,
                      color: Colors.white.withOpacity(0.05),
                      child: Center(
                        child: Icon(
                          Icons.photo_rounded,
                          color: Colors.white.withOpacity(0.2),
                        ),
                      ),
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

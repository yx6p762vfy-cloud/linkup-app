import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';
import 'dart:typed_data';
import 'image_helper.dart';
import '../post/post_screen.dart';
import '../profile/user_profile_screen.dart';
import '../story/story_viewer_screen.dart';
import '../../services/sparks_service.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});
  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  final _supabase = Supabase.instance.client;
  final _imageHelper = ImageHelper();
  String get _currentUserId => _supabase.auth.currentUser!.id;

  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _allProfiles = [];
  List<Map<String, dynamic>> _notifications = [];
  List<Map<String, dynamic>> _storyGroups = []; // groupés par user
  int get _unreadCount =>
      _notifications.where((n) => n['is_read'] == false).length;

  bool _isLoading = true;
  bool _isSearching = false;
  bool _isSearchLoading = false;
  String _searchQuery = '';
  final _searchController = TextEditingController();

  List<Map<String, dynamic>> get _filteredPosts {
    if (_searchQuery.isEmpty) return _posts;
    final query = _searchQuery.toLowerCase();
    final result = <Map<String, dynamic>>[];
    for (final p in _posts) {
      final content = (p['content'] ?? '').toString().toLowerCase();
      if (content.contains(query)) result.add(p);
    }
    return result;
  }

  List<Map<String, dynamic>> get _filteredUsers {
    if (_searchQuery.isEmpty) return [];
    final query = _searchQuery.toLowerCase();
    final result = <Map<String, dynamic>>[];
    for (final p in _allProfiles) {
      final name = (p['name'] ?? '').toString().toLowerCase();
      if (name.contains(query)) result.add(p);
    }
    return result;
  }

  Uint8List? _capturedBytes;
  String? _capturedMime;
  final _captionController = TextEditingController();
  bool _isPosting = false;

  final _scrollController = ScrollController();
  double _appBarOpacity = 1.0;

  @override
  void initState() {
    super.initState();
    _loadPosts();
    _loadProfiles();
    _loadNotifications();
    _loadStories();
    Stream.periodic(const Duration(seconds: 10)).listen((_) {
      if (mounted) {
        _loadPosts();
        _loadNotifications();
        _loadStories();
      }
    });
    _scrollController.addListener(_onScroll);
  }

  Future<void> _loadNotifications() async {
    try {
      final data = await _supabase
          .from('notifications')
          .select()
          .eq('user_id', _currentUserId)
          .order('created_at', ascending: false)
          .limit(50);
      if (!mounted) return;
      final safe = <Map<String, dynamic>>[];
      if (data is List) {
        for (final item in data) {
          if (item is Map) safe.add(Map<String, dynamic>.from(item));
        }
      }
      setState(() => _notifications = safe);
    } catch (_) {}
  }

  Future<void> _loadStories() async {
    try {
      final cutoff = DateTime.now()
          .subtract(const Duration(hours: 24))
          .toIso8601String();
      final data = await _supabase
          .from('stories')
          .select('*, profiles(id, name, photo_url)')
          .gte('expires_at', cutoff)
          .order('created_at', ascending: false);
      if (!mounted) return;
      final safe = <Map<String, dynamic>>[];
      if (data is List) {
        for (final item in data) {
          if (item is Map) safe.add(Map<String, dynamic>.from(item));
        }
      }
      // Grouper par user_id — ma story en premier
      final Map<String, Map<String, dynamic>> grouped = {};
      for (final s in safe) {
        final uid = s['user_id']?.toString() ?? '';
        if (!grouped.containsKey(uid)) {
          final profile = s['profiles'];
          grouped[uid] = {
            'user_id': uid,
            'user_name': profile is Map ? profile['name'] ?? '???' : '???',
            'user_photo': profile is Map ? profile['photo_url'] : null,
            'stories': <Map<String, dynamic>>[],
            'has_unseen': false,
          };
        }
        final storyMap = Map<String, dynamic>.from(s)..remove('profiles');
        (grouped[uid]!['stories'] as List).add(storyMap);
        final views = List<dynamic>.from(s['views'] ?? []);
        if (!views.contains(_currentUserId)) grouped[uid]!['has_unseen'] = true;
      }
      // Ma story en premier, puis les autres
      final myGroup = grouped.remove(_currentUserId);
      final others = grouped.values.toList();
      final result = <Map<String, dynamic>>[];
      if (myGroup != null) result.add(myGroup);
      result.addAll(others);
      setState(() => _storyGroups = result);
    } catch (_) {}
  }

  Future<void> _markAllRead() async {
    try {
      await _supabase
          .from('notifications')
          .update({'is_read': true})
          .eq('user_id', _currentUserId)
          .eq('is_read', false);
      setState(() {
        for (final n in _notifications) n['is_read'] = true;
      });
    } catch (_) {}
  }

  void _openNotifications(BuildContext context) {
    HapticFeedback.lightImpact();
    _markAllRead();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _NotificationsSheet(
        notifications: _notifications,
        supabase: _supabase,
        currentUserId: _currentUserId,
      ),
    );
  }

  Future<void> _loadProfiles() async {
    try {
      final data = await _supabase.from('profiles').select();
      if (!mounted) return;
      final safe = <Map<String, dynamic>>[];
      if (data is List) {
        for (final item in data) {
          if (item is Map) {
            safe.add(Map<String, dynamic>.from(item));
          }
        }
      }
      setState(() => _allProfiles = safe);
    } catch (_) {}
  }

  void _onScroll() {
    if (!mounted) return;
    final offset = _scrollController.hasClients
        ? _scrollController.offset
        : 0.0;
    if (offset.isNaN || offset.isInfinite) return;
    final safeOffset = offset.clamp(0.0, 200.0);
    double newOpacity;
    if (safeOffset <= 20) {
      newOpacity = 1.0;
    } else if (safeOffset >= 120) {
      newOpacity = 0.0;
    } else {
      newOpacity = 1.0 - (safeOffset - 20.0) / 100.0;
    }
    if ((newOpacity - _appBarOpacity).abs() > 0.01) {
      setState(() => _appBarOpacity = newOpacity);
    }
  }

  Future<void> _loadPosts() async {
    try {
      // Récupérer la liste des abonnements de l'utilisateur courant
      final myProfile = await _supabase
          .from('profiles')
          .select('following')
          .eq('id', _currentUserId)
          .single();

      final following = <String>[
        _currentUserId,
      ]; // toujours inclure ses propres posts
      final raw = myProfile['following'];
      if (raw is List) {
        for (final id in raw) {
          following.add(id.toString());
        }
      }

      // Charger les posts uniquement de ces utilisateurs
      final data = await _supabase
          .from('posts')
          .select()
          .neq('media_type', 'video')
          .inFilter('user_id', following)
          .order('created_at', ascending: false);

      if (!mounted) return;
      final safe = <Map<String, dynamic>>[];
      if (data is List) {
        for (final item in data) {
          if (item is Map) safe.add(Map<String, dynamic>.from(item));
        }
      }
      setState(() {
        _posts = safe;
        _isLoading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> pickAndPreview({bool camera = false}) async {
    final picked = await _imageHelper.pickImage(camera: camera);
    if (picked == null) return;
    // Le feed ne gère que les images, pas les vidéos
    if (picked.mimeType != null && picked.mimeType!.startsWith('video/'))
      return;
    setState(() {
      _capturedBytes = picked.bytes;
      _capturedMime = picked.mimeType;
    });
  }

  Future<void> _postPhoto() async {
    if (_capturedBytes == null) return;
    setState(() => _isPosting = true);
    HapticFeedback.mediumImpact();
    try {
      final ext = _capturedMime == 'image/png' ? 'png' : 'jpg';
      final fileName =
          '${_currentUserId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      await _supabase.storage
          .from('posts')
          .uploadBinary(
            fileName,
            _capturedBytes!,
            fileOptions: FileOptions(
              contentType: _capturedMime ?? 'image/jpeg',
            ),
          );
      final imageUrl = _supabase.storage.from('posts').getPublicUrl(fileName);
      await _supabase.from('posts').insert({
        'user_id': _currentUserId,
        'content': _captionController.text.trim(),
        'media_url': imageUrl,
        'media_type': 'image',
        'likes': [],
        'comments_count': 0,
      });
      _captionController.clear();
      setState(() {
        _capturedBytes = null;
        _capturedMime = null;
        _isPosting = false;
      });
      _loadPosts();
    } catch (e) {
      setState(() => _isPosting = false);
      if (mounted)
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur: $e'),
            backgroundColor: Colors.red.withOpacity(0.85),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            margin: const EdgeInsets.all(16),
          ),
        );
    }
  }

  void showNewPostSheet(BuildContext ctx) {
    final textController = TextEditingController();
    showModalBottomSheet(
      context: ctx,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
            child: Container(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withOpacity(0.12),
                    Colors.white.withOpacity(0.05),
                  ],
                ),
                border: Border(
                  top: BorderSide(color: Colors.white.withOpacity(0.15)),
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
                        color: Colors.white.withOpacity(0.3),
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  const Text(
                    'Nouveau post',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      color: Colors.white.withOpacity(0.07),
                      border: Border.all(color: Colors.white.withOpacity(0.12)),
                    ),
                    child: TextField(
                      controller: textController,
                      autofocus: true,
                      maxLines: 4,
                      style: const TextStyle(color: Colors.white, fontSize: 15),
                      decoration: InputDecoration(
                        hintText: 'Quoi de neuf ?',
                        hintStyle: TextStyle(
                          color: Colors.white.withOpacity(0.35),
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.all(16),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      _MediaButton(
                        icon: Icons.photo_library_rounded,
                        label: 'Galerie',
                        color: const Color.fromARGB(255, 107, 151, 227),
                        onTap: () async {
                          Navigator.pop(ctx);
                          await pickAndPreview();
                        },
                      ),
                      const SizedBox(width: 8),
                      _MediaButton(
                        icon: Icons.camera_alt_rounded,
                        label: 'Caméra',
                        color: const Color(0xFF30D158),
                        onTap: () async {
                          Navigator.pop(ctx);
                          await pickAndPreview(camera: true);
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: GestureDetector(
                      onTap: () async {
                        final content = textController.text.trim();
                        if (content.isEmpty) return;
                        HapticFeedback.mediumImpact();
                        await _supabase.from('posts').insert({
                          'user_id': _currentUserId,
                          'content': content,
                          'media_type': 'text',
                          'likes': [],
                          'comments_count': 0,
                        });
                        Navigator.pop(ctx);
                        _loadPosts();
                      },
                      child: Container(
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
                        alignment: Alignment.center,
                        child: const Text(
                          'Publier',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    final topPadding = MediaQuery.of(context).padding.top;
    const appBarHeight = 60.0;

    return Container(
      color: const Color.fromARGB(255, 18, 18, 28),
      child: Stack(
        children: [
          // ── Bulles glassmorphiques ──────────────────────
          Positioned(
            top: -80,
            left: -60,
            child: Container(
              width: 280,
              height: 280,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color.fromARGB(
                  255,
                  107,
                  151,
                  227,
                ).withOpacity(0.15),
              ),
            ),
          ),
          Positioned(
            top: 250,
            right: -80,
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF6B21A8).withOpacity(0.12),
              ),
            ),
          ),
          Positioned(
            top: 550,
            left: -40,
            child: Container(
              width: 180,
              height: 180,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color(0xFF0F3460).withOpacity(0.18),
              ),
            ),
          ),
          Positioned(
            bottom: 150,
            right: -60,
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: const Color.fromARGB(
                  255,
                  107,
                  151,
                  227,
                ).withOpacity(0.1),
              ),
            ),
          ),
          // ── Contenu scrollable ──────────────────────────
          _isLoading
              ? _buildFeedSkeleton()
              : _filteredPosts.isEmpty && !_isSearching
              ? _buildEmptyState()
              : RefreshIndicator(
                  onRefresh: _loadPosts,
                  color: const Color.fromARGB(255, 107, 151, 227),
                  backgroundColor: const Color.fromARGB(255, 18, 18, 28),
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: EdgeInsets.only(
                      top: topPadding + appBarHeight + 8,
                      left: 10,
                      right: 10,
                      bottom: 100,
                    ),
                    child: Column(
                      children: [
                        if (_capturedBytes != null &&
                            _capturedMime != null &&
                            !_capturedMime!.startsWith('video/'))
                          Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.1),
                              ),
                            ),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Column(
                                children: [
                                  Image.memory(
                                    _capturedBytes!,
                                    width: double.infinity,
                                    height: 200,
                                    fit: BoxFit.cover,
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.all(12),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: TextField(
                                            controller: _captionController,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 14,
                                            ),
                                            decoration: InputDecoration(
                                              hintText: 'Légende...',
                                              hintStyle: TextStyle(
                                                color: Colors.white.withOpacity(
                                                  0.35,
                                                ),
                                              ),
                                              border: InputBorder.none,
                                              isDense: true,
                                            ),
                                          ),
                                        ),
                                        GestureDetector(
                                          onTap: () => setState(() {
                                            _capturedBytes = null;
                                            _capturedMime = null;
                                          }),
                                          child: Icon(
                                            Icons.close_rounded,
                                            color: Colors.white.withOpacity(
                                              0.4,
                                            ),
                                            size: 18,
                                          ),
                                        ),
                                        const SizedBox(width: 8),
                                        GestureDetector(
                                          onTap: _isPosting ? null : _postPhoto,
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 7,
                                            ),
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(20),
                                              gradient: const LinearGradient(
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
                                            ),
                                            child: _isPosting
                                                ? const SizedBox(
                                                    width: 14,
                                                    height: 14,
                                                    child:
                                                        CircularProgressIndicator(
                                                          color: Colors.white,
                                                          strokeWidth: 2,
                                                        ),
                                                  )
                                                : const Text(
                                                    'Partager',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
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
                        if (_isSearching && _searchQuery.isNotEmpty) ...[
                          // ── Section Utilisateurs ──────
                          if (_filteredUsers.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.only(
                                left: 4,
                                bottom: 10,
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.people_outline_rounded,
                                    color: Colors.white38,
                                    size: 14,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Utilisateurs',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.45),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            ...(_filteredUsers.map(
                              (user) => _UserSearchTile(
                                user: user,
                                currentUserId: _currentUserId,
                              ),
                            )),
                            const SizedBox(height: 20),
                          ],
                          // ── Section Posts ─────────────
                          if (_filteredPosts.isNotEmpty) ...[
                            Padding(
                              padding: const EdgeInsets.only(
                                left: 4,
                                bottom: 10,
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.grid_view_rounded,
                                    color: Colors.white38,
                                    size: 14,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'Posts',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.45),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      letterSpacing: 0.5,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            _MasonryGrid(
                              posts: _filteredPosts,
                              currentUserId: _currentUserId,
                              supabase: _supabase,
                              onRefresh: _loadPosts,
                            ),
                          ],
                          // ── Aucun résultat ────────────
                          if (_filteredUsers.isEmpty && _filteredPosts.isEmpty)
                            Padding(
                              padding: const EdgeInsets.only(top: 60),
                              child: Column(
                                children: [
                                  Icon(
                                    Icons.search_off_rounded,
                                    color: Colors.white.withOpacity(0.2),
                                    size: 44,
                                  ),
                                  const SizedBox(height: 12),
                                  Text(
                                    'Aucun résultat pour "$_searchQuery"',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.4),
                                      fontSize: 14,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ] else ...[
                          // ── Stories ───────────────────────
                          if (_storyGroups.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 14),
                              child: _StoriesBar(
                                groups: _storyGroups,
                                currentUserId: _currentUserId,
                                onStoryTap: (index) {
                                  Navigator.push(
                                    context,
                                    PageRouteBuilder(
                                      opaque: false,
                                      pageBuilder: (_, anim, __) =>
                                          FadeTransition(
                                            opacity: anim,
                                            child: StoryViewerScreen(
                                              stories: _storyGroups,
                                              currentUserId: _currentUserId,
                                              initialUserIndex: index,
                                            ),
                                          ),
                                    ),
                                  ).then((_) => _loadStories());
                                },
                              ),
                            ),
                          _MasonryGrid(
                            posts: _filteredPosts,
                            currentUserId: _currentUserId,
                            supabase: _supabase,
                            onRefresh: _loadPosts,
                          ),
                        ],
                      ],
                    ),
                  ),
                ),

          // ── AppBar flottante avec opacité ───────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: Opacity(
              opacity: _appBarOpacity,
              child: ClipRect(
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: Container(
                    color: const Color.fromARGB(180, 18, 18, 28),
                    padding: EdgeInsets.only(
                      top: topPadding,
                      left: 16,
                      right: 16,
                      bottom: 12,
                    ),
                    child: SizedBox(
                      height: appBarHeight - 12,
                      child: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 300),
                        child: _isSearching
                            ? Row(
                                key: const ValueKey('search'),
                                children: [
                                  Expanded(
                                    child: Container(
                                      height: 40,
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(20),
                                        color: Colors.white.withOpacity(0.08),
                                        border: Border.all(
                                          color: Colors.white.withOpacity(0.15),
                                        ),
                                      ),
                                      child: TextField(
                                        controller: _searchController,
                                        autofocus: true,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 14,
                                        ),
                                        decoration: InputDecoration(
                                          hintText: 'Rechercher un post...',
                                          hintStyle: TextStyle(
                                            color: Colors.white.withOpacity(
                                              0.35,
                                            ),
                                            fontSize: 14,
                                          ),
                                          prefixIcon: Icon(
                                            Icons.search_rounded,
                                            color: Colors.white.withOpacity(
                                              0.4,
                                            ),
                                            size: 18,
                                          ),
                                          border: InputBorder.none,
                                          isDense: true,
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                vertical: 11,
                                              ),
                                        ),
                                        onChanged: (v) =>
                                            setState(() => _searchQuery = v),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  GestureDetector(
                                    onTap: () => setState(() {
                                      _isSearching = false;
                                      _searchQuery = '';
                                      _searchController.clear();
                                    }),
                                    child: const Text(
                                      'Annuler',
                                      style: TextStyle(
                                        color: Color.fromARGB(
                                          255,
                                          107,
                                          151,
                                          227,
                                        ),
                                        fontSize: 14,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ),
                                ],
                              )
                            : Stack(
                                key: const ValueKey('normal'),
                                alignment: Alignment.center,
                                children: [
                                  const Center(
                                    child: Text(
                                      'LinkUp',
                                      style: TextStyle(
                                        fontFamily: 'BetaniaPatmos',
                                        color: Colors.white,
                                        fontSize: 26,
                                        fontWeight: FontWeight.w700,
                                        letterSpacing: 1.2,
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    left: 0,
                                    child: GestureDetector(
                                      onTap: () =>
                                          setState(() => _isSearching = true),
                                      child: Container(
                                        padding: const EdgeInsets.all(8),
                                        decoration: BoxDecoration(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          color: Colors.white.withOpacity(0.08),
                                          border: Border.all(
                                            color: Colors.white.withOpacity(
                                              0.12,
                                            ),
                                          ),
                                        ),
                                        child: const Icon(
                                          Icons.search_rounded,
                                          color: Colors.white,
                                          size: 18,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Positioned(
                                    right: 0,
                                    child: GestureDetector(
                                      onTap: () => _openNotifications(context),
                                      child: Stack(
                                        clipBehavior: Clip.none,
                                        children: [
                                          Container(
                                            padding: const EdgeInsets.all(8),
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(12),
                                              color: Colors.white.withOpacity(
                                                0.08,
                                              ),
                                              border: Border.all(
                                                color: Colors.white.withOpacity(
                                                  0.12,
                                                ),
                                              ),
                                            ),
                                            child: Icon(
                                              _unreadCount > 0
                                                  ? Icons.notifications_rounded
                                                  : Icons
                                                        .notifications_none_rounded,
                                              color: _unreadCount > 0
                                                  ? const Color.fromARGB(
                                                      255,
                                                      107,
                                                      151,
                                                      227,
                                                    )
                                                  : Colors.white,
                                              size: 18,
                                            ),
                                          ),
                                          if (_unreadCount > 0)
                                            Positioned(
                                              top: -4,
                                              right: -4,
                                              child: Container(
                                                padding: const EdgeInsets.all(
                                                  3,
                                                ),
                                                decoration: const BoxDecoration(
                                                  shape: BoxShape.circle,
                                                  color: Color(0xFFFF375F),
                                                ),
                                                constraints:
                                                    const BoxConstraints(
                                                      minWidth: 16,
                                                      minHeight: 16,
                                                    ),
                                                child: Text(
                                                  _unreadCount > 9
                                                      ? '9+'
                                                      : '$_unreadCount',
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 9,
                                                    fontWeight: FontWeight.w700,
                                                  ),
                                                  textAlign: TextAlign.center,
                                                ),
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
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeedSkeleton() {
    // Hauteurs aléatoires pour imiter le masonry
    final leftHeights = [160.0, 100.0, 180.0, 120.0];
    final rightHeights = [110.0, 170.0, 90.0, 150.0];
    return SingleChildScrollView(
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(10, 80, 10, 20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Colonne gauche
          Expanded(
            child: Column(
              children: List.generate(
                leftHeights.length,
                (i) => Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Shimmer.fromColors(
                      baseColor: Colors.white.withOpacity(0.07),
                      highlightColor: Colors.white.withOpacity(0.16),
                      child: Container(
                        height: leftHeights[i],
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.06),
                          ),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisAlignment: MainAxisAlignment.end,
                            children: [
                              Container(
                                width: 60,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.15),
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              const SizedBox(height: 5),
                              Container(
                                width: 90,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(4),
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
          ),
          const SizedBox(width: 8),
          // Colonne droite (décalée vers le bas)
          Expanded(
            child: Column(
              children: [
                const SizedBox(height: 24),
                ...List.generate(
                  rightHeights.length,
                  (i) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: Shimmer.fromColors(
                        baseColor: Colors.white.withOpacity(0.07),
                        highlightColor: Colors.white.withOpacity(0.16),
                        child: Container(
                          height: rightHeights[i],
                          decoration: BoxDecoration(
                            color: Colors.white.withOpacity(0.08),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.06),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(10),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Container(
                                  width: 70,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.15),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                ),
                                const SizedBox(height: 5),
                                Container(
                                  width: 100,
                                  height: 8,
                                  decoration: BoxDecoration(
                                    color: Colors.white.withOpacity(0.1),
                                    borderRadius: BorderRadius.circular(4),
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
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('👥', style: TextStyle(fontSize: 56)),
          const SizedBox(height: 16),
          const Text(
            'Ton fil est vide',
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Suis des utilisateurs pour voir leurs posts ici',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white.withOpacity(0.4),
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'ou publie quelque chose !',
            style: TextStyle(
              color: Colors.white.withOpacity(0.25),
              fontSize: 13,
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _captionController.dispose();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }
}

// ── Grille Masonry 2 colonnes ─────────────────────────────────
class _MasonryGrid extends StatelessWidget {
  final List<Map<String, dynamic>> posts;
  final String currentUserId;
  final SupabaseClient supabase;
  final VoidCallback onRefresh;
  const _MasonryGrid({
    required this.posts,
    required this.currentUserId,
    required this.supabase,
    required this.onRefresh,
  });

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
            children: left
                .map(
                  (p) => _MasonryCard(
                    post: p,
                    currentUserId: currentUserId,
                    supabase: supabase,
                    onRefresh: onRefresh,
                  ),
                )
                .toList(),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            children: right
                .map(
                  (p) => _MasonryCard(
                    post: p,
                    currentUserId: currentUserId,
                    supabase: supabase,
                    onRefresh: onRefresh,
                  ),
                )
                .toList(),
          ),
        ),
      ],
    );
  }
}

// ── Card Masonry ──────────────────────────────────────────────
class _MasonryCard extends StatefulWidget {
  final Map<String, dynamic> post;
  final String currentUserId;
  final SupabaseClient supabase;
  final VoidCallback onRefresh;
  const _MasonryCard({
    required this.post,
    required this.currentUserId,
    required this.supabase,
    required this.onRefresh,
  });
  @override
  State<_MasonryCard> createState() => _MasonryCardState();
}

class _MasonryCardState extends State<_MasonryCard> {
  Map<String, dynamic>? _author;
  bool _isNameUnlocked = false;

  @override
  void initState() {
    super.initState();
    _loadAuthor();
  }

  Future<void> _loadAuthor() async {
    try {
      final data = await widget.supabase
          .from('profiles')
          .select()
          .eq('id', widget.post['user_id'])
          .single();
      // Vérifier si le nom est débloqué (propre post OU niveau 1+ débloqué)
      bool unlocked = widget.post['user_id'] == widget.currentUserId;
      if (!unlocked) {
        try {
          final unlock = await widget.supabase
              .from('profile_unlocks')
              .select('level_unlocked')
              .eq('unlocker_id', widget.currentUserId)
              .eq('target_id', widget.post['user_id']);
          if (unlock is List && unlock.isNotEmpty) {
            unlocked = (unlock.first['level_unlocked'] ?? 0) >= 1;
          }
        } catch (_) {}
      }
      if (mounted)
        setState(() {
          _author = data;
          _isNameUnlocked = unlocked;
        });
    } catch (_) {}
  }

  bool get _isLiked {
    final likes = widget.post['likes'];
    if (likes is List) return likes.contains(widget.currentUserId);
    return false;
  }

  int get _likesCount {
    final likes = widget.post['likes'];
    if (likes is List) return likes.length;
    return 0;
  }

  Future<void> _toggleLike() async {
    HapticFeedback.lightImpact();
    final likes = List<dynamic>.from(widget.post['likes'] ?? []);
    final wasLiked = _isLiked;
    if (wasLiked) {
      likes.remove(widget.currentUserId);
    } else {
      likes.add(widget.currentUserId);
    }
    await widget.supabase
        .from('posts')
        .update({'likes': likes})
        .eq('id', widget.post['id']);
    if (!wasLiked) {
      // +2 Sparks pour avoir liké
      await SparksService.earn(2, 'liked_post');
      await SparksService.updateMission('liked_post');
      // +3 Sparks pour le propriétaire du post
      if (widget.post['user_id'] != widget.currentUserId) {
        try {
          final ownerProfile = await widget.supabase
              .from('profiles')
              .select('sparks_balance')
              .eq('id', widget.post['user_id'])
              .single();
          final ownerBalance = (ownerProfile['sparks_balance'] ?? 0) as int;
          await widget.supabase
              .from('profiles')
              .update({'sparks_balance': ownerBalance + 3})
              .eq('id', widget.post['user_id']);
          await widget.supabase.from('sparks_transactions').insert({
            'user_id': widget.post['user_id'],
            'amount': 3,
            'type': 'earn',
            'reason': 'received_like',
          });
        } catch (_) {}
        // Notification
        try {
          await widget.supabase.from('notifications').insert({
            'user_id': widget.post['user_id'],
            'from_user_id': widget.currentUserId,
            'post_id': widget.post['id'],
            'type': 'like',
            'is_read': false,
          });
        } catch (_) {}
      }
      // Vérifier bonus missions
      final bonus = await SparksService.checkMissionBonus();
      if (bonus > 0 && widget.supabase.auth.currentUser != null) {
        // ignore: use_build_context_synchronously
      }
    }
    widget.onRefresh();
  }

  bool get _isMe => widget.post['user_id'] == widget.currentUserId;
  String get _name => _author?['name'] ?? 'Utilisateur';

  void _goToProfile(BuildContext context) {
    if (_author == null) return;
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (_, animation, __) => FadeTransition(
          opacity: animation,
          child: UserProfileScreen(userId: widget.post['user_id']),
        ),
        transitionDuration: const Duration(milliseconds: 250),
      ),
    );
  }

  void _goToPost(BuildContext context) {
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (_, animation, __) => FadeTransition(
          opacity: animation,
          child: PostScreen(post: widget.post, author: _author),
        ),
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }

  @override
  @override
  Widget build(BuildContext context) {
    final mediaUrl = widget.post['media_url'];
    final mediaType = widget.post['media_type'];
    final content = widget.post['content'] ?? '';
    final isImage = mediaType == 'image' && mediaUrl != null;

    // Gradients aléatoires pour posts texte
    const textPostGradients = [
      [
        Color(0xFF0F0C29),
        Color.fromARGB(255, 90, 83, 168),
        Color.fromARGB(255, 103, 103, 178),
      ],
      [Color(0xFF000428), Color(0xFF004E92)],
      [
        Color(0xFF1A1A2E),
        Color.fromARGB(255, 81, 103, 162),
        Color.fromARGB(255, 68, 129, 203),
      ],
      [Color(0xFF0D0D0D), Color(0xFF6B97E3)],
      [Color(0xFF1F1C2C), Color(0xFF928DAB)],
      [
        Color(0xFF0F2027),
        Color.fromARGB(255, 80, 125, 140),
        Color.fromARGB(255, 85, 155, 184),
      ],
      [Color(0xFF1A0533), Color(0xFF6B21A8)],
      [
        Color.fromARGB(255, 25, 24, 24),
        Color.fromARGB(255, 104, 104, 171),
        Color.fromARGB(255, 122, 146, 211),
      ],
      [Color(0xFF0D0D0D), Color.fromARGB(255, 106, 75, 161)],
      [Color(0xFF000000), Color.fromARGB(255, 158, 122, 122)],
      [Color(0xFF0F0C29), Color.fromARGB(255, 152, 152, 213)],
      [Color(0xFF1A0000), Color.fromARGB(255, 105, 65, 65)],
    ];
    final postId = widget.post['id']?.toString() ?? '';
    final gradientIndex = postId.isNotEmpty
        ? postId.codeUnits.fold(0, (a, b) => a + b) % textPostGradients.length
        : 0;
    final gradientColors = textPostGradients[gradientIndex];

    return GestureDetector(
      onTap: () => _goToPost(context),
      child: Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Hero(
            tag: 'post_${widget.post['id']}',
            child: isImage
                ? BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: gradientColors
                              .map((c) => c.withOpacity(0.15))
                              .toList(),
                        ),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.08),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Stack(
                            children: [
                              ClipRRect(
                                borderRadius: const BorderRadius.vertical(
                                  top: Radius.circular(16),
                                ),
                                child: Image.network(
                                  mediaUrl,
                                  width: double.infinity,
                                  fit: BoxFit.cover,
                                  loadingBuilder: (_, child, progress) =>
                                      progress == null
                                      ? child
                                      : Container(
                                          height: 120,
                                          color: Colors.white.withOpacity(0.05),
                                          child: const Center(
                                            child: CircularProgressIndicator(
                                              color: Colors.white,
                                              strokeWidth: 2,
                                            ),
                                          ),
                                        ),
                                  errorBuilder: (_, __, ___) => Container(
                                    height: 100,
                                    color: Colors.white.withOpacity(0.05),
                                    child: Center(
                                      child: Icon(
                                        Icons.broken_image_rounded,
                                        color: Colors.white.withOpacity(0.2),
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                              Positioned(
                                top: 8,
                                left: 8,
                                child: GestureDetector(
                                  onTap: () => _goToProfile(context),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(20),
                                      color: Colors.black.withOpacity(0.55),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Container(
                                          width: 18,
                                          height: 18,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            gradient: LinearGradient(
                                              colors: _isMe
                                                  ? [
                                                      const Color.fromARGB(
                                                        255,
                                                        0,
                                                        0,
                                                        2,
                                                      ),
                                                      const Color.fromARGB(
                                                        255,
                                                        107,
                                                        151,
                                                        227,
                                                      ),
                                                    ]
                                                  : [
                                                      const Color.fromARGB(
                                                        255,
                                                        180,
                                                        180,
                                                        180,
                                                      ),
                                                      const Color(0xFF1A1A1A),
                                                    ],
                                            ),
                                          ),
                                          child: _isNameUnlocked
                                              ? (_author?['photo_url'] != null
                                                    ? ClipOval(
                                                        child: Image.network(
                                                          _author!['photo_url'],
                                                          fit: BoxFit.cover,
                                                        ),
                                                      )
                                                    : Center(
                                                        child: Text(
                                                          _name.isNotEmpty
                                                              ? _name[0]
                                                                    .toUpperCase()
                                                              : '?',
                                                          style:
                                                              const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontSize: 9,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                        ),
                                                      ))
                                              : ImageFiltered(
                                                  imageFilter: ImageFilter.blur(
                                                    sigmaX: 6,
                                                    sigmaY: 6,
                                                  ),
                                                  child:
                                                      _author?['photo_url'] !=
                                                          null
                                                      ? ClipOval(
                                                          child: Image.network(
                                                            _author!['photo_url'],
                                                            fit: BoxFit.cover,
                                                          ),
                                                        )
                                                      : Center(
                                                          child: Text(
                                                            '?',
                                                            style:
                                                                const TextStyle(
                                                                  color: Colors
                                                                      .white,
                                                                  fontSize: 9,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                ),
                                                          ),
                                                        ),
                                                ),
                                        ),
                                        const SizedBox(width: 5),
                                        _isNameUnlocked
                                            ? Text(
                                                _name,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              )
                                            : ImageFiltered(
                                                imageFilter: ImageFilter.blur(
                                                  sigmaX: 4,
                                                  sigmaY: 4,
                                                ),
                                                child: Text(
                                                  _name,
                                                  style: const TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                              ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (content.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 7, 10, 4),
                              child: Text(
                                content,
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.8),
                                  fontSize: 12,
                                  height: 1.4,
                                ),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                            child: Row(
                              children: [
                                GestureDetector(
                                  onTap: _toggleLike,
                                  child: Row(
                                    children: [
                                      Icon(
                                        _isLiked
                                            ? Icons.favorite_rounded
                                            : Icons.favorite_border_rounded,
                                        color: _isLiked
                                            ? const Color(0xFFFF375F)
                                            : Colors.white.withOpacity(0.45),
                                        size: 16,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        '$_likesCount',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.5),
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      color: Colors.white.withOpacity(0.45),
                                      size: 15,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      '${widget.post['comments_count'] ?? 0}',
                                      style: TextStyle(
                                        color: Colors.white.withOpacity(0.5),
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                                const Spacer(),
                                GestureDetector(
                                  onTap: () => HapticFeedback.lightImpact(),
                                  child: Icon(
                                    Icons.ios_share_rounded,
                                    color: Colors.white.withOpacity(0.35),
                                    size: 15,
                                  ),
                                ),
                                if (_isMe) ...[
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () => _showDeleteOption(context),
                                    child: Icon(
                                      Icons.more_horiz_rounded,
                                      color: Colors.white.withOpacity(0.3),
                                      size: 16,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                    child: Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: gradientColors
                              .map((c) => c.withOpacity(0.15))
                              .toList(),
                        ),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.2),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                            child: Row(
                              children: [
                                GestureDetector(
                                  onTap: () => _goToProfile(context),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 26,
                                        height: 26,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          gradient: LinearGradient(
                                            colors: _isMe
                                                ? [
                                                    const Color.fromARGB(
                                                      255,
                                                      0,
                                                      0,
                                                      2,
                                                    ),
                                                    const Color.fromARGB(
                                                      255,
                                                      107,
                                                      151,
                                                      227,
                                                    ),
                                                  ]
                                                : [
                                                    const Color.fromARGB(
                                                      255,
                                                      180,
                                                      180,
                                                      180,
                                                    ),
                                                    const Color(0xFF1A1A1A),
                                                  ],
                                          ),
                                        ),
                                        child: _isNameUnlocked
                                            ? (_author?['photo_url'] != null
                                                  ? ClipOval(
                                                      child: Image.network(
                                                        _author!['photo_url'],
                                                        fit: BoxFit.cover,
                                                      ),
                                                    )
                                                  : Center(
                                                      child: Text(
                                                        _name.isNotEmpty
                                                            ? _name[0]
                                                                  .toUpperCase()
                                                            : '?',
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    ))
                                            : ImageFiltered(
                                                imageFilter: ImageFilter.blur(
                                                  sigmaX: 6,
                                                  sigmaY: 6,
                                                ),
                                                child:
                                                    _author?['photo_url'] !=
                                                        null
                                                    ? ClipOval(
                                                        child: Image.network(
                                                          _author!['photo_url'],
                                                          fit: BoxFit.cover,
                                                        ),
                                                      )
                                                    : Center(
                                                        child: Text(
                                                          '?',
                                                          style:
                                                              const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontSize: 11,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                        ),
                                                      ),
                                              ),
                                      ),
                                      const SizedBox(width: 6),
                                      _isNameUnlocked
                                          ? Text(
                                              _name,
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 12,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            )
                                          : ImageFiltered(
                                              imageFilter: ImageFilter.blur(
                                                sigmaX: 4,
                                                sigmaY: 4,
                                              ),
                                              child: Text(
                                                _name,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 12,
                                                  fontWeight: FontWeight.w600,
                                                ),
                                              ),
                                            ),
                                    ],
                                  ),
                                ),
                                const Spacer(),
                                if (_isMe)
                                  GestureDetector(
                                    onTap: () => _showDeleteOption(context),
                                    child: Icon(
                                      Icons.more_horiz_rounded,
                                      color: Colors.white.withOpacity(0.3),
                                      size: 16,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (content.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                              child: Text(
                                content,
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.9),
                                  fontSize: 13,
                                  height: 1.45,
                                ),
                              ),
                            ),
                          Padding(
                            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
                            child: Row(
                              children: [
                                GestureDetector(
                                  onTap: _toggleLike,
                                  child: Row(
                                    children: [
                                      Icon(
                                        _isLiked
                                            ? Icons.favorite_rounded
                                            : Icons.favorite_border_rounded,
                                        color: _isLiked
                                            ? const Color(0xFFFF375F)
                                            : Colors.white.withOpacity(0.45),
                                        size: 16,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        '$_likesCount',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.5),
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Row(
                                  children: [
                                    Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      color: Colors.white.withOpacity(0.45),
                                      size: 15,
                                    ),
                                    const SizedBox(width: 3),
                                    Text(
                                      '${widget.post['comments_count'] ?? 0}',
                                      style: TextStyle(
                                        color: Colors.white.withOpacity(0.5),
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ),
                                const Spacer(),
                                GestureDetector(
                                  onTap: () => HapticFeedback.lightImpact(),
                                  child: Icon(
                                    Icons.ios_share_rounded,
                                    color: Colors.white.withOpacity(0.35),
                                    size: 15,
                                  ),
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
    );
  }

  void _showDeleteOption(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(
            padding: const EdgeInsets.fromLTRB(0, 16, 0, 32),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  Colors.white.withOpacity(0.12),
                  Colors.white.withOpacity(0.05),
                ],
              ),
              border: Border(
                top: BorderSide(color: Colors.white.withOpacity(0.15)),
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
                      color: Colors.white.withOpacity(0.3),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                ListTile(
                  leading: const Icon(
                    Icons.delete_outline_rounded,
                    color: Color(0xFFFF375F),
                  ),
                  title: const Text(
                    'Supprimer le post',
                    style: TextStyle(
                      color: Color(0xFFFF375F),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  onTap: () async {
                    Navigator.pop(context);
                    await widget.supabase
                        .from('posts')
                        .delete()
                        .eq('id', widget.post['id']);
                    widget.onRefresh();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ── Bouton média ──────────────────────────────────────────────
class _MediaButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  const _MediaButton({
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
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: color.withOpacity(0.12),
          border: Border.all(color: color.withOpacity(0.3)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w500,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Tuile utilisateur dans les résultats de recherche ─────────
class _UserSearchTile extends StatelessWidget {
  final Map<String, dynamic> user;
  final String currentUserId;
  const _UserSearchTile({required this.user, required this.currentUserId});

  @override
  Widget build(BuildContext context) {
    final name = user['name'] ?? 'Utilisateur';
    final photoUrl = user['photo_url'];
    final isMe = user['id'] == currentUserId;
    final followers = user['followers'];
    final followersCount = followers is List ? followers.length : 0;

    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        Navigator.push(
          context,
          PageRouteBuilder(
            pageBuilder: (_, animation, __) => FadeTransition(
              opacity: animation,
              child: UserProfileScreen(userId: user['id']),
            ),
            transitionDuration: const Duration(milliseconds: 250),
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Colors.white.withOpacity(0.05),
          border: Border.all(color: Colors.white.withOpacity(0.08)),
        ),
        child: Row(
          children: [
            // Avatar
            Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: LinearGradient(
                  colors: isMe
                      ? [
                          const Color.fromARGB(255, 0, 0, 2),
                          const Color.fromARGB(255, 107, 151, 227),
                        ]
                      : [
                          const Color.fromARGB(255, 60, 60, 60),
                          const Color.fromARGB(255, 30, 30, 30),
                        ],
                ),
              ),
              child: photoUrl != null
                  ? ClipOval(
                      child: Image.network(
                        photoUrl,
                        fit: BoxFit.cover,
                        width: 46,
                        height: 46,
                        errorBuilder: (_, __, ___) => Center(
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
                    )
                  : Center(
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 18,
                        ),
                      ),
                    ),
            ),
            const SizedBox(width: 12),
            // Nom + abonnés
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        name,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                        ),
                      ),
                      if (isMe) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(6),
                            gradient: const LinearGradient(
                              colors: [
                                Color.fromARGB(255, 0, 0, 2),
                                Color.fromARGB(255, 107, 151, 227),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            ),
                          ),
                          child: const Text(
                            'Toi',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$followersCount abonné${followersCount > 1 ? 's' : ''}',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.4),
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            // Flèche
            Icon(
              Icons.arrow_forward_ios_rounded,
              color: Colors.white.withOpacity(0.2),
              size: 14,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Sheet Notifications ───────────────────────────────────────
class _NotificationsSheet extends StatefulWidget {
  final List<Map<String, dynamic>> notifications;
  final SupabaseClient supabase;
  final String currentUserId;
  const _NotificationsSheet({
    required this.notifications,
    required this.supabase,
    required this.currentUserId,
  });

  @override
  State<_NotificationsSheet> createState() => _NotificationsSheetState();
}

class _NotificationsSheetState extends State<_NotificationsSheet> {
  final Map<String, Map<String, dynamic>> _profileCache = {};

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    final ids = <String>{};
    for (final n in widget.notifications) {
      final id = n['from_user_id']?.toString();
      if (id != null) ids.add(id);
    }
    for (final id in ids) {
      try {
        final data = await widget.supabase
            .from('profiles')
            .select('id, name, photo_url')
            .eq('id', id)
            .single();
        if (mounted)
          setState(() => _profileCache[id] = Map<String, dynamic>.from(data));
      } catch (_) {}
    }
  }

  IconData _iconFor(String type) {
    switch (type) {
      case 'like':
        return Icons.favorite_rounded;
      case 'comment':
        return Icons.chat_bubble_rounded;
      case 'share':
        return Icons.reply_rounded;
      case 'save':
        return Icons.bookmark_rounded;
      case 'follow':
        return Icons.person_add_rounded;
      case 'sparks_transfer':
        return Icons.bolt_rounded;
      case 'sparks_sent':
        return Icons.bolt_rounded;
      default:
        return Icons.notifications_rounded;
    }
  }

  Color _colorFor(String type) {
    switch (type) {
      case 'like':
        return const Color(0xFFFF375F);
      case 'comment':
        return const Color.fromARGB(255, 107, 151, 227);
      case 'share':
        return const Color(0xFF30D158);
      case 'save':
        return const Color(0xFFFFD60A);
      case 'follow':
        return const Color(0xFFBF5AF2);
      case 'sparks_transfer':
        return const Color(0xFFFFD60A);
      case 'sparks_sent':
        return const Color(0xFFFFD60A);
      default:
        return Colors.white;
    }
  }

  String _labelFor(String type, String name) {
    switch (type) {
      case 'like':
        return '$name a aimé votre post';
      case 'comment':
        return '$name a commenté votre post';
      case 'share':
        return '$name a partagé votre post';
      case 'save':
        return '$name a enregistré votre post';
      case 'follow':
        return '$name a commencé à vous suivre';
      case 'sparks_transfer':
        return '$name vous a envoyé des Sparks ⚡';
      case 'sparks_sent':
        return 'Sparks envoyés ✓';
      default:
        return '$name a interagi avec votre post';
    }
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
              // Handle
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
              // Titre
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
                child: Row(
                  children: [
                    const Text(
                      'Notifications',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const Spacer(),
                    if (widget.notifications.isNotEmpty)
                      Text(
                        '${widget.notifications.length}',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.35),
                          fontSize: 14,
                        ),
                      ),
                  ],
                ),
              ),
              Divider(color: Colors.white.withOpacity(0.08)),
              // Liste
              Expanded(
                child: widget.notifications.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Icon(
                              Icons.notifications_off_rounded,
                              color: Colors.white.withOpacity(0.15),
                              size: 52,
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Aucune notification',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.35),
                                fontSize: 15,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Tes activités apparaîtront ici',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.2),
                                fontSize: 13,
                              ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: widget.notifications.length,
                        separatorBuilder: (_, __) => Divider(
                          color: Colors.white.withOpacity(0.05),
                          height: 1,
                          indent: 72,
                        ),
                        itemBuilder: (_, i) {
                          final notif = widget.notifications[i];
                          final fromId =
                              notif['from_user_id']?.toString() ?? '';
                          final profile = _profileCache[fromId];
                          final name = profile?['name'] ?? 'Utilisateur';
                          final photoUrl = profile?['photo_url'];
                          final type = notif['type'] ?? 'like';
                          final isRead = notif['is_read'] == true;

                          return Container(
                            color: isRead
                                ? Colors.transparent
                                : Colors.white.withOpacity(0.03),
                            child: ListTile(
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 6,
                              ),
                              leading: Stack(
                                clipBehavior: Clip.none,
                                children: [
                                  Container(
                                    width: 44,
                                    height: 44,
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white.withOpacity(0.08),
                                      border: Border.all(
                                        color: Colors.white.withOpacity(0.1),
                                      ),
                                    ),
                                    child: photoUrl != null
                                        ? ClipOval(
                                            child: Image.network(
                                              photoUrl,
                                              fit: BoxFit.cover,
                                              errorBuilder: (_, __, ___) =>
                                                  const Icon(
                                                    Icons.person_rounded,
                                                    color: Colors.white,
                                                    size: 20,
                                                  ),
                                            ),
                                          )
                                        : const Icon(
                                            Icons.person_rounded,
                                            color: Colors.white,
                                            size: 20,
                                          ),
                                  ),
                                  Positioned(
                                    bottom: -2,
                                    right: -2,
                                    child: Container(
                                      width: 20,
                                      height: 20,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: _colorFor(type),
                                        border: Border.all(
                                          color: const Color.fromARGB(
                                            255,
                                            20,
                                            20,
                                            20,
                                          ),
                                          width: 2,
                                        ),
                                      ),
                                      child: Icon(
                                        _iconFor(type),
                                        color: Colors.white,
                                        size: 10,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              title: RichText(
                                text: TextSpan(
                                  children: [
                                    TextSpan(
                                      text: name,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                        fontSize: 14,
                                      ),
                                    ),
                                    TextSpan(
                                      text: ' ${_labelFor(type, '').trim()}',
                                      style: TextStyle(
                                        color: Colors.white.withOpacity(0.7),
                                        fontWeight: FontWeight.w400,
                                        fontSize: 14,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              subtitle: Padding(
                                padding: const EdgeInsets.only(top: 3),
                                child: Text(
                                  _formatTime(notif['created_at']?.toString()),
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.35),
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                              trailing: !isRead
                                  ? Container(
                                      width: 8,
                                      height: 8,
                                      decoration: const BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: Color.fromARGB(
                                          255,
                                          107,
                                          151,
                                          227,
                                        ),
                                      ),
                                    )
                                  : null,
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

// ── Stories Bar ───────────────────────────────────────────────
class _StoriesBar extends StatelessWidget {
  final List<Map<String, dynamic>> groups;
  final String currentUserId;
  final void Function(int index) onStoryTap;

  const _StoriesBar({
    required this.groups,
    required this.currentUserId,
    required this.onStoryTap,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 88,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 4),
        itemCount: groups.length,
        itemBuilder: (_, i) {
          final group = groups[i];
          final isMe = group['user_id'] == currentUserId;
          final hasUnseen = group['has_unseen'] == true;
          final name = group['user_name'] ?? '???';
          final photo = group['user_photo'];
          final displayName = isMe ? 'Ma story' : name;

          return GestureDetector(
            onTap: () => onStoryTap(i),
            child: Container(
              width: 68,
              margin: const EdgeInsets.only(right: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Cercle avec anneau gradient
                  Container(
                    width: 60,
                    height: 60,
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: hasUnseen
                          ? const LinearGradient(
                              colors: [
                                Color.fromARGB(255, 107, 151, 227),
                                Color(0xFF5E5CE6),
                                Color(0xFF30D158),
                              ],
                              begin: Alignment.topLeft,
                              end: Alignment.bottomRight,
                            )
                          : LinearGradient(
                              colors: [
                                Colors.white.withOpacity(0.3),
                                Colors.white.withOpacity(0.15),
                              ],
                            ),
                    ),
                    child: Container(
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color.fromARGB(255, 33, 33, 33),
                      ),
                      padding: const EdgeInsets.all(2),
                      child: ClipOval(
                        child: photo != null
                            ? Image.network(
                                photo,
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) =>
                                    _InitialAvatar(name: name, isMe: isMe),
                              )
                            : _InitialAvatar(name: name, isMe: isMe),
                      ),
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    displayName,
                    style: TextStyle(
                      color: hasUnseen
                          ? Colors.white
                          : Colors.white.withOpacity(0.5),
                      fontSize: 10,
                      fontWeight: hasUnseen ? FontWeight.w600 : FontWeight.w400,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _InitialAvatar extends StatelessWidget {
  final String name;
  final bool isMe;
  const _InitialAvatar({required this.name, required this.isMe});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isMe
              ? [
                  const Color.fromARGB(255, 0, 0, 2),
                  const Color.fromARGB(255, 107, 151, 227),
                ]
              : [const Color(0xFF2A2A2A), const Color(0xFF1A1A1A)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Text(
          name.isNotEmpty ? name[0].toUpperCase() : '?',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.w700,
            fontSize: 20,
          ),
        ),
      ),
    );
  }
}

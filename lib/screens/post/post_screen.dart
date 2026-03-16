import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';
import '../profile/user_profile_screen.dart';
import '../../services/sparks_service.dart';

class PostScreen extends StatefulWidget {
  final Map<String, dynamic> post;
  final Map<String, dynamic>? author;
  const PostScreen({super.key, required this.post, this.author});
  @override
  State<PostScreen> createState() => _PostScreenState();
}

class _PostScreenState extends State<PostScreen> {
  final _supabase = Supabase.instance.client;
  String get _currentUserId => _supabase.auth.currentUser!.id;

  List<Map<String, dynamic>> _comments = [];
  bool _isLoadingComments = true;
  bool _isSendingComment = false;
  final _commentController = TextEditingController();
  final _scrollController = ScrollController();
  late Map<String, dynamic> _post;
  bool _isNameUnlocked = false;

  @override
  void initState() {
    super.initState();
    _post = Map<String, dynamic>.from(widget.post);
    _loadComments();
    _incrementViews();
    _loadUnlock();
  }

  Future<void> _loadUnlock() async {
    final authorId = widget.post['user_id']?.toString() ?? '';
    if (authorId.isEmpty || authorId == _currentUserId) {
      if (mounted) setState(() => _isNameUnlocked = true);
      return;
    }
    try {
      final unlock = await _supabase
          .from('profile_unlocks')
          .select('level_unlocked')
          .eq('unlocker_id', _currentUserId)
          .eq('target_id', authorId);
      if (unlock is List && unlock.isNotEmpty) {
        if (mounted)
          setState(
            () => _isNameUnlocked = (unlock.first['level_unlocked'] ?? 0) >= 1,
          );
      }
    } catch (_) {}
  }

  Future<void> _incrementViews() async {
    try {
      final current = _post['views_count'] ?? 0;
      await _supabase
          .from('posts')
          .update({'views_count': current + 1})
          .eq('id', _post['id']);
    } catch (_) {}
  }

  Future<void> _loadComments() async {
    try {
      final data = await _supabase
          .from('comments')
          .select()
          .eq('post_id', _post['id'])
          .order('created_at', ascending: true);
      if (mounted)
        setState(() {
          _comments = List<Map<String, dynamic>>.from(data);
          _isLoadingComments = false;
        });
    } catch (_) {
      if (mounted) setState(() => _isLoadingComments = false);
    }
  }

  Future<void> _sendComment() async {
    final content = _commentController.text.trim();
    if (content.isEmpty) return;
    setState(() => _isSendingComment = true);
    HapticFeedback.lightImpact();
    try {
      await _supabase.from('comments').insert({
        'post_id': _post['id'],
        'user_id': _currentUserId,
        'content': content,
      });
      await _supabase
          .from('posts')
          .update({'comments_count': (_post['comments_count'] ?? 0) + 1})
          .eq('id', _post['id']);
      // +5 Sparks pour avoir commenté
      await SparksService.earn(5, 'commented_post');
      await SparksService.updateMission('commented_post');
      await SparksService.checkMissionBonus();
      // Notifier le propriétaire du post (pas soi-même)
      if (_post['user_id'] != _currentUserId) {
        try {
          await _supabase.from('notifications').insert({
            'user_id': _post['user_id'],
            'from_user_id': _currentUserId,
            'post_id': _post['id'],
            'type': 'comment',
            'is_read': false,
          });
        } catch (_) {}
      }
      _commentController.clear();
      setState(() {
        _post['comments_count'] = (_post['comments_count'] ?? 0) + 1;
        _isSendingComment = false;
      });
      await _loadComments();
      Future.delayed(const Duration(milliseconds: 200), () {
        if (_scrollController.hasClients) {
          _scrollController.animateTo(
            _scrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (_) {
      setState(() => _isSendingComment = false);
    }
  }

  bool get _isLiked {
    final l = _post['likes'];
    if (l is List) return l.contains(_currentUserId);
    return false;
  }

  int get _likesCount {
    final l = _post['likes'];
    if (l is List) return l.length;
    return 0;
  }

  Future<void> _toggleLike() async {
    HapticFeedback.mediumImpact();
    final likes = List<dynamic>.from(_post['likes'] ?? []);
    if (_isLiked) {
      likes.remove(_currentUserId);
    } else {
      likes.add(_currentUserId);
    }
    await _supabase
        .from('posts')
        .update({'likes': likes})
        .eq('id', _post['id']);
    setState(() => _post['likes'] = likes);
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

  void _goToProfile(BuildContext context) {
    HapticFeedback.lightImpact();
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (_, animation, __) => FadeTransition(
          opacity: animation,
          child: UserProfileScreen(userId: _post['user_id']),
        ),
        transitionDuration: const Duration(milliseconds: 250),
      ),
    );
  }

  @override
  void dispose() {
    _commentController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final name = widget.author?['name'] ?? 'Utilisateur';
    final photoUrl = widget.author?['photo_url'];
    final mediaUrl = _post['media_url'];
    final mediaType = _post['media_type'];
    final content = _post['content'] ?? '';
    final isImage = mediaType == 'image' && mediaUrl != null;
    final isMe = _post['user_id'] == _currentUserId;

    // Gradients aléatoires pour posts texte
    const textPostGradients = [
      [Color(0xFF0F0C29), Color(0xFF302B63), Color(0xFF24243E)],
      [Color(0xFF000428), Color(0xFF004E92)],
      [Color(0xFF1A1A2E), Color(0xFF16213E), Color(0xFF0F3460)],
      [Color(0xFF0D0D0D), Color(0xFF6B97E3)],
      [Color(0xFF1F1C2C), Color(0xFF928DAB)],
      [Color(0xFF0F2027), Color(0xFF203A43), Color(0xFF2C5364)],
      [Color(0xFF1A0533), Color(0xFF6B21A8)],
      [Color(0xFF0A0A0A), Color(0xFF1A1A2E), Color(0xFF16213E)],
      [Color(0xFF0D0D0D), Color(0xFF3D1A78)],
      [Color(0xFF000000), Color(0xFF434343)],
      [Color(0xFF0F0C29), Color(0xFF24243E)],
      [Color(0xFF1A0000), Color(0xFF8B0000)],
    ];
    final postId = _post['id']?.toString() ?? '';
    final gradientIndex = postId.isNotEmpty
        ? postId.codeUnits.fold(0, (a, b) => a + b) % textPostGradients.length
        : 0;
    final gradientColors = textPostGradients[gradientIndex];

    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 18, 18, 28),
      body: Stack(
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
            top: 300,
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
            bottom: 200,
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
          Column(
            children: [
              Expanded(
                child: CustomScrollView(
                  controller: _scrollController,
                  slivers: [
                    // ── AppBar ────────────────────────────────────
                    SliverAppBar(
                      backgroundColor: Colors.transparent,
                      elevation: 0,
                      pinned: true,
                      leading: GestureDetector(
                        onTap: () => Navigator.pop(context),
                        child: Container(
                          margin: const EdgeInsets.all(8),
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
                      actions: [
                        if (isMe)
                          GestureDetector(
                            onTap: () => _showOptions(context),
                            child: Container(
                              margin: const EdgeInsets.only(right: 16),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withOpacity(0.08),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.12),
                                ),
                              ),
                              child: const Icon(
                                Icons.more_horiz_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                            ),
                          ),
                      ],
                    ),

                    // ── Post ──────────────────────────────────────
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Post texte avec gradient glassmorphique
                          if (!isImage)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                              child: ClipRRect(
                                borderRadius: BorderRadius.circular(20),
                                child: BackdropFilter(
                                  filter: ImageFilter.blur(
                                    sigmaX: 20,
                                    sigmaY: 20,
                                  ),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(20),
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
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Padding(
                                          padding: const EdgeInsets.fromLTRB(
                                            14,
                                            14,
                                            14,
                                            10,
                                          ),
                                          child: GestureDetector(
                                            onTap: () => _goToProfile(context),
                                            child: Row(
                                              children: [
                                                Container(
                                                  width: 42,
                                                  height: 42,
                                                  decoration: BoxDecoration(
                                                    shape: BoxShape.circle,
                                                    gradient: LinearGradient(
                                                      colors: isMe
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
                                                              const Color(
                                                                0xFF1A1A1A,
                                                              ),
                                                            ],
                                                    ),
                                                  ),
                                                  child: _isNameUnlocked
                                                      ? (photoUrl != null
                                                            ? ClipOval(
                                                                child:
                                                                    Image.network(
                                                                      photoUrl,
                                                                      fit: BoxFit
                                                                          .cover,
                                                                      width: 42,
                                                                      height:
                                                                          42,
                                                                    ),
                                                              )
                                                            : Center(
                                                                child: Text(
                                                                  name.isNotEmpty
                                                                      ? name[0]
                                                                            .toUpperCase()
                                                                      : '?',
                                                                  style: const TextStyle(
                                                                    color: Colors
                                                                        .white,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    fontSize:
                                                                        17,
                                                                  ),
                                                                ),
                                                              ))
                                                      : ImageFiltered(
                                                          imageFilter:
                                                              ImageFilter.blur(
                                                                sigmaX: 6,
                                                                sigmaY: 6,
                                                              ),
                                                          child:
                                                              photoUrl != null
                                                              ? ClipOval(
                                                                  child: Image.network(
                                                                    photoUrl,
                                                                    fit: BoxFit
                                                                        .cover,
                                                                    width: 42,
                                                                    height: 42,
                                                                  ),
                                                                )
                                                              : Center(
                                                                  child: const Text(
                                                                    '?',
                                                                    style: TextStyle(
                                                                      color: Colors
                                                                          .white,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .w700,
                                                                      fontSize:
                                                                          17,
                                                                    ),
                                                                  ),
                                                                ),
                                                        ),
                                                ),
                                                const SizedBox(width: 10),
                                                Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Row(
                                                      children: [
                                                        _isNameUnlocked
                                                            ? Text(
                                                                name,
                                                                style: const TextStyle(
                                                                  color: Colors
                                                                      .white,
                                                                  fontWeight:
                                                                      FontWeight
                                                                          .w700,
                                                                  fontSize: 15,
                                                                ),
                                                              )
                                                            : ImageFiltered(
                                                                imageFilter:
                                                                    ImageFilter.blur(
                                                                      sigmaX: 5,
                                                                      sigmaY: 5,
                                                                    ),
                                                                child: Text(
                                                                  name,
                                                                  style: const TextStyle(
                                                                    color: Colors
                                                                        .white,
                                                                    fontWeight:
                                                                        FontWeight
                                                                            .w700,
                                                                    fontSize:
                                                                        15,
                                                                  ),
                                                                ),
                                                              ),
                                                        if (isMe) ...[
                                                          const SizedBox(
                                                            width: 6,
                                                          ),
                                                          Container(
                                                            padding:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal: 7,
                                                                  vertical: 2,
                                                                ),
                                                            decoration: BoxDecoration(
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    6,
                                                                  ),
                                                              gradient: const LinearGradient(
                                                                colors: [
                                                                  Color.fromARGB(
                                                                    255,
                                                                    0,
                                                                    0,
                                                                    2,
                                                                  ),
                                                                  Color.fromARGB(
                                                                    255,
                                                                    107,
                                                                    151,
                                                                    227,
                                                                  ),
                                                                ],
                                                                begin: Alignment
                                                                    .topLeft,
                                                                end: Alignment
                                                                    .bottomRight,
                                                              ),
                                                            ),
                                                            child: const Text(
                                                              'Toi',
                                                              style: TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontSize: 10,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                              ),
                                                            ),
                                                          ),
                                                        ],
                                                      ],
                                                    ),
                                                    Text(
                                                      _formatTime(
                                                        _post['created_at'],
                                                      ),
                                                      style: TextStyle(
                                                        color: Colors.white
                                                            .withOpacity(0.35),
                                                        fontSize: 12,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                        if (content.isNotEmpty)
                                          Padding(
                                            padding: const EdgeInsets.fromLTRB(
                                              14,
                                              0,
                                              14,
                                              18,
                                            ),
                                            child: Text(
                                              content,
                                              style: TextStyle(
                                                color: Colors.white.withOpacity(
                                                  0.9,
                                                ),
                                                fontSize: 17,
                                                height: 1.55,
                                              ),
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ),

                          // Post image
                          if (isImage) ...[
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                              child: GestureDetector(
                                onTap: () => _goToProfile(context),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        gradient: LinearGradient(
                                          colors: isMe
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
                                          ? (photoUrl != null
                                                ? ClipOval(
                                                    child: Image.network(
                                                      photoUrl,
                                                      fit: BoxFit.cover,
                                                      width: 42,
                                                      height: 42,
                                                    ),
                                                  )
                                                : Center(
                                                    child: Text(
                                                      name.isNotEmpty
                                                          ? name[0]
                                                                .toUpperCase()
                                                          : '?',
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 17,
                                                      ),
                                                    ),
                                                  ))
                                          : ImageFiltered(
                                              imageFilter: ImageFilter.blur(
                                                sigmaX: 6,
                                                sigmaY: 6,
                                              ),
                                              child: photoUrl != null
                                                  ? ClipOval(
                                                      child: Image.network(
                                                        photoUrl,
                                                        fit: BoxFit.cover,
                                                        width: 42,
                                                        height: 42,
                                                      ),
                                                    )
                                                  : Center(
                                                      child: const Text(
                                                        '?',
                                                        style: TextStyle(
                                                          color: Colors.white,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          fontSize: 17,
                                                        ),
                                                      ),
                                                    ),
                                            ),
                                    ),
                                    const SizedBox(width: 10),
                                    Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            _isNameUnlocked
                                                ? Text(
                                                    name,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontWeight:
                                                          FontWeight.w700,
                                                      fontSize: 15,
                                                    ),
                                                  )
                                                : ImageFiltered(
                                                    imageFilter:
                                                        ImageFilter.blur(
                                                          sigmaX: 5,
                                                          sigmaY: 5,
                                                        ),
                                                    child: Text(
                                                      name,
                                                      style: const TextStyle(
                                                        color: Colors.white,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        fontSize: 15,
                                                      ),
                                                    ),
                                                  ),
                                            if (isMe) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  borderRadius:
                                                      BorderRadius.circular(6),
                                                  gradient:
                                                      const LinearGradient(
                                                        colors: [
                                                          Color.fromARGB(
                                                            255,
                                                            0,
                                                            0,
                                                            2,
                                                          ),
                                                          Color.fromARGB(
                                                            255,
                                                            107,
                                                            151,
                                                            227,
                                                          ),
                                                        ],
                                                        begin:
                                                            Alignment.topLeft,
                                                        end: Alignment
                                                            .bottomRight,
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
                                        Text(
                                          _formatTime(_post['created_at']),
                                          style: TextStyle(
                                            color: Colors.white.withOpacity(
                                              0.35,
                                            ),
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            Hero(
                              tag: 'post_${_post['id']}',
                              child: Image.network(
                                mediaUrl!,
                                width: double.infinity,
                                fit: BoxFit.cover,
                                loadingBuilder: (_, child, progress) =>
                                    progress == null
                                    ? child
                                    : Container(
                                        height: 300,
                                        color: Colors.white.withOpacity(0.05),
                                        child: const Center(
                                          child: CircularProgressIndicator(
                                            color: Colors.white,
                                            strokeWidth: 2,
                                          ),
                                        ),
                                      ),
                              ),
                            ),
                            if (content.isNotEmpty)
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  16,
                                  12,
                                  16,
                                  4,
                                ),
                                child: Text(
                                  content,
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.85),
                                    fontSize: 15,
                                    height: 1.5,
                                  ),
                                ),
                              ),
                          ],

                          // ── Actions ────────────────────────────
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                            child: Row(
                              children: [
                                GestureDetector(
                                  onTap: _toggleLike,
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(20),
                                      color: _isLiked
                                          ? const Color(
                                              0xFFFF375F,
                                            ).withOpacity(0.15)
                                          : Colors.white.withOpacity(0.07),
                                      border: Border.all(
                                        color: _isLiked
                                            ? const Color(
                                                0xFFFF375F,
                                              ).withOpacity(0.4)
                                            : Colors.white.withOpacity(0.1),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          _isLiked
                                              ? Icons.favorite_rounded
                                              : Icons.favorite_border_rounded,
                                          color: _isLiked
                                              ? const Color(0xFFFF375F)
                                              : Colors.white.withOpacity(0.6),
                                          size: 18,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          '$_likesCount',
                                          style: TextStyle(
                                            color: _isLiked
                                                ? const Color(0xFFFF375F)
                                                : Colors.white.withOpacity(0.6),
                                            fontSize: 13,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(20),
                                    color: Colors.white.withOpacity(0.07),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.1),
                                    ),
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        Icons.chat_bubble_outline_rounded,
                                        color: Colors.white.withOpacity(0.6),
                                        size: 18,
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${_post['comments_count'] ?? 0}',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.6),
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const Spacer(),
                                GestureDetector(
                                  onTap: () => HapticFeedback.lightImpact(),
                                  child: Container(
                                    padding: const EdgeInsets.all(9),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white.withOpacity(0.07),
                                      border: Border.all(
                                        color: Colors.white.withOpacity(0.1),
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.ios_share_rounded,
                                      color: Colors.white.withOpacity(0.6),
                                      size: 18,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 10),
                                GestureDetector(
                                  onTap: () => HapticFeedback.lightImpact(),
                                  child: Container(
                                    padding: const EdgeInsets.all(9),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: Colors.white.withOpacity(0.07),
                                      border: Border.all(
                                        color: Colors.white.withOpacity(0.1),
                                      ),
                                    ),
                                    child: Icon(
                                      Icons.bookmark_border_rounded,
                                      color: Colors.white.withOpacity(0.6),
                                      size: 18,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),

                          // ── Titre commentaires ─────────────────
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                            child: Row(
                              children: [
                                const Text(
                                  'Commentaires',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    color: Colors.white.withOpacity(0.08),
                                  ),
                                  child: Text(
                                    '${_comments.length}',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.6),
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),

                    // ── Commentaires ───────────────────────────────
                    if (_isLoadingComments)
                      const SliverToBoxAdapter(
                        child: Center(
                          child: Padding(
                            padding: EdgeInsets.all(24),
                            child: CircularProgressIndicator(
                              color: Colors.white,
                              strokeWidth: 2,
                            ),
                          ),
                        ),
                      )
                    else if (_comments.isEmpty)
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 32),
                          child: Column(
                            children: [
                              Icon(
                                Icons.chat_bubble_outline_rounded,
                                color: Colors.white.withOpacity(0.15),
                                size: 36,
                              ),
                              const SizedBox(height: 10),
                              Text(
                                'Aucun commentaire',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.3),
                                  fontSize: 14,
                                ),
                              ),
                              Text(
                                'Sois le premier !',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.2),
                                  fontSize: 12,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, index) => _CommentTile(
                            comment: _comments[index],
                            supabase: _supabase,
                            currentUserId: _currentUserId,
                          ),
                          childCount: _comments.length,
                        ),
                      ),

                    const SliverToBoxAdapter(child: SizedBox(height: 20)),
                  ],
                ),
              ),

              // ── Champ commentaire ──────────────────────────────
              Container(
                padding: EdgeInsets.only(
                  left: 16,
                  right: 16,
                  top: 10,
                  bottom:
                      MediaQuery.of(context).viewInsets.bottom +
                      MediaQuery.of(context).padding.bottom +
                      10,
                ),
                decoration: BoxDecoration(
                  color: const Color.fromARGB(255, 28, 28, 28),
                  border: Border(
                    top: BorderSide(color: Colors.white.withOpacity(0.08)),
                  ),
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          color: Colors.white.withOpacity(0.07),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.12),
                          ),
                        ),
                        child: TextField(
                          controller: _commentController,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                          ),
                          maxLines: null,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _sendComment(),
                          decoration: InputDecoration(
                            hintText: 'Ajouter un commentaire...',
                            hintStyle: TextStyle(
                              color: Colors.white.withOpacity(0.3),
                              fontSize: 14,
                            ),
                            border: InputBorder.none,
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 10,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    GestureDetector(
                      onTap: _isSendingComment ? null : _sendComment,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: 42,
                        height: 42,
                        decoration: const BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                            colors: [
                              Color.fromARGB(255, 0, 0, 2),
                              Color.fromARGB(255, 107, 151, 227),
                              Color.fromARGB(255, 0, 0, 2),
                            ],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                        ),
                        child: _isSendingComment
                            ? const Padding(
                                padding: EdgeInsets.all(10),
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(
                                Icons.send_rounded,
                                color: Colors.white,
                                size: 18,
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showOptions(BuildContext context) {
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
                    await _supabase
                        .from('posts')
                        .delete()
                        .eq('id', _post['id']);
                    if (mounted) Navigator.pop(context);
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

// ── Tile commentaire ──────────────────────────────────────────
class _CommentTile extends StatefulWidget {
  final Map<String, dynamic> comment;
  final SupabaseClient supabase;
  final String currentUserId;
  const _CommentTile({
    required this.comment,
    required this.supabase,
    required this.currentUserId,
  });
  @override
  State<_CommentTile> createState() => _CommentTileState();
}

class _CommentTileState extends State<_CommentTile> {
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
          .eq('id', widget.comment['user_id'])
          .single();
      bool unlocked = widget.comment['user_id'] == widget.currentUserId;
      if (!unlocked) {
        try {
          final unlock = await widget.supabase
              .from('profile_unlocks')
              .select('level_unlocked')
              .eq('unlocker_id', widget.currentUserId)
              .eq('target_id', widget.comment['user_id']);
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

  bool get _isMe => widget.comment['user_id'] == widget.currentUserId;
  String get _name => _author?['name'] ?? '...';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: _isMe
                    ? [
                        const Color.fromARGB(255, 0, 0, 2),
                        const Color.fromARGB(255, 107, 151, 227),
                      ]
                    : [
                        const Color.fromARGB(255, 180, 180, 180),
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
                            width: 34,
                            height: 34,
                          ),
                        )
                      : Center(
                          child: Text(
                            _name.isNotEmpty ? _name[0].toUpperCase() : '?',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ))
                : ImageFiltered(
                    imageFilter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                    child: _author?['photo_url'] != null
                        ? ClipOval(
                            child: Image.network(
                              _author!['photo_url'],
                              fit: BoxFit.cover,
                              width: 34,
                              height: 34,
                            ),
                          )
                        : Center(
                            child: const Text(
                              '?',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.only(
                  topRight: Radius.circular(16),
                  bottomLeft: Radius.circular(16),
                  bottomRight: Radius.circular(16),
                ),
                color: Colors.white.withOpacity(0.07),
                border: Border.all(color: Colors.white.withOpacity(0.08)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      _isNameUnlocked
                          ? Text(
                              _name,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                                fontSize: 13,
                              ),
                            )
                          : ImageFiltered(
                              imageFilter: ImageFilter.blur(
                                sigmaX: 5,
                                sigmaY: 5,
                              ),
                              child: Text(
                                _name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                  fontSize: 13,
                                ),
                              ),
                            ),
                      if (_isMe) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 5,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(5),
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
                              fontSize: 9,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      Text(
                        _formatTime(widget.comment['created_at']),
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.3),
                          fontSize: 11,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    widget.comment['content'],
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.85),
                      fontSize: 13,
                      height: 1.4,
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

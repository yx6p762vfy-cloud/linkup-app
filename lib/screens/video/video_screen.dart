import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:video_player/video_player.dart';
import 'dart:ui';
import '../profile/user_profile_screen.dart';

class VideoScreen extends StatefulWidget {
  final VoidCallback onBack;
  final String? initialVideoId;
  const VideoScreen({super.key, required this.onBack, this.initialVideoId});

  @override
  State<VideoScreen> createState() => _VideoScreenState();
}

class _VideoScreenState extends State<VideoScreen> {
  final _supabase = Supabase.instance.client;
  List<Map<String, dynamic>> _videos = [];
  bool _isLoading = true;
  final PageController _pageController = PageController();
  int _currentPage = 0;

  @override
  void initState() {
    super.initState();
    _loadVideos();
  }

  Future<void> _loadVideos() async {
    try {
      final data = await _supabase
          .from('posts')
          .select()
          .eq('media_type', 'video')
          .order('created_at', ascending: false);
      if (!mounted) return;
      final safe = <Map<String, dynamic>>[];
      for (final item in data) {
        safe.add(Map<String, dynamic>.from(item));
      }
      // Si une vidéo spécifique est demandée, la mettre en premier
      int initialIndex = 0;
      if (widget.initialVideoId != null) {
        final idx = safe.indexWhere((v) => v['id'] == widget.initialVideoId);
        if (idx != -1) initialIndex = idx;
      }
      setState(() {
        _videos = safe;
        _currentPage = initialIndex;
        _isLoading = false;
      });
      // Sauter à la bonne page après le build
      if (initialIndex > 0) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          _pageController.jumpToPage(initialIndex);
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return const Scaffold(
        backgroundColor: Colors.black,
        body: Center(child: CircularProgressIndicator(color: Colors.white)),
      );
    }

    if (_videos.isEmpty) {
      return Scaffold(
        backgroundColor: Colors.black,
        body: Stack(
          children: [
            Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.smart_display_rounded,
                    color: Colors.white.withOpacity(0.2),
                    size: 64,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    "Aucune vidéo pour l'instant",
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.4),
                      fontSize: 16,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Publie la première !',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.25),
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            _BackButton(onBack: widget.onBack),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      body: Stack(
        children: [
          PageView.builder(
            controller: _pageController,
            scrollDirection: Axis.vertical,
            itemCount: _videos.length,
            onPageChanged: (i) => setState(() => _currentPage = i),
            itemBuilder: (context, index) => _VideoCard(
              video: _videos[index],
              isActive: index == _currentPage,
              supabase: _supabase,
              currentUserId: _supabase.auth.currentUser!.id,
              onRefresh: _loadVideos,
            ),
          ),
          _BackButton(onBack: widget.onBack),
        ],
      ),
    );
  }
}

// ── Carte vidéo individuelle ──────────────────────────────────
class _VideoCard extends StatefulWidget {
  final Map<String, dynamic> video;
  final bool isActive;
  final SupabaseClient supabase;
  final String currentUserId;
  final VoidCallback onRefresh;

  const _VideoCard({
    required this.video,
    required this.isActive,
    required this.supabase,
    required this.currentUserId,
    required this.onRefresh,
  });

  @override
  State<_VideoCard> createState() => _VideoCardState();
}

class _VideoCardState extends State<_VideoCard>
    with SingleTickerProviderStateMixin {
  VideoPlayerController? _controller;
  bool _initialized = false;
  bool _showPlayIcon = false;
  Map<String, dynamic>? _author;
  bool _isFollowing = false;
  late AnimationController _heartAnim;

  // Commentaires
  bool _showComments = false;
  List<Map<String, dynamic>> _comments = [];
  bool _isLoadingComments = false;
  final _commentController = TextEditingController();
  final _commentsScrollController = ScrollController();
  bool _isSendingComment = false;

  @override
  void initState() {
    super.initState();
    _heartAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    );
    _loadAuthor();
    _initVideo();
  }

  Future<void> _loadAuthor() async {
    try {
      final data = await widget.supabase
          .from('profiles')
          .select()
          .eq('id', widget.video['user_id'])
          .single();
      if (mounted) {
        final followers = data['followers'];
        final following =
            followers is List && followers.contains(widget.currentUserId);
        setState(() {
          _author = Map<String, dynamic>.from(data);
          _isFollowing = following;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadComments() async {
    setState(() => _isLoadingComments = true);
    try {
      final data = await widget.supabase
          .from('comments')
          .select()
          .eq('post_id', widget.video['id'])
          .order('created_at', ascending: true);
      if (!mounted) return;
      final safe = <Map<String, dynamic>>[];
      for (final item in data) {
        safe.add(Map<String, dynamic>.from(item));
      }
      setState(() {
        _comments = safe;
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
      await widget.supabase.from('comments').insert({
        'post_id': widget.video['id'],
        'user_id': widget.currentUserId,
        'content': content,
      });
      final newCount = (widget.video['comments_count'] ?? 0) + 1;
      await widget.supabase
          .from('posts')
          .update({'comments_count': newCount})
          .eq('id', widget.video['id']);
      _commentController.clear();
      setState(() {
        _isSendingComment = false;
      });
      await _loadComments();
      Future.delayed(const Duration(milliseconds: 200), () {
        if (_commentsScrollController.hasClients) {
          _commentsScrollController.animateTo(
            _commentsScrollController.position.maxScrollExtent,
            duration: const Duration(milliseconds: 300),
            curve: Curves.easeOut,
          );
        }
      });
    } catch (_) {
      if (mounted) setState(() => _isSendingComment = false);
    }
  }

  Future<void> _toggleFollow() async {
    if (_author == null) return;
    HapticFeedback.mediumImpact();
    try {
      final followers = List<dynamic>.from(_author!['followers'] ?? []);
      final wasFollowing = _isFollowing;
      if (wasFollowing) {
        followers.remove(widget.currentUserId);
      } else {
        followers.add(widget.currentUserId);
      }
      await widget.supabase
          .from('profiles')
          .update({'followers': followers})
          .eq('id', widget.video['user_id']);
      // Notifier le nouvel abonné
      if (!wasFollowing) {
        try {
          await widget.supabase.from('notifications').insert({
            'user_id': widget.video['user_id'],
            'from_user_id': widget.currentUserId,
            'post_id': null,
            'type': 'follow',
            'is_read': false,
          });
        } catch (_) {}
      }
      setState(() {
        _author!['followers'] = followers;
        _isFollowing = !_isFollowing;
      });
    } catch (_) {}
  }

  Future<void> _initVideo() async {
    final url = widget.video['media_url'];
    if (url == null) return;
    try {
      _controller = VideoPlayerController.networkUrl(Uri.parse(url));
      await _controller!.initialize();
      _controller!.setLooping(true);
      if (widget.isActive) _controller!.play();
      if (mounted) setState(() => _initialized = true);
    } catch (_) {}
  }

  @override
  void didUpdateWidget(_VideoCard old) {
    super.didUpdateWidget(old);
    if (widget.isActive != old.isActive) {
      if (widget.isActive) {
        _controller?.play();
      } else {
        _controller?.pause();
      }
    }
  }

  void _togglePlay() {
    if (_controller == null || _showComments) return;
    HapticFeedback.lightImpact();
    setState(() => _showPlayIcon = true);
    if (_controller!.value.isPlaying) {
      _controller!.pause();
    } else {
      _controller!.play();
    }
    Future.delayed(const Duration(milliseconds: 800), () {
      if (mounted) setState(() => _showPlayIcon = false);
    });
  }

  bool get _isLiked {
    final likes = widget.video['likes'];
    if (likes is List) return likes.contains(widget.currentUserId);
    return false;
  }

  int get _likesCount {
    final likes = widget.video['likes'];
    if (likes is List) return likes.length;
    return 0;
  }

  int get _commentsCount => widget.video['comments_count'] ?? 0;

  Future<void> _toggleLike() async {
    HapticFeedback.mediumImpact();
    _heartAnim.forward(from: 0);
    final likes = List<dynamic>.from(widget.video['likes'] ?? []);
    if (_isLiked) {
      likes.remove(widget.currentUserId);
    } else {
      likes.add(widget.currentUserId);
    }
    await widget.supabase
        .from('posts')
        .update({'likes': likes})
        .eq('id', widget.video['id']);
    widget.onRefresh();
  }

  void _openComments() {
    HapticFeedback.lightImpact();
    setState(() => _showComments = true);
    _loadComments();
  }

  void _closeComments() {
    HapticFeedback.lightImpact();
    setState(() => _showComments = false);
    FocusScope.of(context).unfocus();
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

  void _showOptions(BuildContext context) {
    final isMe = widget.video['user_id'] == widget.currentUserId;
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
              color: const Color(0xFF1A1A1A),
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
                const SizedBox(height: 16),
                if (!isMe) ...[
                  ListTile(
                    leading: Icon(
                      Icons.flag_outlined,
                      color: Colors.white.withOpacity(0.7),
                    ),
                    title: Text(
                      'Signaler',
                      style: TextStyle(color: Colors.white.withOpacity(0.9)),
                    ),
                    onTap: () => Navigator.pop(context),
                  ),
                  ListTile(
                    leading: Icon(
                      Icons.block_rounded,
                      color: Colors.white.withOpacity(0.7),
                    ),
                    title: Text(
                      'Ne plus voir ce contenu',
                      style: TextStyle(color: Colors.white.withOpacity(0.9)),
                    ),
                    onTap: () => Navigator.pop(context),
                  ),
                ],
                ListTile(
                  leading: Icon(
                    Icons.ios_share_rounded,
                    color: Colors.white.withOpacity(0.7),
                  ),
                  title: Text(
                    'Partager la vidéo',
                    style: TextStyle(color: Colors.white.withOpacity(0.9)),
                  ),
                  onTap: () {
                    HapticFeedback.lightImpact();
                    Navigator.pop(context);
                  },
                ),
                if (isMe)
                  ListTile(
                    leading: const Icon(
                      Icons.delete_outline_rounded,
                      color: Color(0xFFFF375F),
                    ),
                    title: const Text(
                      'Supprimer la vidéo',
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
                          .eq('id', widget.video['id']);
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

  @override
  void dispose() {
    _controller?.dispose();
    _heartAnim.dispose();
    _commentController.dispose();
    _commentsScrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final screenSize = MediaQuery.of(context).size;
    final name = _author?['name'] ?? '...';
    final content = widget.video['content'] ?? '';
    final isMe = widget.video['user_id'] == widget.currentUserId;

    // Hauteur vidéo : pleine hauteur ou réduite quand commentaires ouverts
    final double videoHeight = _showComments
        ? screenSize.height * 0.42
        : screenSize.height;

    return GestureDetector(
      onTap: _togglePlay,
      onDoubleTap: _toggleLike,
      child: Container(
        width: screenSize.width,
        height: screenSize.height,
        color: Colors.black,
        child: Stack(
          children: [
            // ── Vidéo animée qui se rétrécit ─────────────────
            AnimatedContainer(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeInOut,
              width: screenSize.width,
              height: videoHeight,
              color: Colors.black,
              child: _initialized && _controller != null
                  ? FittedBox(
                      fit: BoxFit.fitWidth,
                      child: SizedBox(
                        width: _controller!.value.size.width,
                        height: _controller!.value.size.height,
                        child: VideoPlayer(_controller!),
                      ),
                    )
                  : const Center(
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    ),
            ),

            // ── Gradient bas vidéo ────────────────────────────
            AnimatedPositioned(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeInOut,
              top: videoHeight - 160,
              left: 0,
              right: 0,
              height: 160,
              child: IgnorePointer(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [
                        Colors.transparent,
                        Colors.black.withOpacity(0.88),
                      ],
                    ),
                  ),
                ),
              ),
            ),

            // ── Icône play/pause ──────────────────────────────
            if (_showPlayIcon && !_showComments)
              Positioned(
                top: videoHeight / 2 - 36,
                left: screenSize.width / 2 - 36,
                child: AnimatedOpacity(
                  opacity: _showPlayIcon ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.black.withOpacity(0.5),
                    ),
                    child: Icon(
                      _controller?.value.isPlaying == true
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      color: Colors.white,
                      size: 40,
                    ),
                  ),
                ),
              ),

            // ── Cœur double-tap ───────────────────────────────
            if (!_showComments)
              Center(
                child: ScaleTransition(
                  scale: CurvedAnimation(
                    parent: _heartAnim,
                    curve: Curves.elasticOut,
                  ),
                  child: FadeTransition(
                    opacity: Tween(begin: 0.0, end: 1.0).animate(
                      CurvedAnimation(
                        parent: _heartAnim,
                        curve: const Interval(0, 0.3),
                      ),
                    ),
                    child: const Icon(
                      Icons.favorite_rounded,
                      color: Colors.white,
                      size: 90,
                    ),
                  ),
                ),
              ),

            // ── Infos auteur + description ────────────────────
            if (!_showComments)
              Positioned(
                left: 16,
                bottom: 100,
                right: 80,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () {
                            HapticFeedback.lightImpact();
                            Navigator.push(
                              context,
                              PageRouteBuilder(
                                pageBuilder: (_, animation, __) =>
                                    FadeTransition(
                                      opacity: animation,
                                      child: UserProfileScreen(
                                        userId: widget.video['user_id'],
                                      ),
                                    ),
                                transitionDuration: const Duration(
                                  milliseconds: 250,
                                ),
                              ),
                            );
                          },
                          child: Row(
                            children: [
                              Container(
                                width: 36,
                                height: 36,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white,
                                    width: 1.5,
                                  ),
                                  color: Colors.white.withOpacity(0.1),
                                ),
                                child: _author?['photo_url'] != null
                                    ? ClipOval(
                                        child: Image.network(
                                          _author!['photo_url'],
                                          fit: BoxFit.cover,
                                          errorBuilder: (_, __, ___) =>
                                              const Icon(
                                                Icons.person_rounded,
                                                color: Colors.white,
                                                size: 18,
                                              ),
                                        ),
                                      )
                                    : const Icon(
                                        Icons.person_rounded,
                                        color: Colors.white,
                                        size: 18,
                                      ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '@${name.toLowerCase().replaceAll(' ', '_')}',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        if (!isMe && !_isFollowing)
                          GestureDetector(
                            onTap: _toggleFollow,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.white,
                                  width: 1.5,
                                ),
                              ),
                              child: const Text(
                                'Suivre',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        const SizedBox(width: 8),
                        Text(
                          _formatTime(widget.video['created_at']),
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.5),
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                    if (content.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        content,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.9),
                          fontSize: 13,
                          height: 1.4,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ],
                ),
              ),

            // ── Actions droite ────────────────────────────────
            if (!_showComments)
              Positioned(
                right: 12,
                bottom: 100,
                child: Column(
                  children: [
                    _ActionBtn(
                      icon: _isLiked
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      label: '$_likesCount',
                      color: _isLiked ? Colors.red : Colors.white,
                      onTap: _toggleLike,
                    ),
                    const SizedBox(height: 20),
                    _ActionBtn(
                      icon: Icons.chat_bubble_outline_rounded,
                      label: '$_commentsCount',
                      color: Colors.white,
                      onTap: _openComments,
                    ),
                    const SizedBox(height: 20),
                    _ActionBtn(
                      icon: Icons.reply_rounded,
                      label: 'Partager',
                      color: Colors.white,
                      onTap: () => HapticFeedback.lightImpact(),
                    ),
                    const SizedBox(height: 20),
                    _ActionBtn(
                      icon: Icons.more_horiz_rounded,
                      label: '',
                      color: Colors.white,
                      onTap: () => _showOptions(context),
                    ),
                  ],
                ),
              ),

            // ── Barre de progression ──────────────────────────
            if (_initialized && _controller != null && !_showComments)
              Positioned(
                bottom: 0,
                left: 0,
                right: 0,
                child: VideoProgressIndicator(
                  _controller!,
                  allowScrubbing: true,
                  colors: VideoProgressColors(
                    playedColor: Colors.white,
                    bufferedColor: Colors.white.withOpacity(0.3),
                    backgroundColor: Colors.white.withOpacity(0.1),
                  ),
                  padding: EdgeInsets.zero,
                ),
              ),

            // ── Section Commentaires ──────────────────────────
            AnimatedPositioned(
              duration: const Duration(milliseconds: 350),
              curve: Curves.easeInOut,
              bottom: _showComments ? 0 : -screenSize.height,
              left: 0,
              right: 0,
              height: screenSize.height * 0.60,
              child: GestureDetector(
                onTap: () {}, // bloque le tap vidéo
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF111111),
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(24),
                    ),
                    border: Border(
                      top: BorderSide(color: Colors.white.withOpacity(0.1)),
                    ),
                  ),
                  child: Column(
                    children: [
                      // Handle + titre + fermer
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                        child: Row(
                          children: [
                            const Spacer(),
                            Container(
                              width: 36,
                              height: 4,
                              decoration: BoxDecoration(
                                color: Colors.white.withOpacity(0.2),
                                borderRadius: BorderRadius.circular(2),
                              ),
                            ),
                            const Spacer(),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                        child: Row(
                          children: [
                            Text(
                              'Commentaires',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            GestureDetector(
                              onTap: _closeComments,
                              child: Container(
                                width: 32,
                                height: 32,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Colors.white.withOpacity(0.08),
                                ),
                                child: Icon(
                                  Icons.close_rounded,
                                  color: Colors.white.withOpacity(0.6),
                                  size: 18,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Divider(color: Colors.white.withOpacity(0.08), height: 1),

                      // Liste des commentaires
                      Expanded(
                        child: _isLoadingComments
                            ? const Center(
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : _comments.isEmpty
                            ? Center(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(
                                      Icons.chat_bubble_outline_rounded,
                                      color: Colors.white.withOpacity(0.2),
                                      size: 40,
                                    ),
                                    const SizedBox(height: 12),
                                    Text(
                                      'Aucun commentaire',
                                      style: TextStyle(
                                        color: Colors.white.withOpacity(0.35),
                                        fontSize: 14,
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Text(
                                      'Sois le premier à commenter !',
                                      style: TextStyle(
                                        color: Colors.white.withOpacity(0.2),
                                        fontSize: 12,
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : ListView.builder(
                                controller: _commentsScrollController,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 8,
                                  horizontal: 16,
                                ),
                                itemCount: _comments.length,
                                itemBuilder: (_, i) => _CommentTile(
                                  comment: _comments[i],
                                  supabase: widget.supabase,
                                  currentUserId: widget.currentUserId,
                                ),
                              ),
                      ),

                      // Champ de saisie
                      Container(
                        padding: EdgeInsets.fromLTRB(
                          12,
                          8,
                          12,
                          MediaQuery.of(context).viewInsets.bottom + 16,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1A1A1A),
                          border: Border(
                            top: BorderSide(
                              color: Colors.white.withOpacity(0.08),
                            ),
                          ),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(22),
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
                                  decoration: InputDecoration(
                                    hintText: 'Ajouter un commentaire…',
                                    hintStyle: TextStyle(
                                      color: Colors.white.withOpacity(0.3),
                                    ),
                                    border: InputBorder.none,
                                    isDense: true,
                                    contentPadding: EdgeInsets.zero,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            GestureDetector(
                              onTap: _isSendingComment ? null : _sendComment,
                              child: Container(
                                width: 40,
                                height: 40,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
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
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ── Tuile commentaire ─────────────────────────────────────────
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
  String? _authorName;
  String? _authorPhoto;

  @override
  void initState() {
    super.initState();
    _loadAuthor();
  }

  Future<void> _loadAuthor() async {
    try {
      final data = await widget.supabase
          .from('profiles')
          .select('name, photo_url')
          .eq('id', widget.comment['user_id'])
          .single();
      if (mounted) {
        setState(() {
          _authorName = data['name'];
          _authorPhoto = data['photo_url'];
        });
      }
    } catch (_) {}
  }

  String _formatTime(String? raw) {
    if (raw == null) return '';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return "À l'instant";
    if (diff.inHours < 1) return '${diff.inMinutes} min';
    if (diff.inDays < 1) return '${diff.inHours} h';
    return '${diff.inDays} j';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withOpacity(0.08),
              border: Border.all(color: Colors.white.withOpacity(0.1)),
            ),
            child: _authorPhoto != null
                ? ClipOval(
                    child: Image.network(
                      _authorPhoto!,
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.person_rounded,
                        color: Colors.white,
                        size: 18,
                      ),
                    ),
                  )
                : const Icon(
                    Icons.person_rounded,
                    color: Colors.white,
                    size: 18,
                  ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      _authorName ?? '…',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      _formatTime(widget.comment['created_at']?.toString()),
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.35),
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  widget.comment['content'] ?? '',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.8),
                    fontSize: 13,
                    height: 1.4,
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

class _ActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _ActionBtn({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withOpacity(0.35),
              border: Border.all(color: Colors.white.withOpacity(0.15)),
            ),
            child: Icon(icon, color: color, size: 22),
          ),
          if (label.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              label,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _BackButton extends StatelessWidget {
  final VoidCallback onBack;
  const _BackButton({required this.onBack});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.only(left: 16, top: 8),
        child: GestureDetector(
          onTap: onBack,
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.black.withOpacity(0.45),
              border: Border.all(color: Colors.white.withOpacity(0.2)),
            ),
            child: const Icon(
              Icons.arrow_back_ios_new_rounded,
              color: Colors.white,
              size: 18,
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';
import 'dart:async';
import 'package:just_audio/just_audio.dart';
import 'package:video_player/video_player.dart';

class StoryViewerScreen extends StatefulWidget {
  final List<Map<String, dynamic>> stories;
  final int initialUserIndex;
  final String currentUserId;

  const StoryViewerScreen({
    super.key,
    required this.stories,
    required this.currentUserId,
    this.initialUserIndex = 0,
  });

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen>
    with TickerProviderStateMixin {
  final _supabase = Supabase.instance.client;

  late PageController _pageController;
  int _userIndex = 0;
  int _storyIndex = 0;

  late AnimationController _progressController;
  static const Duration _storyDuration = Duration(seconds: 5);

  AudioPlayer? _audioPlayer;
  bool _musicBlocked = false;
  bool _userHasInteracted = false;
  final _replyCtrl = TextEditingController();
  bool _isLiked = false;
  bool _replyFocused = false;

  // ── Getters ──────────────────────────────────────────────────
  List<Map<String, dynamic>> get _currentUserStories {
    final group = widget.stories[_userIndex];
    return List<Map<String, dynamic>>.from(group['stories'] as List);
  }

  Map<String, dynamic> get _currentStory => _currentUserStories[_storyIndex];

  // ── Lifecycle ────────────────────────────────────────────────
  @override
  void initState() {
    super.initState();
    _userIndex = widget.initialUserIndex;
    _pageController = PageController(initialPage: _userIndex);
    _progressController = AnimationController(
      vsync: this,
      duration: _storyDuration,
    );
    _startStory();
  }

  @override
  void dispose() {
    _audioPlayer?.stop();
    _audioPlayer?.dispose();
    _audioPlayer = null;
    _replyCtrl.dispose();
    _progressController.dispose();
    _pageController.dispose();
    super.dispose();
  }

  // ── Story logic ──────────────────────────────────────────────
  void _startStory() {
    _progressController.reset();
    _markViewed();
    _playMusic();
    if (_userHasInteracted && _audioPlayer != null) {
      _audioPlayer!.play().catchError((_) {});
      if (mounted) setState(() => _musicBlocked = false);
    }
    final likes = List<dynamic>.from(_currentStory['likes'] ?? []);
    if (mounted) {
      setState(() => _isLiked = likes.contains(widget.currentUserId));
    }
    _progressController.forward().then((_) {
      if (mounted) _next();
    });
  }

  Future<void> _markViewed() async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return;
      final storyId = _currentStory['id'];
      final views = List<dynamic>.from(_currentStory['views'] ?? []);
      if (!views.contains(userId)) {
        views.add(userId);
        await _supabase
            .from('stories')
            .update({'views': views})
            .eq('id', storyId);
      }
    } catch (_) {}
  }

  void _playMusic() {
    final previewUrl = _currentStory['music_preview_url']?.toString() ?? '';

    _audioPlayer?.stop();
    _audioPlayer?.dispose();
    _audioPlayer = null;

    if (previewUrl.isEmpty || previewUrl.startsWith('blob:')) {
      if (mounted) setState(() => _musicBlocked = false);
      return;
    }

    final proxiedUrl = previewUrl.startsWith('http')
        ? 'https://oxuetccdzeumkfnqovrg.supabase.co/functions/v1/audio-proxy?url=${Uri.encodeComponent(previewUrl)}'
        : previewUrl;

    final player = AudioPlayer();
    _audioPlayer = player;
    player
        .setUrl(proxiedUrl)
        .then((_) {
          player.setLoopMode(LoopMode.one);
        })
        .catchError((_) {});

    if (!_userHasInteracted) {
      if (mounted) setState(() => _musicBlocked = true);
    }
  }

  void _onFirstInteraction() {
    if (_userHasInteracted) return;
    _userHasInteracted = true;
    if (mounted) setState(() => _musicBlocked = false);
    _audioPlayer?.play().catchError((_) {});
  }

  void _next() {
    if (_storyIndex < _currentUserStories.length - 1) {
      setState(() => _storyIndex++);
      _startStory();
    } else if (_userIndex < widget.stories.length - 1) {
      setState(() {
        _userIndex++;
        _storyIndex = 0;
      });
      _pageController.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      _startStory();
    } else {
      Navigator.pop(context);
    }
  }

  void _prev() {
    if (_storyIndex > 0) {
      setState(() => _storyIndex--);
      _startStory();
    } else if (_userIndex > 0) {
      setState(() {
        _userIndex--;
        _storyIndex = _currentUserStories.length - 1;
      });
      _pageController.previousPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
      _startStory();
    }
  }

  void _pause() {
    _progressController.stop();
    _audioPlayer?.pause();
  }

  void _resume() {
    _progressController.forward();
    if (_audioPlayer != null && _userHasInteracted) {
      _audioPlayer!.play().catchError((_) {});
      if (mounted) setState(() => _musicBlocked = false);
    }
  }

  // ── Actions ──────────────────────────────────────────────────
  Future<void> _toggleLike() async {
    HapticFeedback.lightImpact();
    final story = _currentStory;
    final storyOwnerId =
        widget.stories[_userIndex]['user_id']?.toString() ?? '';
    final likes = List<dynamic>.from(story['likes'] ?? []);
    final wasLiked = likes.contains(widget.currentUserId);
    if (wasLiked) {
      likes.remove(widget.currentUserId);
    } else {
      likes.add(widget.currentUserId);
    }
    setState(() => _isLiked = !wasLiked);
    try {
      await _supabase
          .from('stories')
          .update({'likes': likes})
          .eq('id', story['id']);
      story['likes'] = likes;
      if (!wasLiked && storyOwnerId != widget.currentUserId) {
        await _supabase.from('notifications').insert({
          'user_id': storyOwnerId,
          'from_user_id': widget.currentUserId,
          'type': 'like',
          'is_read': false,
        });
      }
    } catch (_) {
      setState(() => _isLiked = wasLiked);
    }
  }

  // Parse participants qu'ils soient List ou String PostgreSQL {uuid,uuid}
  List<String> _parseParticipants(dynamic raw) {
    if (raw == null) return [];
    if (raw is List) return raw.map((e) => e.toString()).toList();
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

  Future<void> _sendReply(String text) async {
    if (text.trim().isEmpty) return;
    _pause();
    final storyOwnerId =
        widget.stories[_userIndex]['user_id']?.toString() ?? '';
    if (storyOwnerId == widget.currentUserId) return;

    try {
      String? existingConvId;

      // Essai 1 : RPC SQL (le plus fiable si la fonction existe)
      try {
        final result = await _supabase.rpc(
          'find_direct_conversation',
          params: {'user_a': widget.currentUserId, 'user_b': storyOwnerId},
        );
        final str = result?.toString() ?? '';
        if (str.isNotEmpty && str != 'null' && str.length > 10) {
          existingConvId = str;
        }
      } catch (_) {}

      // Essai 2 : scan de TOUTES les conversations (sans filtre Supabase)
      if (existingConvId == null) {
        try {
          final allConvs = await _supabase
              .from('conversations')
              .select('id, participants, is_group');
          final list = allConvs;
          for (final c in list) {
            if (c['is_group'] == true) continue;
            final parts = _parseParticipants(c['participants']);
            final hasMe = parts.any(
              (p) => p.trim() == widget.currentUserId.trim(),
            );
            final hasOther = parts.any((p) => p.trim() == storyOwnerId.trim());
            if (hasMe && hasOther) {
              existingConvId = c['id'].toString();
              break;
            }
          }
        } catch (_) {}
      }

      // Essai 3 : chercher via un message déjà envoyé entre les deux
      if (existingConvId == null) {
        try {
          final msgs = await _supabase
              .from('messages')
              .select('conversation_id')
              .eq('sender_id', widget.currentUserId)
              .limit(100);
          final convIds = msgs
              .map((m) => m['conversation_id'].toString())
              .toSet();
          for (final cid in convIds) {
            final conv = await _supabase
                .from('conversations')
                .select('id, participants, is_group')
                .eq('id', cid)
                .maybeSingle();
            if (conv == null || conv['is_group'] == true) continue;
            final parts = _parseParticipants(conv['participants']);
            if (parts.any((p) => p.trim() == storyOwnerId.trim())) {
              existingConvId = cid;
              break;
            }
          }
        } catch (_) {}
      }

      String convId;
      if (existingConvId != null) {
        convId = existingConvId;
      } else {
        final newConv = await _supabase
            .from('conversations')
            .insert({
              'participants': [widget.currentUserId, storyOwnerId],
              'is_group': false,
              'last_message_at': DateTime.now().toIso8601String(),
              'unread_count': 1,
            })
            .select()
            .single();
        convId = newConv['id'].toString();
      }

      // Données story pour miniature
      final storyT = _currentStory['type']?.toString() ?? 'photo';
      final storyMedia = _currentStory['media_url']?.toString() ?? '';
      final rawText = (_currentStory['text_content'] ?? '').toString();
      final storyPreview = storyT == 'text'
          ? '📝 ${rawText.length > 40 ? '${rawText.substring(0, 40)}…' : rawText}'
          : '📸 Story';

      await _supabase.from('messages').insert({
        'conversation_id': convId,
        'sender_id': widget.currentUserId,
        'content': text.trim(),
        'type': 'text',
        'is_read': false,
        'reply_to_id': null,
        'reply_preview': storyPreview,
        'story_media_url': storyMedia.isNotEmpty ? storyMedia : null,
        'story_type': storyT,
        'is_edited': false,
        'is_deleted': false,
        'reactions': {},
      });

      // Le trigger SQL met à jour last_message et last_message_at automatiquement

      await _supabase.from('notifications').insert({
        'user_id': storyOwnerId,
        'from_user_id': widget.currentUserId,
        'type': 'comment',
        'is_read': false,
      });

      _replyCtrl.clear();
      FocusScope.of(context).unfocus();
      setState(() => _replyFocused = false);

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Réponse envoyée ✓'),
            backgroundColor: const Color(0xFF5E5CE6).withOpacity(0.9),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            margin: const EdgeInsets.all(16),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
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
    _resume();
  }

  Future<void> _deleteStory() async {
    _pause();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color(0xFF1A1A2E),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Supprimer la story ?',
          style: TextStyle(
            color: Colors.white,
            fontSize: 16,
            fontWeight: FontWeight.w700,
          ),
        ),
        content: Text(
          'Cette story sera supprimée définitivement.',
          style: TextStyle(color: Colors.white.withOpacity(0.6), fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(
              'Annuler',
              style: TextStyle(color: Colors.white.withOpacity(0.5)),
            ),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text(
              'Supprimer',
              style: TextStyle(
                color: Color(0xFFFF375F),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) {
      _resume();
      return;
    }
    try {
      await _supabase.from('stories').delete().eq('id', _currentStory['id']);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      _resume();
    }
  }

  void _showViewers() {
    _pause();
    final views = List<dynamic>.from(_currentStory['views'] ?? []);
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _ViewersSheet(
        supabase: _supabase,
        viewerIds: views.map((e) => e.toString()).toList(),
        viewCount: views.length,
      ),
    ).then((_) => _resume());
  }

  // ── Build ────────────────────────────────────────────────────
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      resizeToAvoidBottomInset: true,
      body: PageView.builder(
        controller: _pageController,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: widget.stories.length,
        itemBuilder: (_, pageIndex) {
          if (pageIndex != _userIndex) return const SizedBox.shrink();
          return _buildStoryPage();
        },
      ),
    );
  }

  Widget _buildStoryPage() {
    final story = _currentStory;
    final group = widget.stories[_userIndex];
    final userName = group['user_name'] ?? '???';
    final userPhoto = group['user_photo'];
    final isMyStory = group['user_id'] == widget.currentUserId;
    final type = story['type'] ?? 'photo';
    final mediaUrl = story['media_url'] ?? '';
    final textContent = story['text_content'] ?? '';
    final bgColor = _parseColor(story['bg_color'], const Color(0xFF1A1A2E));
    final textColor = _parseColor(story['text_color'], Colors.white);
    final musicTitle = story['music_title'] ?? '';
    final musicArtist = story['music_artist'] ?? '';
    final views = List<dynamic>.from(story['views'] ?? []);
    final createdAt = story['created_at'] != null
        ? DateTime.tryParse(story['created_at'].toString())?.toLocal()
        : null;

    return GestureDetector(
      onTapDown: (_) => _pause(),
      onTapUp: (d) {
        // Débloquer l'autoplay au premier contact puis reprendre
        _onFirstInteraction();
        _resume();
        final w = MediaQuery.of(context).size.width;
        if (d.globalPosition.dx < w / 3) {
          _prev();
        } else if (d.globalPosition.dx > w * 2 / 3) {
          _next();
        }
      },
      onLongPressStart: (_) => _pause(),
      onLongPressEnd: (_) => _resume(),
      child: Stack(
        fit: StackFit.expand,
        children: [
          // ── Contenu ────────────────────────────────────────────
          _buildContent(type, mediaUrl, textContent, bgColor, textColor),

          // ── Gradient haut ───────────────────────────────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 160,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.black.withOpacity(0.7), Colors.transparent],
                ),
              ),
            ),
          ),

          // ── Gradient bas ────────────────────────────────────────
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: 200,
            child: Container(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                  colors: [Colors.black.withOpacity(0.7), Colors.transparent],
                ),
              ),
            ),
          ),

          // ── Barres + Header ─────────────────────────────────────
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Barres de progression
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
                    child: Row(
                      children: List.generate(_currentUserStories.length, (i) {
                        return Expanded(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: i < _storyIndex
                                  ? Container(height: 2.5, color: Colors.white)
                                  : i == _storyIndex
                                  ? AnimatedBuilder(
                                      animation: _progressController,
                                      builder: (_, __) =>
                                          LinearProgressIndicator(
                                            value: _progressController.value,
                                            minHeight: 2.5,
                                            backgroundColor: Colors.white
                                                .withOpacity(0.3),
                                            valueColor:
                                                const AlwaysStoppedAnimation(
                                                  Colors.white,
                                                ),
                                          ),
                                    )
                                  : Container(
                                      height: 2.5,
                                      color: Colors.white.withOpacity(0.3),
                                    ),
                            ),
                          ),
                        );
                      }),
                    ),
                  ),
                  // Header utilisateur
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                            gradient: userPhoto == null
                                ? const LinearGradient(
                                    colors: [
                                      Color(0xFF5E5CE6),
                                      Color(0xFF1A1A2E),
                                    ],
                                  )
                                : null,
                            image: userPhoto != null
                                ? DecorationImage(
                                    image: NetworkImage(userPhoto),
                                    fit: BoxFit.cover,
                                  )
                                : null,
                          ),
                          child: userPhoto == null
                              ? Center(
                                  child: Text(
                                    userName.isNotEmpty
                                        ? userName[0].toUpperCase()
                                        : '?',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 14,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                        const SizedBox(width: 10),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              userName,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                                fontSize: 14,
                              ),
                            ),
                            if (createdAt != null)
                              Text(
                                _timeAgo(createdAt),
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.6),
                                  fontSize: 11,
                                ),
                              ),
                          ],
                        ),
                        const Spacer(),
                        if (isMyStory)
                          GestureDetector(
                            onTap: _deleteStory,
                            child: Container(
                              width: 32,
                              height: 32,
                              margin: const EdgeInsets.only(right: 8),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.black.withOpacity(0.4),
                              ),
                              child: const Icon(
                                Icons.delete_outline_rounded,
                                color: Color(0xFFFF375F),
                                size: 16,
                              ),
                            ),
                          ),
                        GestureDetector(
                          onTap: () => Navigator.pop(context),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.black.withOpacity(0.4),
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
                ],
              ),
            ),
          ),

          // ── Badge son bloqué ────────────────────────────────────
          if (_musicBlocked)
            Positioned(
              top: 90,
              right: 16,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withOpacity(0.55),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: Colors.white.withOpacity(0.15)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.volume_off_rounded,
                          color: Colors.white70,
                          size: 13,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          'Tap pour le son',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.75),
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // ── Musique badge ───────────────────────────────────────
          if (musicTitle.isNotEmpty)
            Positioned(
              bottom: isMyStory ? 80 : 90,
              left: 16,
              right: 16,
              child: Center(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.15),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const _MusicNoteAnimated(),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              '$musicTitle — $musicArtist',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // ── Like + Répondre (story des autres) ──────────────────
          if (!isMyStory)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                top: false,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
                  child: Row(
                    children: [
                      // Champ réponse
                      Expanded(
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(24),
                                color: Colors.white.withOpacity(0.12),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.2),
                                ),
                              ),
                              child: TextField(
                                controller: _replyCtrl,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Répondre à la story...',
                                  hintStyle: TextStyle(
                                    color: Colors.white.withOpacity(0.45),
                                    fontSize: 14,
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                                onTap: () {
                                  _pause();
                                  setState(() => _replyFocused = true);
                                },
                                onChanged: (v) => setState(
                                  () => _replyFocused = v.isNotEmpty,
                                ),
                                onSubmitted: (v) => _sendReply(v),
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Envoyer ou Liker
                      _replyFocused
                          ? GestureDetector(
                              onTap: () => _sendReply(_replyCtrl.text),
                              child: Container(
                                width: 44,
                                height: 44,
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
                                child: const Icon(
                                  Icons.send_rounded,
                                  color: Colors.white,
                                  size: 18,
                                ),
                              ),
                            )
                          : GestureDetector(
                              onTap: _toggleLike,
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _isLiked
                                      ? const Color(0xFFFF375F).withOpacity(0.2)
                                      : Colors.white.withOpacity(0.12),
                                  border: Border.all(
                                    color: _isLiked
                                        ? const Color(0xFFFF375F)
                                        : Colors.white.withOpacity(0.2),
                                  ),
                                ),
                                child: Icon(
                                  _isLiked
                                      ? Icons.favorite_rounded
                                      : Icons.favorite_border_rounded,
                                  color: _isLiked
                                      ? const Color(0xFFFF375F)
                                      : Colors.white,
                                  size: 20,
                                ),
                              ),
                            ),
                    ],
                  ),
                ),
              ),
            ),

          // ── Vues (ma story) ─────────────────────────────────────
          if (isMyStory)
            Positioned(
              bottom: 0,
              left: 0,
              right: 0,
              child: SafeArea(
                top: false,
                child: GestureDetector(
                  onTap: _showViewers,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 14,
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.visibility_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '${views.length} vue${views.length != 1 ? 's' : ''}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(width: 6),
                        if (views.isNotEmpty)
                          Text(
                            '· Voir qui a regardé',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.55),
                              fontSize: 13,
                            ),
                          ),
                        const Spacer(),
                        Icon(
                          Icons.keyboard_arrow_up_rounded,
                          color: Colors.white.withOpacity(0.6),
                          size: 20,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // ── Content ──────────────────────────────────────────────────
  Widget _buildContent(
    String type,
    String mediaUrl,
    String text,
    Color bg,
    Color textCol,
  ) {
    switch (type) {
      case 'video':
        return mediaUrl.isNotEmpty
            ? SizedBox.expand(child: _VideoStoryPlayer(url: mediaUrl))
            : Container(color: Colors.black);

      case 'photo':
        return mediaUrl.isNotEmpty
            ? Image.network(
                mediaUrl,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
                loadingBuilder: (_, child, progress) => progress == null
                    ? child
                    : Container(
                        color: Colors.black,
                        child: const Center(
                          child: CircularProgressIndicator(
                            color: Colors.white54,
                            strokeWidth: 2,
                          ),
                        ),
                      ),
              )
            : Container(color: Colors.black);

      case 'photoText':
      case 'photo_text':
        return Stack(
          fit: StackFit.expand,
          children: [
            if (mediaUrl.isNotEmpty)
              Image.network(
                mediaUrl,
                fit: BoxFit.cover,
                width: double.infinity,
                height: double.infinity,
              ),
            if (text.isNotEmpty)
              Center(
                child: Container(
                  margin: const EdgeInsets.symmetric(horizontal: 32),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: Colors.black.withOpacity(0.45),
                  ),
                  child: Text(
                    text,
                    style: TextStyle(
                      color: textCol,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        );

      case 'text':
      default:
        return Container(
          color: bg,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Text(
                text,
                style: TextStyle(
                  color: textCol,
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                  height: 1.3,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ),
        );
    }
  }

  // ── Helpers ──────────────────────────────────────────────────
  Color _parseColor(String? hex, Color fallback) {
    if (hex == null || hex.isEmpty) return fallback;
    try {
      final h = hex.replaceAll('#', '');
      return Color(int.parse('FF$h', radix: 16));
    } catch (_) {
      return fallback;
    }
  }

  String _timeAgo(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 60) return 'Il y a ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'Il y a ${diff.inHours}h';
    return 'Hier';
  }
}

// ── Video Story Player ────────────────────────────────────────
class _VideoStoryPlayer extends StatefulWidget {
  final String url;
  const _VideoStoryPlayer({required this.url});

  @override
  State<_VideoStoryPlayer> createState() => _VideoStoryPlayerState();
}

class _VideoStoryPlayerState extends State<_VideoStoryPlayer> {
  late VideoPlayerController _controller;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize().then((_) {
        if (mounted) {
          setState(() => _initialized = true);
          _controller.setLooping(true);
          _controller.play();
        }
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized) {
      return const Center(
        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
      );
    }
    return AspectRatio(
      aspectRatio: _controller.value.aspectRatio,
      child: VideoPlayer(_controller),
    );
  }
}

// ── Icône musique animée ──────────────────────────────────────
class _MusicNoteAnimated extends StatefulWidget {
  const _MusicNoteAnimated();

  @override
  State<_MusicNoteAnimated> createState() => _MusicNoteAnimatedState();
}

class _MusicNoteAnimatedState extends State<_MusicNoteAnimated>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;
  late Animation<double> _anim;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 600),
    )..repeat(reverse: true);
    _anim = Tween<double>(
      begin: 0.8,
      end: 1.2,
    ).animate(CurvedAnimation(parent: _ctrl, curve: Curves.easeInOut));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _anim,
    builder: (_, __) => Transform.scale(
      scale: _anim.value,
      child: const Icon(
        Icons.music_note_rounded,
        color: Color(0xFF30D158),
        size: 14,
      ),
    ),
  );
}

// ── Viewers Sheet ─────────────────────────────────────────────
class _ViewersSheet extends StatefulWidget {
  final SupabaseClient supabase;
  final List<String> viewerIds;
  final int viewCount;

  const _ViewersSheet({
    required this.supabase,
    required this.viewerIds,
    required this.viewCount,
  });

  @override
  State<_ViewersSheet> createState() => _ViewersSheetState();
}

class _ViewersSheetState extends State<_ViewersSheet> {
  List<Map<String, dynamic>> _profiles = [];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadProfiles();
  }

  Future<void> _loadProfiles() async {
    if (widget.viewerIds.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    try {
      final data = await widget.supabase
          .from('profiles')
          .select('id, name, photo_url')
          .inFilter('id', widget.viewerIds);
      final safe = <Map<String, dynamic>>[];
      for (final item in data) {
        safe.add(Map<String, dynamic>.from(item));
      }
      if (mounted) {
        setState(() {
          _profiles = safe;
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
        child: Container(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.of(context).size.height * 0.6,
          ),
          decoration: BoxDecoration(
            color: const Color.fromARGB(242, 12, 12, 20),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(color: Colors.white.withOpacity(0.08)),
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 10),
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
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                child: Row(
                  children: [
                    const Icon(
                      Icons.visibility_rounded,
                      color: Colors.white,
                      size: 18,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${widget.viewCount} vue${widget.viewCount != 1 ? 's' : ''}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(color: Colors.white12, height: 1),
              if (_loading)
                const Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(
                    color: Colors.white54,
                    strokeWidth: 2,
                  ),
                )
              else if (_profiles.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(32),
                  child: Text(
                    "Aucune vue pour l'instant",
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.4),
                      fontSize: 14,
                    ),
                  ),
                )
              else
                Flexible(
                  child: ListView.builder(
                    shrinkWrap: true,
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    itemCount: _profiles.length,
                    itemBuilder: (_, i) {
                      final p = _profiles[i];
                      final name = p['name'] ?? '???';
                      final photo = p['photo_url'];
                      return ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 2,
                        ),
                        leading: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: const LinearGradient(
                              colors: [Color(0xFF2A2A3A), Color(0xFF1A1A2E)],
                            ),
                            image: photo != null
                                ? DecorationImage(
                                    image: NetworkImage(photo),
                                    fit: BoxFit.cover,
                                  )
                                : null,
                          ),
                          child: photo == null
                              ? Center(
                                  child: Text(
                                    name.isNotEmpty
                                        ? name[0].toUpperCase()
                                        : '?',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontWeight: FontWeight.w700,
                                      fontSize: 16,
                                    ),
                                  ),
                                )
                              : null,
                        ),
                        title: Text(
                          name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

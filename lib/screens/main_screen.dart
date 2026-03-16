import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';
import 'feed/feed_screen.dart';
import 'home/home_screen.dart';
import 'settings/profile_screen.dart';
import 'video/video_screen.dart';
import 'feed/image_helper.dart';
import 'story/story_creator_screen.dart';
import '../services/auth_services.dart';
import '../services/sparks_service.dart';
import '../widgets/radial_menu.dart';

class MainScreen extends StatefulWidget {
  const MainScreen({super.key});

  @override
  State<MainScreen> createState() => _MainScreenState();
}

class _MainScreenState extends State<MainScreen> {
  final _supabase = Supabase.instance.client;
  final _imageHelper = ImageHelper();
  final _authService = AuthService();

  int _currentIndex = 0;
  Map<String, dynamic>? _profile;

  final GlobalKey<_RadialMenuButtonWrapperState> _radialKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _loadProfile();
  }

  Future<void> _loadProfile() async {
    try {
      final userId = _supabase.auth.currentUser?.id;
      if (userId == null) return;
      final data = await _supabase
          .from('profiles')
          .select()
          .eq('id', userId)
          .single();
      if (mounted) setState(() => _profile = data);
    } catch (_) {}
  }

  void _closeMenu() => _radialKey.currentState?.close();

  void _openCamera() {
    _closeMenu();
    Navigator.push(
      context,
      PageRouteBuilder(
        pageBuilder: (_, anim, __) =>
            FadeTransition(opacity: anim, child: const StoryCreatorScreen()),
        transitionDuration: const Duration(milliseconds: 300),
      ),
    );
  }

  void _showNewPostSheet() {
    _closeMenu();
    final textController = TextEditingController();
    Uint8List? pickedBytes;
    String? pickedMime;
    bool isVideo = false;
    bool isPublishing = false;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(
            bottom: MediaQuery.of(context).viewInsets.bottom,
          ),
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

                    // ── Aperçu fichier sélectionné ─────────
                    if (pickedBytes != null) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(16),
                        child: Stack(
                          children: [
                            isVideo
                                ? Container(
                                    width: double.infinity,
                                    height: 180,
                                    decoration: BoxDecoration(
                                      color: Colors.black,
                                      borderRadius: BorderRadius.circular(16),
                                    ),
                                    child: Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      children: [
                                        const Icon(
                                          Icons.smart_display_rounded,
                                          color: Colors.white,
                                          size: 48,
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          'Vidéo sélectionnée',
                                          style: TextStyle(
                                            color: Colors.white.withOpacity(
                                              0.7,
                                            ),
                                            fontSize: 13,
                                          ),
                                        ),
                                        Text(
                                          '${(pickedBytes!.length / 1024 / 1024).toStringAsFixed(1)} MB',
                                          style: TextStyle(
                                            color: Colors.white.withOpacity(
                                              0.4,
                                            ),
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  )
                                : Image.memory(
                                    pickedBytes!,
                                    width: double.infinity,
                                    height: 180,
                                    fit: BoxFit.cover,
                                  ),
                            Positioned(
                              top: 8,
                              right: 8,
                              child: GestureDetector(
                                onTap: () => setSheetState(() {
                                  pickedBytes = null;
                                  pickedMime = null;
                                  isVideo = false;
                                }),
                                child: Container(
                                  padding: const EdgeInsets.all(6),
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.black.withOpacity(0.6),
                                  ),
                                  child: const Icon(
                                    Icons.close_rounded,
                                    color: Colors.white,
                                    size: 16,
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    // ── Champ texte ────────────────────────
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        color: Colors.white.withOpacity(0.07),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.12),
                        ),
                      ),
                      child: TextField(
                        controller: textController,
                        autofocus: pickedBytes == null,
                        maxLines: 4,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                        ),
                        decoration: InputDecoration(
                          hintText: pickedBytes != null
                              ? 'Ajoute une légende...'
                              : 'Quoi de neuf ?',
                          hintStyle: TextStyle(
                            color: Colors.white.withOpacity(0.35),
                          ),
                          border: InputBorder.none,
                          contentPadding: const EdgeInsets.all(16),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // ── Boutons média ──────────────────────
                    Row(
                      children: [
                        // Photo
                        Expanded(
                          child: GestureDetector(
                            onTap: () async {
                              final picked = await _imageHelper.pickImage(
                                camera: false,
                              );
                              if (picked != null) {
                                setSheetState(() {
                                  pickedBytes = (picked as PlatformFile).bytes;
                                  pickedMime =
                                      (picked as PlatformFile).extension;
                                  isVideo = false;
                                });
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                color: const Color.fromARGB(
                                  255,
                                  107,
                                  151,
                                  227,
                                ).withOpacity(0.12),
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
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.photo_library_rounded,
                                    color: Color.fromARGB(255, 107, 151, 227),
                                    size: 16,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    (!isVideo && pickedBytes != null)
                                        ? 'Changer'
                                        : 'Photo',
                                    style: const TextStyle(
                                      color: Color.fromARGB(255, 107, 151, 227),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        // Vidéo
                        Expanded(
                          child: GestureDetector(
                            onTap: () async {
                              final picked = await _imageHelper.pickVideo();
                              if (picked != null) {
                                setSheetState(() {
                                  pickedBytes = (picked as PlatformFile).bytes;
                                  pickedMime =
                                      (picked as PlatformFile).extension;
                                  isVideo = true;
                                });
                              }
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 10),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                color: const Color(
                                  0xFF30D158,
                                ).withOpacity(0.12),
                                border: Border.all(
                                  color: const Color(
                                    0xFF30D158,
                                  ).withOpacity(0.3),
                                ),
                              ),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    Icons.smart_display_rounded,
                                    color: Color(0xFF30D158),
                                    size: 16,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    (isVideo && pickedBytes != null)
                                        ? 'Changer'
                                        : 'Vidéo',
                                    style: const TextStyle(
                                      color: Color(0xFF30D158),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // ── Bouton publier ─────────────────────
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: GestureDetector(
                        onTap: isPublishing
                            ? null
                            : () async {
                                final content = textController.text.trim();
                                if (content.isEmpty && pickedBytes == null) {
                                  return;
                                }
                                final userId = _supabase.auth.currentUser?.id;
                                if (userId == null) return;
                                setSheetState(() => isPublishing = true);

                                try {
                                  if (pickedBytes != null && isVideo) {
                                    final fileName =
                                        '${userId}_${DateTime.now().millisecondsSinceEpoch}.mp4';
                                    await _supabase.storage
                                        .from('videos')
                                        .uploadBinary(
                                          fileName,
                                          pickedBytes!,
                                          fileOptions: FileOptions(
                                            contentType:
                                                pickedMime ?? 'video/mp4',
                                          ),
                                        );
                                    final videoUrl = _supabase.storage
                                        .from('videos')
                                        .getPublicUrl(fileName);
                                    await _supabase.from('posts').insert({
                                      'user_id': userId,
                                      'content': content,
                                      'media_url': videoUrl,
                                      'media_type': 'video',
                                      'likes': [],
                                      'comments_count': 0,
                                    });
                                    await SparksService.earn(
                                      10,
                                      'posted_content',
                                    );
                                    await SparksService.updateMission(
                                      'posted_content',
                                    );
                                    await SparksService.checkMissionBonus();
                                    Navigator.pop(ctx);
                                    setState(() => _currentIndex = 4);
                                  } else if (pickedBytes != null) {
                                    final ext = pickedMime == 'image/png'
                                        ? 'png'
                                        : 'jpg';
                                    final fileName =
                                        '${userId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
                                    await _supabase.storage
                                        .from('posts')
                                        .uploadBinary(
                                          fileName,
                                          pickedBytes!,
                                          fileOptions: FileOptions(
                                            contentType:
                                                pickedMime ?? 'image/jpeg',
                                          ),
                                        );
                                    final imageUrl = _supabase.storage
                                        .from('posts')
                                        .getPublicUrl(fileName);
                                    await _supabase.from('posts').insert({
                                      'user_id': userId,
                                      'content': content,
                                      'media_url': imageUrl,
                                      'media_type': 'image',
                                      'likes': [],
                                      'comments_count': 0,
                                    });
                                    await SparksService.earn(
                                      10,
                                      'posted_content',
                                    );
                                    await SparksService.updateMission(
                                      'posted_content',
                                    );
                                    await SparksService.checkMissionBonus();
                                    Navigator.pop(ctx);
                                    setState(() => _currentIndex = 0);
                                  } else {
                                    await _supabase.from('posts').insert({
                                      'user_id': userId,
                                      'content': content,
                                      'media_type': 'text',
                                      'likes': [],
                                      'comments_count': 0,
                                    });
                                    await SparksService.earn(
                                      10,
                                      'posted_content',
                                    );
                                    await SparksService.updateMission(
                                      'posted_content',
                                    );
                                    await SparksService.checkMissionBonus();
                                    Navigator.pop(ctx);
                                    setState(() => _currentIndex = 0);
                                  }
                                } catch (e) {
                                  setSheetState(() => isPublishing = false);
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
                          child: isPublishing
                              ? const SizedBox(
                                  width: 22,
                                  height: 22,
                                  child: CircularProgressIndicator(
                                    color: Colors.white,
                                    strokeWidth: 2.5,
                                  ),
                                )
                              : const Text(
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
      ),
    );
  }

  Widget _buildCurrentPage() {
    switch (_currentIndex) {
      case 0:
        return const FeedScreenEmbed();
      case 1:
        return const HomeScreen();
      case 3:
        return const ProfileScreen();
      case 4:
        if (kIsWeb) {
          return VideoScreen(onBack: () => setState(() => _currentIndex = 0));
        }
        return Scaffold(
          backgroundColor: const Color.fromARGB(255, 33, 33, 33),
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('🎬', style: TextStyle(fontSize: 48)),
                const SizedBox(height: 16),
                const Text(
                  'Vidéos',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Disponible sur appareil physique',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.4),
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 24),
                GestureDetector(
                  onTap: () => setState(() => _currentIndex = 0),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: Colors.white.withOpacity(0.1),
                    ),
                    child: const Text(
                      'Retour',
                      style: TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      default:
        return const FeedScreenEmbed();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 33, 33, 33),
      body: Stack(
        children: [
          _buildCurrentPage(),
          if (_currentIndex != 4)
            _RadialMenuButtonWrapper(
              key: _radialKey,
              userPhotoUrl: _profile?['photo_url'],
              onCamera: _openCamera,
              onFeed: () {
                _closeMenu();
                setState(() => _currentIndex = 0);
              },
              onConversations: () {
                _closeMenu();
                setState(() => _currentIndex = 1);
              },
              onVideos: () {
                _closeMenu();
                setState(() => _currentIndex = 4);
              },
              onProfile: () {
                _closeMenu();
                setState(() => _currentIndex = 3);
              },
              onNewPost: _showNewPostSheet,
            ),
        ],
      ),
    );
  }
}

class _RadialMenuButtonWrapper extends StatefulWidget {
  final String? userPhotoUrl;
  final VoidCallback onCamera;
  final VoidCallback onFeed;
  final VoidCallback onConversations;
  final VoidCallback onVideos;
  final VoidCallback onProfile;
  final VoidCallback onNewPost;

  const _RadialMenuButtonWrapper({
    super.key,
    this.userPhotoUrl,
    required this.onCamera,
    required this.onFeed,
    required this.onConversations,
    required this.onVideos,
    required this.onProfile,
    required this.onNewPost,
  });

  @override
  State<_RadialMenuButtonWrapper> createState() =>
      _RadialMenuButtonWrapperState();
}

class _RadialMenuButtonWrapperState extends State<_RadialMenuButtonWrapper> {
  final GlobalKey<RadialMenuButtonState> _menuKey = GlobalKey();

  void close() => _menuKey.currentState?.close();

  @override
  Widget build(BuildContext context) {
    return RadialMenuButton(
      key: _menuKey,
      userPhotoUrl: widget.userPhotoUrl,
      onCamera: widget.onCamera,
      onFeed: widget.onFeed,
      onConversations: widget.onConversations,
      onVideos: widget.onVideos,
      onProfile: widget.onProfile,
      onNewPost: widget.onNewPost,
    );
  }
}

class FeedScreenEmbed extends StatelessWidget {
  const FeedScreenEmbed({super.key});

  @override
  Widget build(BuildContext context) {
    return const FeedScreen();
  }
}

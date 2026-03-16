import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';
import 'dart:async';
import 'dart:convert';
import 'package:file_picker/file_picker.dart';
import 'package:just_audio/just_audio.dart';
import 'package:http/http.dart' as http;

class StoryCreatorScreen extends StatefulWidget {
  const StoryCreatorScreen({super.key});

  @override
  State<StoryCreatorScreen> createState() => _StoryCreatorScreenState();
}

class _StoryCreatorScreenState extends State<StoryCreatorScreen>
    with TickerProviderStateMixin {
  final _supabase = Supabase.instance.client;

  // Type sélectionné
  _StoryType _type = _StoryType.photo;

  // Photo / Vidéo
  Uint8List? _imageBytes;
  String? _imageMime;
  bool _isVideo = false;
  String? _videoObjectUrl; // pour prévisualisation web

  // Texte
  final _textCtrl = TextEditingController();
  Color _textColor = Colors.white;
  Color _bgColor = const Color(0xFF1A1A2E);

  // Superposition texte sur photo
  String _overlayText = '';
  final _overlayCtrl = TextEditingController();
  bool _showOverlayInput = false;

  // Musique
  Map<String, dynamic>? _selectedMusic;
  final bool _showMusicSheet = false;

  // Publish
  bool _isPublishing = false;

  // Animation
  late AnimationController _shimmerController;

  @override
  void initState() {
    super.initState();
    _shimmerController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat();
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    _overlayCtrl.dispose();
    _shimmerController.dispose();
    super.dispose();
  }

  // ── Picker image ────────────────────────────────────────────
  Future<void> _pickImage() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.image,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes!;
    final ext = file.extension ?? 'jpg';
    final mime = ext == 'png' ? 'image/png' : 'image/jpeg';
    setState(() {
      _imageBytes = Uint8List.fromList(bytes);
      _imageMime = mime;
      _isVideo = false;
      _videoObjectUrl = null;
      _type = _StoryType.photo;
    });
  }

  Future<void> _pickVideo() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.video,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final bytes = file.bytes!;
    setState(() {
      _imageBytes = Uint8List.fromList(bytes);
      _imageMime = 'video/mp4';
      _isVideo = true;
      _videoObjectUrl = null;
      _type = _StoryType.video;
    });
  }

  // ── Publish ──────────────────────────────────────────────────
  Future<void> _publish() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId == null) return;

    // Validation
    if (_type == _StoryType.text && _textCtrl.text.trim().isEmpty) {
      _snack('Écris quelque chose !');
      return;
    }
    if ((_type == _StoryType.photo || _type == _StoryType.photoText) &&
        _imageBytes == null) {
      _snack('Choisis une photo');
      return;
    }
    if (_type == _StoryType.video && _imageBytes == null) {
      _snack('Choisis une vidéo');
      return;
    }

    setState(() => _isPublishing = true);
    HapticFeedback.mediumImpact();

    try {
      String mediaUrl = '';

      if (_imageBytes != null) {
        if (_isVideo) {
          final ext = 'mp4';
          final fileName =
              '${userId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
          await _supabase.storage
              .from('stories')
              .uploadBinary(
                fileName,
                _imageBytes!,
                fileOptions: FileOptions(
                  contentType: _imageMime ?? 'video/mp4',
                ),
              );
          mediaUrl = _supabase.storage.from('stories').getPublicUrl(fileName);
        } else {
          final ext = _imageMime == 'image/png' ? 'png' : 'jpg';
          final fileName =
              '${userId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
          await _supabase.storage
              .from('stories')
              .uploadBinary(
                fileName,
                _imageBytes!,
                fileOptions: FileOptions(
                  contentType: _imageMime ?? 'image/jpeg',
                ),
              );
          mediaUrl = _supabase.storage.from('stories').getPublicUrl(fileName);
        }
      }

      final expires = DateTime.now()
          .add(const Duration(hours: 24))
          .toIso8601String();

      await _supabase.from('stories').insert({
        'user_id': userId,
        'type': _type.name,
        'media_url': mediaUrl,
        'text_content': _type == _StoryType.text
            ? _textCtrl.text.trim()
            : _type == _StoryType.photoText
            ? _overlayText
            : '',
        'text_color':
            '#${_textColor.value.toRadixString(16).padLeft(8, '0').substring(2)}',
        'bg_color':
            '#${_bgColor.value.toRadixString(16).padLeft(8, '0').substring(2)}',
        'music_title': _selectedMusic?['title'] ?? '',
        'music_artist': _selectedMusic?['artist'] ?? '',
        'music_preview_url': _selectedMusic?['preview_url'] ?? '',
        'music_cover_url': _selectedMusic?['cover_url'] ?? '',
        'views': [],
        'expires_at': expires,
      });

      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() => _isPublishing = false);
      _snack('Erreur : $e');
    }
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: const Color(0xFF5E5CE6).withOpacity(0.9),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // ── BG colors prédéfinis ──────────────────────────────────────
  static const List<Color> _bgColors = [
    Color(0xFF1A1A2E),
    Color(0xFF16213E),
    Color(0xFF0F3460),
    Color(0xFF533483),
    Color(0xFF2D132C),
    Color(0xFF1B1B2F),
    Color(0xFF0D0D0D),
    Color(0xFF1A2A1A),
    Color(0xFF2A1A1A),
    Color(0xFF1A2A2A),
  ];

  static const List<Color> _textColors = [
    Colors.white,
    Colors.black,
    Color(0xFF5E5CE6),
    Color(0xFF30D158),
    Color(0xFFFF375F),
    Color(0xFFFFD60A),
    Color(0xFF5AC8FA),
    Color(0xFFFF9F0A),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          // ── Prévisualisation ─────────────────────────────────
          _buildPreview(),

          // ── Barre du haut ─────────────────────────────────────
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.black.withOpacity(0.5),
                      ),
                      child: const Icon(
                        Icons.close_rounded,
                        color: Colors.white,
                        size: 20,
                      ),
                    ),
                  ),
                  const Spacer(),
                  // Type chips
                  _TypeChips(
                    current: _type,
                    onChanged: (t) => setState(() {
                      _type = t;
                      _imageBytes = null;
                    }),
                  ),
                  const Spacer(),
                  const SizedBox(width: 38),
                ],
              ),
            ),
          ),

          // ── Outils droite ─────────────────────────────────────
          Positioned(
            right: 12,
            bottom: 120,
            child: SafeArea(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Photo picker
                  if (_type == _StoryType.photo ||
                      _type == _StoryType.photoText)
                    _ToolBtn(
                      icon: Icons.photo_library_rounded,
                      onTap: _pickImage,
                    ),
                  const SizedBox(height: 10),
                  // Vidéo picker
                  if (_type == _StoryType.video)
                    _ToolBtn(
                      icon: Icons.video_library_rounded,
                      onTap: _pickVideo,
                    ),
                  const SizedBox(height: 10),
                  // Texte superposé (photo+texte)
                  if (_type == _StoryType.photoText)
                    _ToolBtn(
                      icon: Icons.text_fields_rounded,
                      onTap: () => setState(
                        () => _showOverlayInput = !_showOverlayInput,
                      ),
                    ),
                  if (_type == _StoryType.photoText) const SizedBox(height: 10),
                  // Couleur BG (texte seul)
                  if (_type == _StoryType.text)
                    _ToolBtn(icon: Icons.palette_rounded, onTap: _showBgPicker),
                  if (_type == _StoryType.text) const SizedBox(height: 10),
                  // Musique
                  if (_type != _StoryType.text)
                    _ToolBtn(
                      icon: Icons.music_note_rounded,
                      active: _selectedMusic != null,
                      onTap: () => _showMusicPicker(),
                    ),
                ],
              ),
            ),
          ),

          // ── Input texte superposé ─────────────────────────────
          if (_showOverlayInput)
            Positioned(
              bottom: 120,
              left: 20,
              right: 70,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    color: Colors.black.withOpacity(0.4),
                    child: TextField(
                      controller: _overlayCtrl,
                      style: const TextStyle(color: Colors.white, fontSize: 15),
                      maxLines: 2,
                      decoration: const InputDecoration(
                        hintText: 'Texte sur la photo...',
                        hintStyle: TextStyle(color: Colors.white54),
                        border: InputBorder.none,
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => _overlayText = v),
                    ),
                  ),
                ),
              ),
            ),

          // ── Musique sélectionnée badge ─────────────────────────
          if (_selectedMusic != null)
            Positioned(
              bottom: 115,
              left: 16,
              child: GestureDetector(
                onTap: _showMusicPicker,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withOpacity(0.5),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                          color: Colors.white.withOpacity(0.2),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.music_note_rounded,
                            color: Color(0xFF30D158),
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            '${_selectedMusic!['title']} — ${_selectedMusic!['artist']}',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(width: 6),
                          GestureDetector(
                            onTap: () => setState(() => _selectedMusic = null),
                            child: Icon(
                              Icons.close_rounded,
                              color: Colors.white.withOpacity(0.5),
                              size: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // ── Barre du bas ──────────────────────────────────────
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                child: Row(
                  children: [
                    // Couleur texte (type texte)
                    if (_type == _StoryType.text ||
                        _type == _StoryType.photoText)
                      Expanded(
                        child: SizedBox(
                          height: 32,
                          child: ListView.builder(
                            scrollDirection: Axis.horizontal,
                            itemCount: _textColors.length,
                            itemBuilder: (_, i) => GestureDetector(
                              onTap: () =>
                                  setState(() => _textColor = _textColors[i]),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                width: 28,
                                height: 28,
                                margin: const EdgeInsets.only(right: 8),
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: _textColors[i],
                                  border: Border.all(
                                    color: _textColor == _textColors[i]
                                        ? Colors.white
                                        : Colors.white24,
                                    width: _textColor == _textColors[i]
                                        ? 2.5
                                        : 1,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      const Spacer(),
                    const SizedBox(width: 12),
                    // Bouton publier
                    GestureDetector(
                      onTap: _isPublishing ? null : _publish,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 28,
                          vertical: 13,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(28),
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
                        child: _isPublishing
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(
                                  color: Colors.white,
                                  strokeWidth: 2,
                                ),
                              )
                            : const Text(
                                'Publier',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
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
    );
  }

  // ── Prévisualisation centrale ────────────────────────────────
  Widget _buildPreview() {
    switch (_type) {
      case _StoryType.video:
        return _videoObjectUrl != null
            ? Stack(
                fit: StackFit.expand,
                children: [
                  // Prévisualisation vidéo via HtmlElementView
                  Container(
                    color: Colors.black,
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.check_circle_rounded,
                            color: Color(0xFF30D158),
                            size: 56,
                          ),
                          const SizedBox(height: 12),
                          const Text(
                            'Vidéo prête',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'La vidéo sera publiée en story',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.5),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              )
            : _EmptyPreview(
                onTap: _pickVideo,
                label: 'Appuie pour choisir une vidéo',
              );

      case _StoryType.photo:
        return _imageBytes != null
            ? SizedBox.expand(
                child: Image.memory(_imageBytes!, fit: BoxFit.cover),
              )
            : _EmptyPreview(
                onTap: _pickImage,
                label: 'Appuie pour choisir une photo',
              );

      case _StoryType.photoText:
        return Stack(
          fit: StackFit.expand,
          children: [
            _imageBytes != null
                ? Image.memory(_imageBytes!, fit: BoxFit.cover)
                : _EmptyPreview(
                    onTap: _pickImage,
                    label: 'Appuie pour choisir une photo',
                  ),
            if (_overlayText.isNotEmpty)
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
                    _overlayText,
                    style: TextStyle(
                      color: _textColor,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      shadows: const [
                        Shadow(blurRadius: 8, color: Colors.black54),
                      ],
                    ),
                    textAlign: TextAlign.center,
                  ),
                ),
              ),
          ],
        );

      case _StoryType.text:
        return GestureDetector(
          onTap: () => FocusScope.of(context).requestFocus(FocusNode()),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 400),
            color: _bgColor,
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 32),
                child: TextField(
                  controller: _textCtrl,
                  style: TextStyle(
                    color: _textColor,
                    fontSize: 26,
                    fontWeight: FontWeight.w700,
                    height: 1.3,
                  ),
                  maxLines: null,
                  textAlign: TextAlign.center,
                  decoration: InputDecoration(
                    hintText: 'Dis quelque chose...',
                    hintStyle: TextStyle(
                      color: _textColor.withOpacity(0.4),
                      fontSize: 26,
                      fontWeight: FontWeight.w700,
                    ),
                    border: InputBorder.none,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
            ),
          ),
        );
    }
  }

  // ── BG picker ────────────────────────────────────────────────
  void _showBgPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(
            padding: const EdgeInsets.all(20),
            color: const Color.fromARGB(230, 16, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.2),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                const Text(
                  'Couleur de fond',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: _bgColors
                      .map(
                        (c) => GestureDetector(
                          onTap: () {
                            setState(() => _bgColor = c);
                            Navigator.pop(context);
                          },
                          child: Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: c,
                              border: Border.all(
                                color: _bgColor == c
                                    ? Colors.white
                                    : Colors.white24,
                                width: _bgColor == c ? 3 : 1,
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Music picker ─────────────────────────────────────────────
  void _showMusicPicker() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _MusicPickerSheet(
        onSelected: (music) {
          setState(() => _selectedMusic = music);
          Navigator.pop(context);
        },
      ),
    );
  }
}

// ── Type enum ─────────────────────────────────────────────────
enum _StoryType { photo, video, text, photoText }

// ── TypeChips ─────────────────────────────────────────────────
class _TypeChips extends StatelessWidget {
  final _StoryType current;
  final void Function(_StoryType) onChanged;
  const _TypeChips({required this.current, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    final types = [
      (_StoryType.photo, 'Photo'),
      (_StoryType.video, 'Vidéo'),
      (_StoryType.text, 'Texte'),
      (_StoryType.photoText, 'Photo + Texte'),
    ];
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: types.map((t) {
          final sel = current == t.$1;
          return GestureDetector(
            onTap: () => onChanged(t.$1),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              margin: const EdgeInsets.only(left: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                color: sel ? Colors.white : Colors.white.withOpacity(0.12),
              ),
              child: Text(
                t.$2,
                style: TextStyle(
                  color: sel ? Colors.black : Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}

// ── ToolBtn ───────────────────────────────────────────────────
class _ToolBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  const _ToolBtn({
    required this.icon,
    required this.onTap,
    this.active = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 42,
        height: 42,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: active
              ? const Color(0xFF30D158).withOpacity(0.25)
              : Colors.black.withOpacity(0.45),
          border: Border.all(
            color: active
                ? const Color(0xFF30D158)
                : Colors.white.withOpacity(0.25),
          ),
        ),
        child: Icon(
          icon,
          color: active ? const Color(0xFF30D158) : Colors.white,
          size: 20,
        ),
      ),
    );
  }
}

// ── EmptyPreview ──────────────────────────────────────────────
class _EmptyPreview extends StatelessWidget {
  final VoidCallback onTap;
  final String label;
  const _EmptyPreview({required this.onTap, required this.label});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        color: const Color(0xFF0D0D0D),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.add_photo_alternate_rounded,
                color: Colors.white.withOpacity(0.3),
                size: 64,
              ),
              const SizedBox(height: 12),
              Text(
                label,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.4),
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Music Picker Sheet ─────────────────────────────────────────
class _MusicPickerSheet extends StatefulWidget {
  final void Function(Map<String, dynamic>) onSelected;
  const _MusicPickerSheet({required this.onSelected});

  @override
  State<_MusicPickerSheet> createState() => _MusicPickerSheetState();
}

class _MusicPickerSheetState extends State<_MusicPickerSheet> {
  final _searchCtrl = TextEditingController();
  List<Map<String, dynamic>> _results = [];
  bool _isSearching = false;
  final bool _showImport = false;
  Timer? _debounce;
  AudioPlayer? _previewPlayer;
  String? _playingUrl;

  @override
  void dispose() {
    _searchCtrl.dispose();
    _debounce?.cancel();
    _previewPlayer?.stop();
    _previewPlayer?.dispose();
    _previewPlayer = null;
    super.dispose();
  }

  void _togglePreview(String url) async {
    if (_playingUrl == url) {
      await _previewPlayer?.stop();
      setState(() {
        _playingUrl = null;
      });
    } else {
      await _previewPlayer?.stop();
      _previewPlayer?.dispose();
      _previewPlayer = AudioPlayer();
      await _previewPlayer!.setUrl(url).catchError((_) {});
      _previewPlayer!.play().catchError((_) {});
      _previewPlayer!.playerStateStream.listen((state) {
        if (state.processingState == ProcessingState.completed) {
          if (mounted) setState(() => _playingUrl = null);
        }
      });
      setState(() => _playingUrl = url);
    }
  }

  Future<void> _search(String q) async {
    if (q.trim().isEmpty) {
      setState(() => _results = []);
      return;
    }
    setState(() => _isSearching = true);
    try {
      final deezerUrl =
          'https://api.deezer.com/search?q=${Uri.encodeComponent(q)}&limit=10';
      final proxyUrl =
          'https://corsproxy.io/?${Uri.encodeComponent(deezerUrl)}';
      final response = await http.get(Uri.parse(proxyUrl));
      if (response.statusCode != 200) throw Exception('error');
      final raw = response.body;
      if (raw.isEmpty) throw Exception('empty');

      final decoded = jsonDecode(raw);
      final data = decoded['data'];
      if (data is! List) throw Exception('no data');

      final items = <Map<String, dynamic>>[];
      for (final track in data) {
        if (track is! Map) continue;
        final title = track['title']?.toString() ?? '';
        final preview = track['preview']?.toString() ?? '';
        if (title.isEmpty || preview.isEmpty) continue;
        final artist = track['artist'] is Map
            ? track['artist']['name']?.toString() ?? ''
            : '';
        final album = track['album'] is Map ? track['album'] : null;
        final cover =
            album?['cover_small']?.toString() ??
            album?['cover']?.toString() ??
            '';
        items.add({
          'title': title,
          'artist': artist,
          'preview_url': preview,
          'cover_url': cover,
        });
      }
      setState(() {
        _results = items;
        _isSearching = false;
      });
    } catch (e) {
      setState(() {
        _results = [];
        _isSearching = false;
      });
    }
  }

  Future<void> _importAudio() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.audio,
      withData: true,
    );
    if (result == null || result.files.isEmpty) return;
    final file = result.files.first;
    final name = file.name.replaceAll(RegExp(r'\.[^\.]+$'), '');
    final bytes = Uint8List.fromList(file.bytes!);

    try {
      final supabase = Supabase.instance.client;
      final userId = supabase.auth.currentUser?.id ?? 'unknown';
      final ext = file.extension ?? 'mp3';
      final fileName =
          'audio_${userId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final mime = 'audio/$ext';
      await supabase.storage
          .from('stories')
          .uploadBinary(
            fileName,
            bytes,
            fileOptions: FileOptions(contentType: mime),
          );
      final publicUrl = supabase.storage.from('stories').getPublicUrl(fileName);
      widget.onSelected({
        'title': name,
        'artist': 'Fichier importé',
        'preview_url': publicUrl,
        'cover_url': '',
      });
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur import audio : $e'),
            backgroundColor: Colors.red.withOpacity(0.85),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
        child: Container(
          height: MediaQuery.of(context).size.height * 0.72,
          decoration: BoxDecoration(
            color: const Color.fromARGB(242, 12, 12, 20),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(color: Colors.white.withOpacity(0.08)),
            ),
          ),
          child: Column(
            children: [
              // Handle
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
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 10),
                child: Row(
                  children: [
                    const Text('🎵', style: TextStyle(fontSize: 18)),
                    const SizedBox(width: 8),
                    const Text(
                      'Ajouter de la musique',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const Spacer(),
                    // Importer fichier
                    GestureDetector(
                      onTap: _importAudio,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          color: Colors.white.withOpacity(0.08),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.15),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.upload_rounded,
                              color: Colors.white.withOpacity(0.7),
                              size: 14,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'Importer',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.7),
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              // Search bar
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  height: 42,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: Colors.white.withOpacity(0.07),
                    border: Border.all(color: Colors.white.withOpacity(0.12)),
                  ),
                  child: Row(
                    children: [
                      const SizedBox(width: 12),
                      Icon(
                        Icons.search_rounded,
                        color: Colors.white.withOpacity(0.4),
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: TextField(
                          controller: _searchCtrl,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 14,
                          ),
                          decoration: InputDecoration(
                            hintText: 'Titre, artiste...',
                            hintStyle: TextStyle(
                              color: Colors.white.withOpacity(0.3),
                              fontSize: 14,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.zero,
                          ),
                          onChanged: (v) {
                            _debounce?.cancel();
                            _debounce = Timer(
                              const Duration(milliseconds: 500),
                              () => _search(v),
                            );
                          },
                        ),
                      ),
                      if (_isSearching)
                        Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              color: Colors.white.withOpacity(0.5),
                              strokeWidth: 2,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              // Résultats
              Expanded(
                child: _results.isEmpty
                    ? Center(
                        child: Text(
                          _searchCtrl.text.isEmpty
                              ? 'Recherche une musique ci-dessus'
                              : 'Aucun résultat',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.3),
                            fontSize: 14,
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        itemCount: _results.length,
                        itemBuilder: (_, i) {
                          final track = _results[i];
                          final previewUrl = track['preview_url'] ?? '';
                          final isPlaying = _playingUrl == previewUrl;
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              color: isPlaying
                                  ? const Color(0xFF5E5CE6).withOpacity(0.12)
                                  : Colors.white.withOpacity(0.05),
                              border: Border.all(
                                color: isPlaying
                                    ? const Color(0xFF5E5CE6).withOpacity(0.4)
                                    : Colors.white.withOpacity(0.08),
                              ),
                            ),
                            child: Row(
                              children: [
                                // Cover + play overlay
                                GestureDetector(
                                  onTap: () => _togglePreview(previewUrl),
                                  child: Stack(
                                    children: [
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(8),
                                        child:
                                            track['cover_url']?.isNotEmpty ==
                                                true
                                            ? Image.network(
                                                track['cover_url'],
                                                width: 44,
                                                height: 44,
                                                fit: BoxFit.cover,
                                                errorBuilder: (_, __, ___) =>
                                                    Container(
                                                      width: 44,
                                                      height: 44,
                                                      color: Colors.white12,
                                                      child: const Icon(
                                                        Icons
                                                            .music_note_rounded,
                                                        color: Colors.white54,
                                                        size: 20,
                                                      ),
                                                    ),
                                              )
                                            : Container(
                                                width: 44,
                                                height: 44,
                                                color: Colors.white12,
                                                child: const Icon(
                                                  Icons.music_note_rounded,
                                                  color: Colors.white54,
                                                  size: 20,
                                                ),
                                              ),
                                      ),
                                      Positioned.fill(
                                        child: Container(
                                          decoration: BoxDecoration(
                                            borderRadius: BorderRadius.circular(
                                              8,
                                            ),
                                            color: Colors.black.withOpacity(
                                              0.4,
                                            ),
                                          ),
                                          child: Icon(
                                            isPlaying
                                                ? Icons.pause_rounded
                                                : Icons.play_arrow_rounded,
                                            color: Colors.white,
                                            size: 22,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        track['title'] ?? '',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w600,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        track['artist'] ?? '',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.5),
                                          fontSize: 11,
                                        ),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                // Bouton sélectionner
                                GestureDetector(
                                  onTap: () {
                                    setState(() => _playingUrl = null);
                                    widget.onSelected(track);
                                  },
                                  child: Icon(
                                    Icons.add_circle_rounded,
                                    color: const Color(
                                      0xFF5E5CE6,
                                    ).withOpacity(0.8),
                                    size: 22,
                                  ),
                                ),
                              ],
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

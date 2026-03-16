import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';
import 'dart:typed_data';
import 'dart:async';
import 'package:file_picker/file_picker.dart';
import 'package:http/http.dart' as http;
import 'package:geolocator/geolocator.dart';
import 'package:record/record.dart';
import 'package:audioplayers/audioplayers.dart';
import 'dart:io';
import 'package:image_picker/image_picker.dart';
import '../../models/message_model.dart';
import '../../services/chat_service.dart';
import '../../services/sparks_service.dart';
import '../../utils/platform_helper.dart';
import '../profile/user_profile_screen.dart';

class ChatScreen extends StatefulWidget {
  final String conversationId;
  final String otherUserName;
  final String otherUserId;
  final bool isOnline;

  const ChatScreen({
    super.key,
    required this.conversationId,
    required this.otherUserName,
    required this.otherUserId,
    this.isOnline = false,
  });

  @override
  State<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends State<ChatScreen> with TickerProviderStateMixin {
  final _messageController = TextEditingController();
  final _scrollController = ScrollController();
  final _chatService = ChatService();
  final _currentUserId = Supabase.instance.client.auth.currentUser!.id;
  List<MessageModel> _messages = [];
  bool _showAttachMenu = false;
  bool _isRecording = false;
  bool _isMessagesLoading = true;
  final _audioRecorder = AudioRecorder();
  String? _recordingPath;
  Duration _recordingDuration = Duration.zero;
  Timer? _recordingTimer;
  String? _editingMessageId;
  MessageModel? _replyMessage;
  bool _showTimes = false;
  late AnimationController _attachMenuController;
  late Animation<double> _attachMenuAnimation;
  late AnimationController _micPulseController;
  late Animation<double> _micPulseAnimation;
  late AnimationController _ambianceController;

  // ── Système d'ambiances ──────────────────────────────────────
  _ChatAmbiance _currentAmbiance = _ChatAmbiance.default_;
  _ChatAmbiance? _manualAmbiance; // null = auto
  final List<DateTime> _recentMessageTimes = [];

  _ChatAmbiance get _activeAmbiance => _manualAmbiance ?? _currentAmbiance;

  void _detectAmbiance(String text) {
    // 1. Mots-clés
    final lower = text.toLowerCase();
    _ChatAmbiance? detected;

    if (lower.contains('❤️') ||
        lower.contains('💕') ||
        lower.contains('amour') ||
        lower.contains('manque') ||
        lower.contains('beau') ||
        lower.contains('magnifique') ||
        lower.contains('chéri')) {
      detected = _ChatAmbiance.romantique;
    } else if (lower.contains('😂') ||
        lower.contains('lol') ||
        lower.contains('mdr') ||
        lower.contains('mort de rire') ||
        lower.contains('haha') ||
        lower.contains('ptdr') ||
        lower.contains('😆')) {
      detected = _ChatAmbiance.drole;
    } else if (lower.contains('🔥') ||
        lower.contains('incroyable') ||
        lower.contains('fou') ||
        lower.contains('chaud') ||
        lower.contains('intense') ||
        lower.contains('grave')) {
      detected = _ChatAmbiance.intense;
    } else if (lower.contains('calme') ||
        lower.contains('tranquille') ||
        lower.contains('zen') ||
        lower.contains('repose') ||
        lower.contains('paisible') ||
        lower.contains('cool')) {
      detected = _ChatAmbiance.calme;
    } else if (lower.contains('allez') ||
        lower.contains("let's go") ||
        lower.contains('vite') ||
        lower.contains('speed') ||
        lower.contains('go') ||
        lower.contains('⚡') ||
        lower.contains('🚀')) {
      detected = _ChatAmbiance.energique;
    }

    // 2. Fréquence des messages (3+ en 30 secondes)
    final now = DateTime.now();
    _recentMessageTimes.add(now);
    _recentMessageTimes.removeWhere((t) => now.difference(t).inSeconds > 30);
    if (_recentMessageTimes.length >= 3 && detected == null) {
      detected = _ChatAmbiance.energique;
    }

    // 3. Heure (seulement si aucun mot-clé)
    if (detected == null && _manualAmbiance == null) {
      final hour = now.hour;
      if (hour >= 6 && hour < 11)
        detected = _ChatAmbiance.matin;
      else if (hour >= 22 || hour < 6)
        detected = _ChatAmbiance.nuit;
    }

    if (detected != null && detected != _currentAmbiance) {
      setState(() => _currentAmbiance = detected!);
      _ambianceController.reset();
      _ambianceController.forward();
      HapticFeedback.lightImpact();
    }
  }

  void _setManualAmbiance(_ChatAmbiance? ambiance) {
    setState(() => _manualAmbiance = ambiance);
    _ambianceController.reset();
    _ambianceController.forward();
  }

  void _showAmbiancePicker() {
    HapticFeedback.lightImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => _AmbiancePicker(
        current: _activeAmbiance,
        isManual: _manualAmbiance != null,
        onSelect: (a) {
          Navigator.pop(context);
          _setManualAmbiance(a);
        },
        onAuto: () {
          Navigator.pop(context);
          _setManualAmbiance(null);
        },
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _attachMenuController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
    );
    _attachMenuAnimation = CurvedAnimation(
      parent: _attachMenuController,
      curve: Curves.easeOutBack,
    );
    _micPulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 700),
    );
    _micPulseAnimation = Tween<double>(begin: 1.0, end: 1.25).animate(
      CurvedAnimation(parent: _micPulseController, curve: Curves.easeInOut),
    );
    _ambianceController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _ambianceController.forward();
    // Ambiance par heure au démarrage
    final hour = DateTime.now().hour;
    if (hour >= 6 && hour < 11)
      _currentAmbiance = _ChatAmbiance.matin;
    else if (hour >= 22 || hour < 6)
      _currentAmbiance = _ChatAmbiance.nuit;
    _loadMessages().then((_) => _markMessagesAsRead());
    _messageController.addListener(() => setState(() {}));
    Stream.periodic(const Duration(seconds: 2)).listen((_) {
      if (mounted) _loadMessages();
    });
  }

  Future<void> _markMessagesAsRead() async {
    try {
      await Supabase.instance.client
          .from('messages')
          .update({'is_read': true})
          .eq('conversation_id', widget.conversationId)
          .eq('is_read', false)
          .neq('sender_id', _currentUserId);
    } catch (_) {}
  }

  Future<void> _loadMessages() async {
    final data = await Supabase.instance.client
        .from('messages')
        .select()
        .eq('conversation_id', widget.conversationId)
        .order(
          'created_at',
          ascending: true,
        ); // ← ascendant, plus récent en bas
    if (mounted) {
      setState(() {
        _messages = data.map((m) => MessageModel.fromMap(m)).toList();
        _isMessagesLoading = false;
      });
      _markMessagesAsRead();
    }
  }

  void _toggleAttachMenu() {
    setState(() => _showAttachMenu = !_showAttachMenu);
    if (_showAttachMenu)
      _attachMenuController.forward();
    else
      _attachMenuController.reverse();
  }

  void _closeAttachMenu() {
    if (_showAttachMenu) {
      setState(() => _showAttachMenu = false);
      _attachMenuController.reverse();
    }
  }

  void _sendMessage() async {
    if (_editingMessageId != null) {
      await _confirmEdit();
      return;
    }
    final content = _messageController.text.trim();
    if (content.isEmpty) return;
    _closeAttachMenu();
    final isFirst = _messages.isEmpty;
    _messageController.clear();
    _detectAmbiance(content);
    final reply = _replyMessage;
    _replyMessage = null;
    setState(() {});
    await Supabase.instance.client.from('messages').insert({
      'conversation_id': widget.conversationId,
      'sender_id': _currentUserId,
      'content': content,
      'type': 'text',
      'is_read': false,
      'reactions': {},
      if (reply != null) 'reply_to_id': reply.id,
      if (reply != null)
        'reply_preview': reply.content.length > 60
            ? reply.content.substring(0, 60) + '…'
            : reply.content,
    });
    // Mettre à jour last_message dans la conversation
    try {
      await Supabase.instance.client
          .from('conversations')
          .update({
            'last_message': content,
            'last_message_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', widget.conversationId);
    } catch (_) {}
    if (isFirst) {
      await SparksService.earn(8, 'started_conversation');
      await SparksService.updateMission('started_conversation');
      await SparksService.checkMissionBonus();
    }
    await _loadMessages();
  }

  void _showContactMenu() {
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
            padding: const EdgeInsets.fromLTRB(0, 20, 0, 32),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  Colors.white.withOpacity(0.13),
                  Colors.white.withOpacity(0.05),
                ],
              ),
              border: Border(
                top: BorderSide(color: Colors.white.withOpacity(0.2)),
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.3),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: LinearGradient(
                          colors: [
                            Color(0xFF1A1A1A),
                            Color.fromARGB(255, 129, 129, 129),
                          ],
                        ),
                      ),
                      child: Center(
                        child: Text(
                          widget.otherUserName.isNotEmpty
                              ? widget.otherUserName[0].toUpperCase()
                              : '?',
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 20,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          widget.otherUserName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 18,
                          ),
                        ),
                        Text(
                          widget.isOnline ? 'En ligne' : 'Hors ligne',
                          style: TextStyle(
                            color: widget.isOnline
                                ? const Color(0xFF34C759)
                                : Colors.white.withOpacity(0.4),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Divider(color: Colors.white.withOpacity(0.1), height: 1),

                // ── Appel vocal ──────────────────────────────
                _ContactMenuItem(
                  icon: Icons.call_rounded,
                  label: 'Appel vocal',
                  color: const Color(0xFF30D158),
                  onTap: () {
                    Navigator.pop(context);
                    _startCall(isVideo: false);
                  },
                ),
                Divider(
                  color: Colors.white.withOpacity(0.06),
                  height: 1,
                  indent: 60,
                ),

                // ── Appel vidéo ──────────────────────────────
                _ContactMenuItem(
                  icon: Icons.videocam_rounded,
                  label: 'Appel vidéo',
                  color: const Color(0xFF007AFF),
                  onTap: () {
                    Navigator.pop(context);
                    _startCall(isVideo: true);
                  },
                ),
                Divider(
                  color: Colors.white.withOpacity(0.06),
                  height: 1,
                  indent: 60,
                ),

                // ── Infos contact ────────────────────────────
                _ContactMenuItem(
                  icon: Icons.person_outline_rounded,
                  label: 'Voir le profil',
                  color: const Color(0xFFFF9F0A),
                  onTap: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      PageRouteBuilder(
                        pageBuilder: (_, animation, __) => FadeTransition(
                          opacity: animation,
                          child: UserProfileScreen(userId: widget.otherUserId),
                        ),
                        transitionDuration: const Duration(milliseconds: 250),
                      ),
                    );
                  },
                ),
                Divider(
                  color: Colors.white.withOpacity(0.06),
                  height: 1,
                  indent: 60,
                ),

                // ── Bloquer ──────────────────────────────────
                _ContactMenuItem(
                  icon: Icons.block_rounded,
                  label: 'Bloquer le contact',
                  color: const Color(0xFFFF375F),
                  isDestructive: true,
                  onTap: () {
                    Navigator.pop(context);
                    _blockUser();
                  },
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Appel (Agora - à venir) ───────────────────────────────────
  void _startCall({required bool isVideo}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '${isVideo ? '📹 Appel vidéo' : '📞 Appel vocal'} — Agora bientôt disponible',
        ),
        backgroundColor: isVideo
            ? const Color(0xFF007AFF).withOpacity(0.9)
            : const Color(0xFF30D158).withOpacity(0.9),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: const EdgeInsets.all(16),
        duration: const Duration(seconds: 3),
      ),
    );
  }

  // ── Modifier surnom ───────────────────────────────────────────
  void _showNicknameEditor() {
    final ctrl = TextEditingController();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => Padding(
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
                    'Modifier le surnom',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Visible uniquement par toi',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.4),
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: Colors.white.withOpacity(0.06),
                      border: Border.all(color: Colors.white.withOpacity(0.12)),
                    ),
                    child: TextField(
                      controller: ctrl,
                      style: const TextStyle(color: Colors.white),
                      autofocus: true,
                      decoration: InputDecoration(
                        hintText: widget.otherUserName,
                        hintStyle: TextStyle(
                          color: Colors.white.withOpacity(0.3),
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  GestureDetector(
                    onTap: () async {
                      final nickname = ctrl.text.trim();
                      if (nickname.isEmpty) {
                        Navigator.pop(context);
                        return;
                      }
                      await Supabase.instance.client
                          .from('conversations')
                          .update({'nickname': nickname})
                          .eq('id', widget.conversationId);
                      if (mounted) {
                        Navigator.pop(context);
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('Surnom "$nickname" enregistré'),
                            backgroundColor: const Color(
                              0xFF5E5CE6,
                            ).withOpacity(0.9),
                            behavior: SnackBarBehavior.floating,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                            margin: const EdgeInsets.all(16),
                          ),
                        );
                      }
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 14),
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
                        child: Text(
                          'Enregistrer',
                          style: TextStyle(
                            color: Colors.white,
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
    );
  }

  // ── Bloquer/Débloquer l'utilisateur ──────────────────────────
  Future<void> _blockUser() async {
    // Vérifier si déjà bloqué
    final existing = await Supabase.instance.client
        .from('blocked_users')
        .select('id')
        .eq('blocker_id', _currentUserId)
        .eq('blocked_id', widget.otherUserId)
        .maybeSingle();

    final alreadyBlocked = existing != null;

    if (alreadyBlocked) {
      // Débloquer
      final confirm = await showDialog<bool>(
        context: context,
        builder: (_) => BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: AlertDialog(
            backgroundColor: const Color(0xFF1C1C1E),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              'Débloquer ${widget.otherUserName}',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: Text(
              '${widget.otherUserName} pourra à nouveau vous envoyer des messages.',
              style: TextStyle(color: Colors.white.withOpacity(0.6)),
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
                  'Débloquer',
                  style: TextStyle(
                    color: Color(0xFF30D158),
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      if (confirm != true) return;
      await Supabase.instance.client
          .from('blocked_users')
          .delete()
          .eq('blocker_id', _currentUserId)
          .eq('blocked_id', widget.otherUserId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('${widget.otherUserName} a été débloqué'),
            backgroundColor: const Color(0xFF30D158).withOpacity(0.9),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            margin: const EdgeInsets.all(16),
          ),
        );
      }
    } else {
      // Bloquer
      final confirm = await showDialog<bool>(
        context: context,
        builder: (_) => BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
          child: AlertDialog(
            backgroundColor: const Color(0xFF1C1C1E),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: Text(
              'Bloquer ${widget.otherUserName}',
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
            content: Text(
              '${widget.otherUserName} ne pourra plus vous envoyer de messages.',
              style: TextStyle(color: Colors.white.withOpacity(0.6)),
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
                  'Bloquer',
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
      if (confirm != true) return;
      try {
        await Supabase.instance.client.from('blocked_users').insert({
          'blocker_id': _currentUserId,
          'blocked_id': widget.otherUserId,
        });
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('${widget.otherUserName} a été bloqué'),
              backgroundColor: const Color(0xFFFF375F).withOpacity(0.9),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              margin: const EdgeInsets.all(16),
            ),
          );
          Navigator.pop(context);
        }
      } catch (e) {
        if (mounted) _showError('Erreur : $e');
      }
    }
  }

  Future<void> _onMicPressStart() async {
    if (kIsWeb) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('🎤 Notes vocales disponibles sur mobile'),
          backgroundColor: const Color(0xFF5E5CE6).withOpacity(0.9),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          margin: const EdgeInsets.all(16),
          duration: const Duration(seconds: 2),
        ),
      );
      return;
    }
    final hasPermission = await _audioRecorder.hasPermission();
    if (!hasPermission) return;

    final dir = await Directory.systemTemp.createTemp('audio');
    _recordingPath =
        '${dir.path}/voice_${DateTime.now().millisecondsSinceEpoch}.m4a';

    await _audioRecorder.start(
      const RecordConfig(encoder: AudioEncoder.aacLc, bitRate: 128000),
      path: _recordingPath!,
    );

    _recordingDuration = Duration.zero;
    _recordingTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted)
        setState(() => _recordingDuration += const Duration(seconds: 1));
    });

    setState(() => _isRecording = true);
    _micPulseController.repeat(reverse: true);
    HapticFeedback.mediumImpact();
  }

  Future<void> _onMicPressEnd() async {
    _recordingTimer?.cancel();
    _micPulseController.stop();
    _micPulseController.reset();

    if (!_isRecording) return;
    setState(() => _isRecording = false);
    HapticFeedback.lightImpact();

    if (kIsWeb) return;

    try {
      await _audioRecorder.stop();

      if (_recordingPath == null || _recordingDuration.inSeconds < 1) {
        setState(() => _recordingPath = null);
        return;
      }

      final file = File(_recordingPath!);
      final bytes = await file.readAsBytes();
      final fileName =
          'voice_${_currentUserId}_${DateTime.now().millisecondsSinceEpoch}.m4a';

      await Supabase.instance.client.storage
          .from('posts')
          .uploadBinary(
            fileName,
            bytes,
            fileOptions: const FileOptions(contentType: 'audio/m4a'),
          );

      final url = Supabase.instance.client.storage
          .from('posts')
          .getPublicUrl(fileName);

      await Supabase.instance.client.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': _currentUserId,
        'content': '🎤 Note vocale (${_recordingDuration.inSeconds}s)',
        'type': 'voice',
        'media_url': url,
        'is_read': false,
        'reactions': {},
      });

      await _loadMessages();
      setState(() => _recordingPath = null);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur enregistrement : $e'),
            backgroundColor: Colors.red.withOpacity(0.9),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            margin: const EdgeInsets.all(16),
          ),
        );
      }
    }
  }

  void _showMessageMenu(MessageModel message) {
    final isMe = message.senderId == _currentUserId;
    final isSticker = message.type == 'sticker';
    final isSystem = message.type == 'system';
    if (isSystem) return;
    HapticFeedback.mediumImpact();

    final emojis = ['❤️', '😂', '👍', '😮', '😢', '🔥'];
    final accent = _activeAmbiance.accentColor;

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
            decoration: BoxDecoration(
              color: const Color.fromARGB(235, 16, 16, 24),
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
                // Handle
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

                // ── Réactions ────────────────────────────────
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 12,
                    horizontal: 8,
                  ),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    color: Colors.white.withOpacity(0.06),
                    border: Border.all(color: Colors.white.withOpacity(0.08)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                    children: emojis
                        .map(
                          (emoji) => GestureDetector(
                            onTap: () {
                              _chatService.addReaction(
                                message.id,
                                _currentUserId,
                                emoji,
                              );
                              Navigator.pop(context);
                            },
                            child: Text(
                              emoji,
                              style: const TextStyle(fontSize: 32),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
                const SizedBox(height: 12),

                // ── Actions ──────────────────────────────────
                ClipRRect(
                  borderRadius: BorderRadius.circular(18),
                  child: Column(
                    children: [
                      // Enregistrer sticker (message d'un autre + type sticker)
                      if (isSticker && !isMe)
                        _MenuAction(
                          icon: Icons.sticky_note_2_rounded,
                          label: 'Enregistrer ce sticker',
                          color: const Color(0xFFFF9F0A),
                          onTap: () {
                            Navigator.pop(context);
                            _saveSticker(message.content);
                          },
                          isLast: false,
                        ),
                      // Modifier (seulement ses propres messages texte)
                      if (isMe && !isSticker)
                        _MenuAction(
                          icon: Icons.edit_rounded,
                          label: 'Modifier',
                          color: accent,
                          onTap: () {
                            Navigator.pop(context);
                            _startEdit(message);
                          },
                          isLast: false,
                        ),
                      // Copier
                      if (!isSticker)
                        _MenuAction(
                          icon: Icons.copy_rounded,
                          label: 'Copier',
                          color: const Color(0xFF30D158),
                          onTap: () {
                            Navigator.pop(context);
                            Clipboard.setData(
                              ClipboardData(text: message.content),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: const Text('Message copié'),
                                backgroundColor: const Color(
                                  0xFF30D158,
                                ).withOpacity(0.9),
                                behavior: SnackBarBehavior.floating,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                margin: const EdgeInsets.all(16),
                                duration: const Duration(seconds: 2),
                              ),
                            );
                          },
                          isLast: false,
                        ),
                      // Transférer
                      _MenuAction(
                        icon: Icons.forward_rounded,
                        label: 'Transférer',
                        color: const Color.fromARGB(255, 107, 151, 227),
                        onTap: () {
                          Navigator.pop(context);
                          _forwardMessage(message);
                        },
                        isLast: false,
                      ),
                      // Supprimer pour tout le monde (seulement ses propres messages)
                      if (isMe)
                        _MenuAction(
                          icon: Icons.delete_outline_rounded,
                          label: 'Supprimer pour tout le monde',
                          color: const Color(0xFFFF375F),
                          onTap: () {
                            Navigator.pop(context);
                            _deleteMessage(message);
                          },
                          isLast: true,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Transférer un message ───────────────────────────────────
  Future<void> _forwardMessage(MessageModel message) async {
    try {
      // Récupérer les conversations existantes
      final convos = await Supabase.instance.client
          .from('conversations')
          .select('id, participants, nickname')
          .eq('is_group', false);

      // Filtrer pour ne garder que les conversations de l'utilisateur
      final filteredConvos = convos.where((c) {
        final rawParts = c['participants'];
        List<String> parts = [];
        if (rawParts is List) {
          parts = rawParts.map((e) => e.toString()).toList();
        } else if (rawParts is String) {
          final decoded = rawParts
              .replaceAll('[', '')
              .replaceAll(']', '')
              .replaceAll('"', '');
          parts = decoded
              .split(',')
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toList();
        }
        return parts.any(
          (p) => p == _currentUserId || p.contains(_currentUserId),
        );
      }).toList();

      if (!mounted) return;

      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) => ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
            child: Container(
              height: MediaQuery.of(context).size.height * 0.6,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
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
                  const Text(
                    'Transférer à...',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: ListView.separated(
                      itemCount: filteredConvos.length,
                      separatorBuilder: (_, __) => Divider(
                        color: Colors.white.withOpacity(0.06),
                        height: 1,
                      ),
                      itemBuilder: (_, i) {
                        final convo = filteredConvos[i];
                        final rawP = convo['participants'];
                        List<String> parts;
                        if (rawP is List) {
                          parts = rawP.map((e) => e.toString()).toList();
                        } else if (rawP is String) {
                          parts = rawP
                              .replaceAll('[', '')
                              .replaceAll(']', '')
                              .replaceAll('"', '')
                              .split(',')
                              .map((e) => e.trim())
                              .where((e) => e.isNotEmpty)
                              .toList();
                        } else {
                          parts = [];
                        }
                        final otherId = parts.firstWhere(
                          (p) => p != _currentUserId,
                          orElse: () => '',
                        );
                        final nickname = convo['nickname']?.toString() ?? '';
                        return FutureBuilder(
                          future: otherId.isNotEmpty
                              ? Supabase.instance.client
                                    .from('profiles')
                                    .select('name, photo_url')
                                    .eq('id', otherId)
                                    .single()
                              : Future.value(null),
                          builder: (_, snap) {
                            final profile = snap.data as Map<String, dynamic>?;
                            final name = nickname.isNotEmpty
                                ? nickname
                                : (profile?['name'] ?? 'Utilisateur');
                            final photo = profile?['photo_url'];
                            return ListTile(
                              leading: Container(
                                width: 44,
                                height: 44,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  gradient: LinearGradient(
                                    colors: [
                                      Color.fromARGB(255, 0, 0, 2),
                                      Color.fromARGB(255, 107, 151, 227),
                                    ],
                                  ),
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
                                          ),
                                        ),
                                      ),
                              ),
                              title: Text(
                                name,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              onTap: () async {
                                Navigator.pop(context);
                                await Supabase.instance.client
                                    .from('messages')
                                    .insert({
                                      'conversation_id': convo['id'],
                                      'sender_id': _currentUserId,
                                      'content': message.content,
                                      'type': message.type,
                                      'media_url': message.mediaUrl,
                                      'is_read': false,
                                      'reactions': {},
                                    });
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(
                                        'Message transféré à $name',
                                      ),
                                      backgroundColor: const Color.fromARGB(
                                        255,
                                        107,
                                        151,
                                        227,
                                      ).withOpacity(0.9),
                                      behavior: SnackBarBehavior.floating,
                                      shape: RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      margin: const EdgeInsets.all(16),
                                      duration: const Duration(seconds: 2),
                                    ),
                                  );
                                }
                              },
                            );
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) _showError('Erreur : $e');
    }
  }

  // ── Modifier un message ──────────────────────────────────────
  void _startEdit(MessageModel message) {
    _editingMessageId = message.id;
    _messageController.text = message.content;
    _messageController.selection = TextSelection.fromPosition(
      TextPosition(offset: message.content.length),
    );
    setState(() {});
  }

  void _startReply(MessageModel message) {
    setState(() {
      _replyMessage = message;
      _editingMessageId = null;
    });
    HapticFeedback.lightImpact();
  }

  void _cancelReply() => setState(() => _replyMessage = null);

  void _cancelEdit() {
    _editingMessageId = null;
    _messageController.clear();
    setState(() {});
  }

  Future<void> _confirmEdit() async {
    final content = _messageController.text.trim();
    if (content.isEmpty || _editingMessageId == null) return;
    _messageController.clear();
    final id = _editingMessageId!;
    _editingMessageId = null;
    setState(() {});
    await Supabase.instance.client
        .from('messages')
        .update({'content': content, 'is_edited': true})
        .eq('id', id);
    await _loadMessages();
  }

  // ── Supprimer un message ─────────────────────────────────────
  Future<void> _deleteMessage(MessageModel message) async {
    await Supabase.instance.client
        .from('messages')
        .update({'is_deleted': true, 'content': ''})
        .eq('id', message.id);
    await _loadMessages();
  }

  // ── Enregistrer un sticker reçu ──────────────────────────────
  Future<void> _saveSticker(String url) async {
    try {
      final userId = Supabase.instance.client.auth.currentUser!.id;
      final fileName = '$userId/${DateTime.now().millisecondsSinceEpoch}.jpg';
      final httpResponse = await _fetchBytes(url);
      if (httpResponse == null) throw Exception('Téléchargement échoué');
      await Supabase.instance.client.storage
          .from('stickers')
          .uploadBinary(
            fileName,
            httpResponse,
            fileOptions: const FileOptions(contentType: 'image/jpeg'),
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('✅ Sticker enregistré dans tes stickers'),
            backgroundColor: const Color(0xFF30D158).withOpacity(0.9),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            margin: const EdgeInsets.all(16),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur : $e'),
            backgroundColor: const Color(0xFFFF375F),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }
  }

  Future<Uint8List?> _fetchBytes(String url) async {
    try {
      final response = await http.get(Uri.parse(url));
      if (response.statusCode == 200) return response.bodyBytes;
      return null;
    } catch (_) {
      return null;
    }
  }

  List<Map<String, dynamic>> get _attachOptions => [
    {
      'icon': Icons.photo_library_rounded,
      'label': 'Photo',
      'color': const Color(0xFF5E5CE6),
      'onTap': () {
        _closeAttachMenu();
        _pickMediaFromGallery();
      },
    },
    {
      'icon': Icons.camera_alt_rounded,
      'label': 'Appareil photo',
      'color': const Color(0xFF30D158),
      'onTap': () {
        _closeAttachMenu();
        _pickMediaFromCamera();
      },
    },
    {
      'icon': Icons.insert_drive_file_rounded,
      'label': 'Document',
      'color': const Color(0xFFFF9F0A),
      'onTap': () {
        _closeAttachMenu();
        _pickDocument();
      },
    },
    {
      'icon': Icons.location_on_rounded,
      'label': 'Localisation',
      'color': const Color(0xFFFF375F),
      'onTap': () {
        _closeAttachMenu();
        _sendLocation();
      },
    },
    {
      'icon': Icons.person_rounded,
      'label': 'Contact',
      'color': const Color(0xFF007AFF),
      'onTap': () {
        _closeAttachMenu();
        _showContactPicker();
      },
    },
    {
      'icon': Icons.bolt_rounded,
      'label': 'Envoyer des Sparks',
      'color': const Color(0xFFFFD60A),
      'onTap': () {
        _closeAttachMenu();
        _showSparksTransferDialog();
      },
    },
  ];

  // ── Galerie photo/vidéo ───────────────────────────────────────
  Future<void> _pickMediaFromGallery() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.media,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      await _uploadAndSendMedia(
        file.bytes!,
        file.name,
        file.extension ?? 'jpg',
      );
    } catch (e) {
      if (mounted) _showError('Erreur galerie : $e');
    }
  }

  // ── Caméra ────────────────────────────────────────────────────
  Future<void> _pickMediaFromCamera() async {
    try {
      if (kIsWeb) {
        final result = await FilePicker.platform.pickFiles(
          type: FileType.media,
          withData: true,
        );
        if (result == null || result.files.isEmpty) return;
        final file = result.files.first;
        await _uploadAndSendMedia(
          file.bytes!,
          file.name,
          file.extension ?? 'jpg',
        );
        return;
      }
      final picker = ImagePicker();
      final action = await showDialog<String>(
        context: context,
        builder: (_) => AlertDialog(
          backgroundColor: const Color(0xFF1C1C1E),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Caméra',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, 'photo'),
              child: const Text('Photo'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'video'),
              child: const Text('Vidéo'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, null),
              child: Text(
                'Annuler',
                style: TextStyle(color: Colors.white.withOpacity(0.4)),
              ),
            ),
          ],
        ),
      );
      if (action == null) return;
      if (action == 'photo') {
        final xfile = await picker.pickImage(
          source: ImageSource.camera,
          imageQuality: 85,
        );
        if (xfile == null) return;
        final bytes = await xfile.readAsBytes();
        await _uploadAndSendMedia(bytes, xfile.name, 'jpg');
      } else {
        final xfile = await picker.pickVideo(source: ImageSource.camera);
        if (xfile == null) return;
        final bytes = await xfile.readAsBytes();
        await _uploadAndSendMedia(bytes, xfile.name, 'mp4');
      }
    } catch (e) {
      if (mounted) _showError('Erreur caméra : $e');
    }
  }

  // ── Upload et envoi média ─────────────────────────────────────
  Future<void> _uploadAndSendMedia(
    Uint8List bytes,
    String name,
    String ext,
  ) async {
    try {
      final isVideo = ['mp4', 'mov', 'avi', 'mkv'].contains(ext.toLowerCase());
      final bucket = isVideo ? 'videos' : 'posts';
      final fileName =
          '${_currentUserId}_${DateTime.now().millisecondsSinceEpoch}.$ext';
      final mime = isVideo ? 'video/$ext' : 'image/$ext';

      await Supabase.instance.client.storage
          .from(bucket)
          .uploadBinary(
            fileName,
            bytes,
            fileOptions: FileOptions(contentType: mime),
          );
      final url = Supabase.instance.client.storage
          .from(bucket)
          .getPublicUrl(fileName);

      await Supabase.instance.client.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': _currentUserId,
        'content': isVideo ? '🎥 Vidéo' : '📷 Photo',
        'type': isVideo ? 'video' : 'image',
        'media_url': url,
        'is_read': false,
        'reactions': {},
      });
      await _loadMessages();
    } catch (e) {
      if (mounted) _showError('Erreur upload : $e');
    }
  }

  // ── Document ──────────────────────────────────────────────────
  Future<void> _pickDocument() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.any,
        withData: true,
      );
      if (result == null || result.files.isEmpty) return;
      final file = result.files.first;
      final bytes = file.bytes!;
      final ext = file.extension ?? 'bin';
      final fileName =
          '${_currentUserId}_${DateTime.now().millisecondsSinceEpoch}_${file.name}';
      final sizeMb = (bytes.length / (1024 * 1024)).toStringAsFixed(1);

      await Supabase.instance.client.storage
          .from('posts')
          .uploadBinary(
            fileName,
            bytes,
            fileOptions: const FileOptions(
              contentType: 'application/octet-stream',
            ),
          );
      final url = Supabase.instance.client.storage
          .from('posts')
          .getPublicUrl(fileName);

      await Supabase.instance.client.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': _currentUserId,
        'content': '📄 ${file.name}',
        'type': 'file',
        'media_url': url,
        'file_name': file.name,
        'file_size': bytes.length,
        'is_read': false,
        'reactions': {},
      });
      await _loadMessages();
    } catch (e) {
      if (mounted) _showError('Erreur document : $e');
    }
  }

  // ── Localisation ──────────────────────────────────────────────
  Future<void> _sendLocation() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
        if (permission == LocationPermission.denied) {
          if (mounted) _showError('Permission de localisation refusée');
          return;
        }
      }
      if (permission == LocationPermission.deniedForever) {
        if (mounted) _showError('Localisation désactivée dans les paramètres');
        return;
      }

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('📍 Récupération de la position...'),
            backgroundColor: Colors.white.withOpacity(0.1),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            margin: const EdgeInsets.all(16),
            duration: const Duration(seconds: 2),
          ),
        );
      }

      final position = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );

      await Supabase.instance.client.from('messages').insert({
        'conversation_id': widget.conversationId,
        'sender_id': _currentUserId,
        'content': '📍 Position partagée',
        'type': 'location',
        'latitude': position.latitude,
        'longitude': position.longitude,
        'is_read': false,
        'reactions': {},
      });
      await _loadMessages();
    } catch (e) {
      if (mounted) _showError('Erreur localisation : $e');
    }
  }

  // ── Contact picker ────────────────────────────────────────────
  Future<void> _showContactPicker() async {
    try {
      // Récupérer les conversations existantes
      final allConvosContact = await Supabase.instance.client
          .from('conversations')
          .select('participants')
          .eq('is_group', false);

      final userIds = <String>{};
      for (final c in allConvosContact) {
        final raw = c['participants'];
        List<String> parts;
        if (raw is List) {
          parts = raw.map((e) => e.toString()).toList();
        } else if (raw is String) {
          parts = raw
              .replaceAll('[', '')
              .replaceAll(']', '')
              .replaceAll('"', '')
              .split(',')
              .map((e) => e.trim())
              .toList();
        } else {
          parts = [];
        }
        if (!parts.contains(_currentUserId)) continue;
        for (final p in parts) {
          if (p != _currentUserId) userIds.add(p);
        }
      }
      if (userIds.isEmpty) {
        if (mounted) _showError('Aucun contact trouvé');
        return;
      }

      final profiles = await Supabase.instance.client
          .from('profiles')
          .select('id, name, photo_url')
          .inFilter('id', userIds.toList());

      if (!mounted) return;

      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.transparent,
        isScrollControlled: true,
        builder: (_) => ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
            child: Container(
              height: MediaQuery.of(context).size.height * 0.6,
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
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
                  const Text(
                    'Partager un contact',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Expanded(
                    child: ListView.separated(
                      itemCount: profiles.length,
                      separatorBuilder: (_, __) => Divider(
                        color: Colors.white.withOpacity(0.06),
                        height: 1,
                      ),
                      itemBuilder: (_, i) {
                        final profile = profiles[i];
                        return ListTile(
                          leading: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              gradient: const LinearGradient(
                                colors: [
                                  Color.fromARGB(255, 0, 0, 2),
                                  Color.fromARGB(255, 107, 151, 227),
                                ],
                              ),
                            ),
                            child: profile['photo_url'] != null
                                ? ClipOval(
                                    child: Image.network(
                                      profile['photo_url'],
                                      fit: BoxFit.cover,
                                    ),
                                  )
                                : Center(
                                    child: Text(
                                      (profile['name'] ?? '?')[0].toUpperCase(),
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                          ),
                          title: Text(
                            profile['name'] ?? '',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          onTap: () async {
                            Navigator.pop(context);
                            await Supabase.instance.client
                                .from('messages')
                                .insert({
                                  'conversation_id': widget.conversationId,
                                  'sender_id': _currentUserId,
                                  'content': '👤 ${profile['name']}',
                                  'type': 'contact',
                                  'shared_user_id': profile['id'],
                                  'shared_user_name': profile['name'],
                                  'shared_user_photo':
                                      profile['photo_url'] ?? '',
                                  'is_read': false,
                                  'reactions': {},
                                });
                            await _loadMessages();
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) _showError('Erreur contacts : $e');
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: Colors.red.withOpacity(0.85),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        margin: const EdgeInsets.all(16),
      ),
    );
  }

  // ── Stickers ─────────────────────────────────────────────────
  void _showStickerPicker() {
    HapticFeedback.lightImpact();
    _closeAttachMenu();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => _StickerPicker(
        ambiance: _activeAmbiance,
        onStickerSelected: (sticker) {
          Navigator.pop(context);
          _sendSticker(sticker);
        },
      ),
    );
  }

  void _sendSticker(String sticker) async {
    await Supabase.instance.client.from('messages').insert({
      'conversation_id': widget.conversationId,
      'sender_id': _currentUserId,
      'content': sticker,
      'type': 'sticker',
      'is_read': false,
      'reactions': {},
    });
    await _loadMessages();
  }

  // ── Transfert Sparks ─────────────────────────────────────────
  void _showSparksTransferDialog() {
    showSparksTransferDialog(
      context: context,
      supabase: Supabase.instance.client,
      currentUserId: _currentUserId,
      targetUserId: widget.otherUserId,
      targetName: widget.otherUserName,
      onSuccess: (amount) async {
        // Message système dans le chat
        await Supabase.instance.client.from('messages').insert({
          'conversation_id': widget.conversationId,
          'sender_id': _currentUserId,
          'content': '⚡ $amount Sparks envoyés à ${widget.otherUserName}',
          'type': 'system',
          'is_read': false,
          'reactions': {},
        });
        await _loadMessages();
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final bool hasText = _messageController.text.isNotEmpty;
    final ambiance = _activeAmbiance;
    return GestureDetector(
      onTap: _closeAttachMenu,
      child: Scaffold(
        body: AnimatedContainer(
          duration: const Duration(milliseconds: 800),
          curve: Curves.easeInOut,
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: ambiance.backgroundColors,
            ),
          ),
          child: Stack(
            children: [
              // Orbe d'ambiance animé
              Positioned(
                top: -80,
                right: -60,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 800),
                  width: 280,
                  height: 280,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        ambiance.accentColor.withOpacity(0.18),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              Positioned(
                bottom: 120,
                left: -60,
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 800),
                  width: 200,
                  height: 200,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [
                        ambiance.accentColor.withOpacity(0.10),
                        Colors.transparent,
                      ],
                    ),
                  ),
                ),
              ),
              Column(
                children: [
                  SafeArea(
                    bottom: false,
                    child: ClipRect(
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 800),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: ambiance.accentColor.withOpacity(0.08),
                            border: Border(
                              bottom: BorderSide(
                                color: ambiance.accentColor.withOpacity(0.2),
                              ),
                            ),
                          ),
                          child: Row(
                            children: [
                              GestureDetector(
                                onTap: () => Navigator.pop(context),
                                child: Icon(
                                  Icons.arrow_back_ios_new_rounded,
                                  color: Colors.white.withOpacity(0.9),
                                  size: 20,
                                ),
                              ),
                              Expanded(
                                child: GestureDetector(
                                  onTap: _showContactMenu,
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.center,
                                    children: [
                                      Stack(
                                        alignment: Alignment.center,
                                        children: [
                                          Container(
                                            width: 40,
                                            height: 40,
                                            decoration: BoxDecoration(
                                              shape: BoxShape.circle,
                                              gradient: LinearGradient(
                                                colors: [
                                                  ambiance.accentColor
                                                      .withOpacity(0.3),
                                                  ambiance.accentColor
                                                      .withOpacity(0.1),
                                                ],
                                              ),
                                            ),
                                            child: Center(
                                              child: Text(
                                                widget.otherUserName.isNotEmpty
                                                    ? widget.otherUserName[0]
                                                          .toUpperCase()
                                                    : '?',
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontWeight: FontWeight.w700,
                                                  fontSize: 16,
                                                ),
                                              ),
                                            ),
                                          ),
                                          if (widget.isOnline)
                                            Positioned(
                                              right: 0,
                                              bottom: 0,
                                              child: Container(
                                                width: 12,
                                                height: 12,
                                                decoration: BoxDecoration(
                                                  color: const Color(
                                                    0xFF34C759,
                                                  ),
                                                  shape: BoxShape.circle,
                                                  border: Border.all(
                                                    color: Colors.black,
                                                    width: 2,
                                                  ),
                                                ),
                                              ),
                                            ),
                                        ],
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        widget.otherUserName,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.w600,
                                          fontSize: 15,
                                        ),
                                      ),
                                      Row(
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(
                                            widget.isOnline
                                                ? 'En ligne'
                                                : 'Hors ligne',
                                            style: TextStyle(
                                              color: widget.isOnline
                                                  ? const Color(0xFF34C759)
                                                  : Colors.white.withOpacity(
                                                      0.4,
                                                    ),
                                              fontSize: 11,
                                            ),
                                          ),
                                          const SizedBox(width: 3),
                                          Icon(
                                            Icons.keyboard_arrow_down_rounded,
                                            color: Colors.white.withOpacity(
                                              0.45,
                                            ),
                                            size: 16,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              // Bouton ambiance
                              GestureDetector(
                                onTap: _showAmbiancePicker,
                                child: Container(
                                  padding: const EdgeInsets.all(8),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(10),
                                    color: ambiance.accentColor.withOpacity(
                                      0.15,
                                    ),
                                    border: Border.all(
                                      color: ambiance.accentColor.withOpacity(
                                        0.3,
                                      ),
                                    ),
                                  ),
                                  child: Text(
                                    ambiance.emoji,
                                    style: const TextStyle(fontSize: 16),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),

                  Expanded(
                    child: _isMessagesLoading
                        ? _buildChatSkeleton()
                        : _messages.isEmpty
                        ? Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Text(
                                  '👋',
                                  style: TextStyle(fontSize: 48),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'Dis bonjour à ${widget.otherUserName} !',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.7),
                                    fontSize: 16,
                                  ),
                                ),
                              ],
                            ),
                          )
                        : GestureDetector(
                            onHorizontalDragStart: (_) =>
                                setState(() => _showTimes = true),
                            onHorizontalDragEnd: (_) =>
                                setState(() => _showTimes = false),
                            onHorizontalDragCancel: () =>
                                setState(() => _showTimes = false),
                            child: ListView.builder(
                              controller: _scrollController,
                              reverse: false,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                              itemCount: _messages.length,
                              itemBuilder: (context, index) {
                                final message = _messages[index];
                                final isMe = message.senderId == _currentUserId;
                                final showTime =
                                    index == _messages.length - 1 ||
                                    _messages[index + 1].createdAt
                                            .difference(message.createdAt)
                                            .inMinutes >
                                        5;
                                return _MessageBubble(
                                  message: message,
                                  isMe: isMe,
                                  showTime: showTime,
                                  showTimeInline: _showTimes,
                                  onLongPress: () => _showMessageMenu(message),
                                  onSaveSticker:
                                      (!isMe && message.type == 'sticker')
                                      ? () => _saveSticker(message.content)
                                      : null,
                                  onReply: () => _startReply(message),
                                );
                              },
                            ),
                          ),
                  ),

                  // ── Bannière mode réponse ─────────────────
                  if (_replyMessage != null)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.fromLTRB(16, 8, 12, 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF5E5CE6).withOpacity(0.12),
                        border: Border(
                          left: BorderSide(
                            color: const Color(0xFF5E5CE6),
                            width: 3,
                          ),
                        ),
                      ),
                      child: Row(
                        children: [
                          const Icon(
                            Icons.reply_rounded,
                            color: Color(0xFF5E5CE6),
                            size: 16,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _replyMessage!.isDeleted
                                  ? 'Message supprimé'
                                  : _replyMessage!.type == 'sticker'
                                  ? '🖼️ Sticker'
                                  : _replyMessage!.content.length > 60
                                  ? _replyMessage!.content.substring(0, 60) +
                                        '…'
                                  : _replyMessage!.content,
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.7),
                                fontSize: 12,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          GestureDetector(
                            onTap: _cancelReply,
                            child: Icon(
                              Icons.close_rounded,
                              color: Colors.white.withOpacity(0.4),
                              size: 18,
                            ),
                          ),
                        ],
                      ),
                    ),

                  // ── Bannière mode édition ─────────────────
                  if (_editingMessageId != null)
                    AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      color: ambiance.accentColor.withOpacity(0.12),
                      child: Row(
                        children: [
                          Icon(
                            Icons.edit_rounded,
                            color: ambiance.accentColor,
                            size: 14,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Modification en cours...',
                              style: TextStyle(
                                color: ambiance.accentColor,
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          GestureDetector(
                            onTap: _cancelEdit,
                            child: Icon(
                              Icons.close_rounded,
                              color: Colors.white.withOpacity(0.5),
                              size: 18,
                            ),
                          ),
                        ],
                      ),
                    ),

                  ClipRect(
                    child: BackdropFilter(
                      filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 800),
                        color: ambiance.accentColor.withOpacity(0.04),
                        child: Padding(
                          padding: EdgeInsets.only(
                            left: 12,
                            right: 12,
                            top: 8,
                            bottom: MediaQuery.of(context).padding.bottom + 12,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              GestureDetector(
                                onTap: _toggleAttachMenu,
                                child: AnimatedContainer(
                                  duration: const Duration(milliseconds: 280),
                                  curve: Curves.easeInOut,
                                  width: 36,
                                  height: 36,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _showAttachMenu
                                        ? Colors.white.withOpacity(0.25)
                                        : Colors.white.withOpacity(0.15),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.3),
                                    ),
                                  ),
                                  child: AnimatedRotation(
                                    turns: _showAttachMenu ? 0.125 : 0,
                                    duration: const Duration(milliseconds: 280),
                                    curve: Curves.easeInOut,
                                    child: const Icon(
                                      Icons.add_rounded,
                                      color: Colors.white,
                                      size: 20,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: SizedBox(
                                  height: 40,
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(80),
                                      color: Colors.white.withOpacity(0.10),
                                      border: Border.all(
                                        color: Colors.white.withOpacity(0.2),
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Colors.black.withOpacity(0.3),
                                          blurRadius: 20,
                                          offset: const Offset(0, 8),
                                        ),
                                      ],
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(80),
                                      child: BackdropFilter(
                                        filter: ImageFilter.blur(
                                          sigmaX: 20,
                                          sigmaY: 20,
                                        ),
                                        child: Row(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.center,
                                          children: [
                                            Expanded(
                                              child: TextField(
                                                controller: _messageController,
                                                style: const TextStyle(
                                                  color: Colors.white,
                                                  fontSize: 14,
                                                ),
                                                maxLines: 1,
                                                onTap: _closeAttachMenu,
                                                decoration: InputDecoration(
                                                  hintText: _isRecording
                                                      ? '🎤 Enregistrement...'
                                                      : 'Message...',
                                                  hintStyle: TextStyle(
                                                    color: _isRecording
                                                        ? const Color(
                                                            0xFF30D158,
                                                          ).withOpacity(0.8)
                                                        : Colors.white
                                                              .withOpacity(
                                                                0.35,
                                                              ),
                                                    fontSize: 14,
                                                  ),
                                                  border: InputBorder.none,
                                                  isDense: true,
                                                  contentPadding:
                                                      const EdgeInsets.symmetric(
                                                        vertical: 0,
                                                        horizontal: 14,
                                                      ),
                                                ),
                                                onSubmitted: (_) =>
                                                    _sendMessage(),
                                              ),
                                            ),
                                            if (!hasText)
                                              Padding(
                                                padding: const EdgeInsets.only(
                                                  right: 4,
                                                ),
                                                child: Row(
                                                  mainAxisSize:
                                                      MainAxisSize.min,
                                                  children: [
                                                    // Bouton sticker
                                                    GestureDetector(
                                                      onTap: _showStickerPicker,
                                                      child: Padding(
                                                        padding:
                                                            const EdgeInsets.symmetric(
                                                              horizontal: 4,
                                                            ),
                                                        child: Icon(
                                                          Icons
                                                              .sticky_note_2_rounded,
                                                          color: _activeAmbiance
                                                              .accentColor
                                                              .withOpacity(0.7),
                                                          size: 20,
                                                        ),
                                                      ),
                                                    ),
                                                    // Bouton micro
                                                    GestureDetector(
                                                      onLongPressStart: (_) =>
                                                          _onMicPressStart(),
                                                      onLongPressEnd: (_) =>
                                                          _onMicPressEnd(),
                                                      child: AnimatedBuilder(
                                                        animation:
                                                            _micPulseAnimation,
                                                        builder: (context, child) {
                                                          final scale =
                                                              _isRecording
                                                              ? _micPulseAnimation
                                                                    .value
                                                              : 1.0;
                                                          return Transform.scale(
                                                            scale: scale,
                                                            child: AnimatedContainer(
                                                              duration:
                                                                  const Duration(
                                                                    milliseconds:
                                                                        200,
                                                                  ),
                                                              width: 28,
                                                              height: 28,
                                                              decoration: BoxDecoration(
                                                                shape: BoxShape
                                                                    .circle,
                                                                color:
                                                                    _isRecording
                                                                    ? const Color(
                                                                        0xFF30D158,
                                                                      ).withOpacity(
                                                                        0.25,
                                                                      )
                                                                    : Colors
                                                                          .transparent,
                                                              ),
                                                              child: Icon(
                                                                _isRecording
                                                                    ? Icons
                                                                          .mic_rounded
                                                                    : Icons
                                                                          .mic_none_rounded,
                                                                color:
                                                                    _isRecording
                                                                    ? const Color(
                                                                        0xFF30D158,
                                                                      )
                                                                    : Colors
                                                                          .white
                                                                          .withOpacity(
                                                                            0.45,
                                                                          ),
                                                                size: 18,
                                                              ),
                                                            ),
                                                          );
                                                        },
                                                      ),
                                                    ),
                                                    const SizedBox(width: 6),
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
                              const SizedBox(width: 8),
                              Container(
                                width: 36,
                                height: 36,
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
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withOpacity(0.5),
                                      blurRadius: 16,
                                      offset: const Offset(0, 6),
                                    ),
                                  ],
                                ),
                                child: GestureDetector(
                                  onTap: _sendMessage,
                                  child: const Icon(
                                    Icons.arrow_upward_rounded,
                                    color: Colors.white,
                                    size: 20,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              if (_isRecording)
                Positioned(
                  bottom: MediaQuery.of(context).padding.bottom + 80,
                  left: 0,
                  right: 0,
                  child: Center(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(20),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 24,
                            vertical: 14,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.5),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: const Color(0xFF30D158).withOpacity(0.4),
                            ),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.mic_rounded,
                                color: Color(0xFF30D158),
                                size: 18,
                              ),
                              SizedBox(width: 8),
                              Text(
                                'Maintenir pour enregistrer • Relâcher pour envoyer',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),

              if (_showAttachMenu)
                Positioned(
                  bottom: MediaQuery.of(context).padding.bottom + 80,
                  left: 12,
                  child: ScaleTransition(
                    scale: _attachMenuAnimation,
                    alignment: Alignment.bottomLeft,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(24),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
                        child: Container(
                          width: 230,
                          decoration: BoxDecoration(
                            color: Colors.black.withOpacity(0.45),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(
                              color: Colors.white.withOpacity(0.15),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: _attachOptions.asMap().entries.map((
                              entry,
                            ) {
                              final i = entry.key;
                              final option = entry.value;
                              final isLast = i == _attachOptions.length - 1;
                              return GestureDetector(
                                onTap: () {
                                  final cb = option['onTap'] as VoidCallback?;
                                  if (cb != null) {
                                    cb();
                                  } else {
                                    _closeAttachMenu();
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          '${option['label']} — bientôt disponible',
                                        ),
                                        backgroundColor:
                                            (option['color'] as Color)
                                                .withOpacity(0.9),
                                        behavior: SnackBarBehavior.floating,
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            16,
                                          ),
                                        ),
                                        margin: const EdgeInsets.all(16),
                                        duration: const Duration(seconds: 2),
                                      ),
                                    );
                                  }
                                },
                                child: Container(
                                  decoration: BoxDecoration(
                                    border: isLast
                                        ? null
                                        : Border(
                                            bottom: BorderSide(
                                              color: Colors.white.withOpacity(
                                                0.08,
                                              ),
                                            ),
                                          ),
                                  ),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 18,
                                    vertical: 14,
                                  ),
                                  child: Row(
                                    children: [
                                      Container(
                                        width: 36,
                                        height: 36,
                                        decoration: BoxDecoration(
                                          color: (option['color'] as Color)
                                              .withOpacity(0.2),
                                          borderRadius: BorderRadius.circular(
                                            10,
                                          ),
                                        ),
                                        child: Icon(
                                          option['icon'] as IconData,
                                          color: option['color'] as Color,
                                          size: 20,
                                        ),
                                      ),
                                      const SizedBox(width: 14),
                                      Text(
                                        option['label'] as String,
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 15,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildChatSkeleton() {
    return ListView.builder(
      reverse: false,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      itemCount: 8,
      itemBuilder: (_, i) {
        final isMe = i % 3 == 0;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Row(
            mainAxisAlignment: isMe
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            children: [
              if (!isMe) ...[
                const _SkeletonCircle(size: 32),
                const SizedBox(width: 8),
              ],
              Shimmer.fromColors(
                baseColor: Colors.white.withOpacity(0.08),
                highlightColor: Colors.white.withOpacity(0.18),
                child: Container(
                  width: [120.0, 180.0, 140.0, 200.0, 100.0][i % 5],
                  height: 40,
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.1),
                    borderRadius: BorderRadius.only(
                      topLeft: const Radius.circular(18),
                      topRight: const Radius.circular(18),
                      bottomLeft: Radius.circular(isMe ? 18 : 4),
                      bottomRight: Radius.circular(isMe ? 4 : 18),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  void dispose() {
    _attachMenuController.dispose();
    _micPulseController.dispose();
    _ambianceController.dispose();
    _messageController.dispose();
    _scrollController.dispose();
    super.dispose();
  }
}

class _MessageBubble extends StatefulWidget {
  final MessageModel message;
  final bool isMe;
  final bool showTime;
  final bool showTimeInline;
  final VoidCallback onLongPress;
  final VoidCallback? onSaveSticker;
  final VoidCallback onReply;

  const _MessageBubble({
    required this.message,
    required this.isMe,
    required this.showTime,
    this.showTimeInline = false,
    required this.onLongPress,
    this.onSaveSticker,
    required this.onReply,
  });

  @override
  State<_MessageBubble> createState() => _MessageBubbleState();
}

class _MessageBubbleState extends State<_MessageBubble>
    with SingleTickerProviderStateMixin {
  double _dragOffset = 0;
  late AnimationController _replyIconController;

  @override
  void initState() {
    super.initState();
    _replyIconController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
    );
  }

  @override
  void dispose() {
    _replyIconController.dispose();
    super.dispose();
  }

  void _onDragUpdate(DragUpdateDetails d) {
    if (widget.message.type == 'system') return;
    setState(() => _dragOffset = (_dragOffset + d.delta.dx).clamp(0.0, 60.0));
    if (_dragOffset > 40) _replyIconController.forward();
  }

  void _onDragEnd(DragEndDetails d) {
    if (_dragOffset > 40) widget.onReply();
    _replyIconController.reverse();
    setState(() => _dragOffset = 0);
  }

  Widget _buildReplyPreview(MessageModel message) {
    final isStory = message.storyType != null && message.storyType!.isNotEmpty;
    final storyMedia = message.storyMediaUrl ?? '';
    final storyType = message.storyType ?? '';

    if (isStory) {
      // Miniature story
      return Container(
        margin: const EdgeInsets.only(bottom: 6),
        height: 72,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          color: Colors.black.withOpacity(0.3),
          border: Border.all(color: Colors.white.withOpacity(0.2)),
        ),
        clipBehavior: Clip.hardEdge,
        child: Row(
          children: [
            // Vignette
            SizedBox(
              width: 52,
              child: storyType == 'text'
                  ? Container(
                      color: const Color(0xFF1A1A2E),
                      child: Center(
                        child: Text(
                          message.replyPreview!.replaceFirst('📝 ', ''),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 9,
                            fontWeight: FontWeight.w600,
                          ),
                          maxLines: 3,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      ),
                    )
                  : storyType == 'video'
                  ? Container(
                      color: Colors.black,
                      child: const Center(
                        child: Icon(
                          Icons.play_circle_outline_rounded,
                          color: Colors.white54,
                          size: 22,
                        ),
                      ),
                    )
                  : storyMedia.isNotEmpty
                  ? Image.network(
                      storyMedia,
                      fit: BoxFit.cover,
                      width: 52,
                      height: 72,
                      errorBuilder: (_, __, ___) => Container(
                        color: Colors.black26,
                        child: const Center(
                          child: Icon(
                            Icons.broken_image_rounded,
                            color: Colors.white38,
                            size: 18,
                          ),
                        ),
                      ),
                    )
                  : Container(color: Colors.black26),
            ),
            // Label
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.auto_stories_rounded,
                          color: Colors.white.withOpacity(0.5),
                          size: 11,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Story',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.5),
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      message.replyPreview!,
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.7),
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    // Reply classique
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        color: Colors.white.withOpacity(0.1),
        border: Border(
          left: BorderSide(color: Colors.white.withOpacity(0.5), width: 3),
        ),
      ),
      child: Text(
        message.replyPreview!,
        style: TextStyle(
          color: Colors.white.withOpacity(0.6),
          fontSize: 12,
          fontStyle: FontStyle.italic,
        ),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final message = widget.message;
    final isMe = widget.isMe;
    final showTime = widget.showTime;
    final showTimeInline = widget.showTimeInline;

    // ── Message supprimé ──────────────────────────────────────
    if (message.isDeleted) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(
          mainAxisAlignment: isMe
              ? MainAxisAlignment.end
              : MainAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                color: Colors.white.withOpacity(0.05),
                border: Border.all(color: Colors.white.withOpacity(0.08)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.block_rounded,
                    color: Colors.white.withOpacity(0.3),
                    size: 13,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Message supprimé',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.3),
                      fontSize: 13,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    // ── Message système ────────────────────────────────────────
    if (message.type == 'system') {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Center(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFD60A).withOpacity(0.12),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: const Color(0xFFFFD60A).withOpacity(0.3),
                  ),
                ),
                child: Text(
                  message.content,
                  style: const TextStyle(
                    color: Color(0xFFFFD60A),
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    // ── Wrapper commun swipe + heures inline ───────────────────
    Widget bubbleContent;

    if (message.type == 'sticker') {
      bubbleContent = Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Column(
          crossAxisAlignment: isMe
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onLongPress: widget.onLongPress,
              child: Row(
                mainAxisAlignment: isMe
                    ? MainAxisAlignment.end
                    : MainAxisAlignment.start,
                children: [
                  message.content.startsWith('http')
                      ? Stack(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.network(
                                message.content,
                                width: 120,
                                height: 120,
                                fit: BoxFit.cover,
                              ),
                            ),
                            if (!isMe)
                              Positioned(
                                bottom: 4,
                                right: 4,
                                child: GestureDetector(
                                  onTap: widget.onSaveSticker,
                                  child: Container(
                                    padding: const EdgeInsets.all(5),
                                    decoration: BoxDecoration(
                                      color: Colors.black.withOpacity(0.55),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: const Icon(
                                      Icons.download_rounded,
                                      color: Colors.white,
                                      size: 14,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        )
                      : Container(
                          padding: const EdgeInsets.all(8),
                          child: Text(
                            message.content,
                            style: const TextStyle(fontSize: 72),
                          ),
                        ),
                ],
              ),
            ),
          ],
        ),
      );
    } else {
      // ── Contenu selon le type ────────────────────────────────
      Widget messageBody;

      if (message.type == 'image') {
        messageBody = ClipRRect(
          borderRadius: BorderRadius.circular(16),
          child: Image.network(
            message.mediaUrl ?? '',
            width: 220,
            fit: BoxFit.cover,
            loadingBuilder: (_, child, progress) => progress == null
                ? child
                : Container(
                    width: 220,
                    height: 160,
                    color: Colors.white.withOpacity(0.05),
                    child: const Center(
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    ),
                  ),
            errorBuilder: (_, __, ___) => Container(
              width: 220,
              height: 100,
              color: Colors.white.withOpacity(0.05),
              child: const Center(
                child: Icon(Icons.broken_image_rounded, color: Colors.white38),
              ),
            ),
          ),
        );
      } else if (message.type == 'video') {
        messageBody = Container(
          width: 220,
          height: 130,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: Colors.black,
          ),
          child: const Center(
            child: Icon(
              Icons.play_circle_rounded,
              color: Colors.white,
              size: 48,
            ),
          ),
        );
      } else if (message.type == 'voice') {
        final duration = message.content.replaceAll(RegExp(r'[^0-9]'), '');
        messageBody = _VoiceMessageBubble(
          url: message.mediaUrl ?? '',
          duration: duration,
          isMe: isMe,
        );
      } else if (message.type == 'file') {
        final fileName = message.fileName ?? message.content;
        final fileSize = message.fileSize != null
            ? '${(message.fileSize! / 1024).toStringAsFixed(0)} Ko'
            : '';
        messageBody = Container(
          constraints: const BoxConstraints(maxWidth: 240),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: const Color(0xFFFF9F0A).withOpacity(0.12),
            border: Border.all(color: const Color(0xFFFF9F0A).withOpacity(0.3)),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: const Color(0xFFFF9F0A).withOpacity(0.2),
                ),
                child: const Icon(
                  Icons.insert_drive_file_rounded,
                  color: Color(0xFFFF9F0A),
                  size: 22,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      fileName,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (fileSize.isNotEmpty)
                      Text(
                        fileSize,
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.4),
                          fontSize: 11,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        );
      } else if (message.type == 'location') {
        final lat = message.latitude;
        final lng = message.longitude;
        messageBody = GestureDetector(
          onTap: () => openExternalUrl('https://maps.google.com/?q=$lat,$lng'),
          child: Container(
            width: 220,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: const Color(0xFFFF375F).withOpacity(0.12),
              border: Border.all(
                color: const Color(0xFFFF375F).withOpacity(0.3),
              ),
            ),
            child: Column(
              children: [
                Container(
                  height: 100,
                  decoration: BoxDecoration(
                    borderRadius: const BorderRadius.vertical(
                      top: Radius.circular(16),
                    ),
                    color: Colors.black.withOpacity(0.3),
                  ),
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.location_on_rounded,
                          color: Color(0xFFFF375F),
                          size: 36,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${lat?.toStringAsFixed(4)}, ${lng?.toStringAsFixed(4)}',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.5),
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.open_in_new_rounded,
                        color: Color(0xFFFF375F),
                        size: 14,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Ouvrir dans Maps',
                        style: const TextStyle(
                          color: Color(0xFFFF375F),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      } else if (message.type == 'contact') {
        messageBody = GestureDetector(
          onTap: () {
            if (message.sharedUserId != null &&
                message.sharedUserId!.isNotEmpty) {
              Navigator.push(
                context,
                PageRouteBuilder(
                  pageBuilder: (_, animation, __) => FadeTransition(
                    opacity: animation,
                    child: UserProfileScreen(userId: message.sharedUserId!),
                  ),
                  transitionDuration: const Duration(milliseconds: 250),
                ),
              );
            }
          },
          child: Container(
            constraints: const BoxConstraints(maxWidth: 240),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              color: const Color(0xFF007AFF).withOpacity(0.12),
              border: Border.all(
                color: const Color(0xFF007AFF).withOpacity(0.3),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      colors: [
                        Color.fromARGB(255, 0, 0, 2),
                        Color.fromARGB(255, 107, 151, 227),
                      ],
                    ),
                  ),
                  child:
                      message.sharedUserPhoto != null &&
                          message.sharedUserPhoto!.isNotEmpty
                      ? ClipOval(
                          child: Image.network(
                            message.sharedUserPhoto!,
                            fit: BoxFit.cover,
                          ),
                        )
                      : Center(
                          child: Text(
                            (message.sharedUserName ?? '?')[0].toUpperCase(),
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        message.sharedUserName ?? '',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Voir le profil',
                        style: TextStyle(
                          color: const Color(0xFF007AFF).withOpacity(0.8),
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  Icons.arrow_forward_ios_rounded,
                  color: const Color(0xFF007AFF).withOpacity(0.7),
                  size: 14,
                ),
              ],
            ),
          ),
        );
      } else {
        // Bulle texte standard
        messageBody = ClipRRect(
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(20),
            topRight: const Radius.circular(20),
            bottomLeft: Radius.circular(isMe ? 20 : 4),
            bottomRight: Radius.circular(isMe ? 4 : 20),
          ),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: isMe
                    ? const Color.fromARGB(255, 107, 151, 227).withOpacity(0.15)
                    : Colors.white.withOpacity(0.07),
                borderRadius: BorderRadius.only(
                  topLeft: const Radius.circular(20),
                  topRight: const Radius.circular(20),
                  bottomLeft: Radius.circular(isMe ? 20 : 4),
                  bottomRight: Radius.circular(isMe ? 4 : 20),
                ),
                border: Border.all(
                  color: isMe
                      ? const Color.fromARGB(
                          255,
                          107,
                          151,
                          227,
                        ).withOpacity(0.3)
                      : Colors.white.withOpacity(0.1),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (message.replyPreview != null &&
                      message.replyPreview!.isNotEmpty)
                    _buildReplyPreview(message),
                  Text(
                    message.content,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 14,
                      height: 1.2,
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }

      // ── Wrapper bulle avec réactions flottantes ─────────────
      bubbleContent = Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Column(
          crossAxisAlignment: isMe
              ? CrossAxisAlignment.end
              : CrossAxisAlignment.start,
          children: [
            GestureDetector(
              onLongPress: widget.onLongPress,
              child: Row(
                mainAxisAlignment: isMe
                    ? MainAxisAlignment.end
                    : MainAxisAlignment.start,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.of(context).size.width * 0.72,
                    ),
                    child: Stack(
                      clipBehavior: Clip.none,
                      children: [
                        messageBody,
                        if (message.reactions.isNotEmpty)
                          Positioned(
                            bottom: -12,
                            right: isMe ? null : 4,
                            left: isMe ? 4 : null,
                            child: Text(
                              message.reactions.values.toSet().join(''),
                              style: const TextStyle(fontSize: 16),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (message.reactions.isNotEmpty) const SizedBox(height: 8),
            if (message.isEdited)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'modifié',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.3),
                    fontSize: 10,
                    fontStyle: FontStyle.italic,
                  ),
                ),
              ),
          ],
        ),
      );
    }
    return GestureDetector(
      onHorizontalDragUpdate: _onDragUpdate,
      onHorizontalDragEnd: _onDragEnd,
      child: Stack(
        children: [
          // Icône réponse visible quand on glisse
          if (_dragOffset > 10)
            Positioned(
              left: isMe ? null : _dragOffset - 28,
              right: isMe ? _dragOffset - 28 : null,
              top: 0,
              bottom: 0,
              child: Center(
                child: AnimatedBuilder(
                  animation: _replyIconController,
                  builder: (_, __) => Transform.scale(
                    scale: 0.7 + _replyIconController.value * 0.3,
                    child: Container(
                      width: 28,
                      height: 28,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white.withOpacity(0.15),
                      ),
                      child: const Icon(
                        Icons.reply_rounded,
                        color: Colors.white,
                        size: 15,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // Bulle décalée
          Transform.translate(
            offset: Offset(isMe ? -_dragOffset : _dragOffset, 0),
            child: Row(
              mainAxisAlignment: isMe
                  ? MainAxisAlignment.end
                  : MainAxisAlignment.start,
              children: [
                // Heure inline — toujours à gauche de la bulle
                if (showTimeInline)
                  Padding(
                    padding: const EdgeInsets.only(right: 6),
                    child: Text(
                      _formatTime(message.createdAt),
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.45),
                        fontSize: 10,
                      ),
                    ),
                  ),
                Flexible(child: bubbleContent),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _formatTime(DateTime dt) {
    final local = dt.isUtc ? dt.toLocal() : dt;
    return '${local.hour.toString().padLeft(2, '0')}:${local.minute.toString().padLeft(2, '0')}';
  }
}

// ── Ambiances ─────────────────────────────────────────────────
enum _ChatAmbiance {
  default_,
  matin,
  nuit,
  intense,
  calme,
  romantique,
  energique,
  drole,
}

extension _ChatAmbianceExtension on _ChatAmbiance {
  String get emoji {
    switch (this) {
      case _ChatAmbiance.matin:
        return '🌅';
      case _ChatAmbiance.nuit:
        return '🌙';
      case _ChatAmbiance.intense:
        return '🔥';
      case _ChatAmbiance.calme:
        return '❄️';
      case _ChatAmbiance.romantique:
        return '💜';
      case _ChatAmbiance.energique:
        return '⚡';
      case _ChatAmbiance.drole:
        return '😂';
      default:
        return '✨';
    }
  }

  String get label {
    switch (this) {
      case _ChatAmbiance.matin:
        return 'Matin';
      case _ChatAmbiance.nuit:
        return 'Nuit';
      case _ChatAmbiance.intense:
        return 'Intense';
      case _ChatAmbiance.calme:
        return 'Calme';
      case _ChatAmbiance.romantique:
        return 'Romantique';
      case _ChatAmbiance.energique:
        return 'Énergique';
      case _ChatAmbiance.drole:
        return 'Drôle';
      default:
        return 'Défaut';
    }
  }

  Color get accentColor {
    switch (this) {
      case _ChatAmbiance.matin:
        return const Color(0xFFFF9F0A);
      case _ChatAmbiance.nuit:
        return const Color(0xFF5E5CE6);
      case _ChatAmbiance.intense:
        return const Color(0xFFFF375F);
      case _ChatAmbiance.calme:
        return const Color(0xFF5AC8FA);
      case _ChatAmbiance.romantique:
        return const Color(0xFFBF5AF2);
      case _ChatAmbiance.energique:
        return const Color(0xFF30D158);
      case _ChatAmbiance.drole:
        return const Color(0xFFFFD60A);
      default:
        return const Color.fromARGB(255, 107, 151, 227);
    }
  }

  List<Color> get backgroundColors {
    switch (this) {
      case _ChatAmbiance.matin:
        return [
          const Color(0xFF1A1208),
          const Color(0xFF2A1F0A),
          const Color(0xFF1A1208),
        ];
      case _ChatAmbiance.nuit:
        return [
          const Color(0xFF0A0A1A),
          const Color(0xFF120E2A),
          const Color(0xFF0A0A1A),
        ];
      case _ChatAmbiance.intense:
        return [
          const Color(0xFF1A0808),
          const Color(0xFF2A0F0A),
          const Color(0xFF1A0808),
        ];
      case _ChatAmbiance.calme:
        return [
          const Color(0xFF080F1A),
          const Color(0xFF0A1520),
          const Color(0xFF080F1A),
        ];
      case _ChatAmbiance.romantique:
        return [
          const Color(0xFF150A1A),
          const Color(0xFF1E0E28),
          const Color(0xFF150A1A),
        ];
      case _ChatAmbiance.energique:
        return [
          const Color(0xFF071A0A),
          const Color(0xFF0A2010),
          const Color(0xFF071A0A),
        ];
      case _ChatAmbiance.drole:
        return [
          const Color(0xFF1A1500),
          const Color(0xFF221C00),
          const Color(0xFF1A1500),
        ];
      default:
        return [
          const Color.fromARGB(255, 33, 33, 33),
          const Color.fromARGB(255, 25, 25, 35),
          const Color.fromARGB(255, 33, 33, 33),
        ];
    }
  }
}

// ── Picker d'ambiance ─────────────────────────────────────────
class _AmbiancePicker extends StatelessWidget {
  final _ChatAmbiance current;
  final bool isManual;
  final void Function(_ChatAmbiance) onSelect;
  final VoidCallback onAuto;

  const _AmbiancePicker({
    required this.current,
    required this.isManual,
    required this.onSelect,
    required this.onAuto,
  });

  @override
  Widget build(BuildContext context) {
    final ambiances = [
      _ChatAmbiance.matin,
      _ChatAmbiance.nuit,
      _ChatAmbiance.intense,
      _ChatAmbiance.calme,
      _ChatAmbiance.romantique,
      _ChatAmbiance.energique,
      _ChatAmbiance.drole,
    ];

    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
        child: Container(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
          decoration: BoxDecoration(
            color: const Color.fromARGB(230, 18, 18, 28),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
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
              Row(
                children: [
                  const Text(
                    'Ambiance',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                  GestureDetector(
                    onTap: onAuto,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(12),
                        color: !isManual
                            ? const Color.fromARGB(
                                255,
                                107,
                                151,
                                227,
                              ).withOpacity(0.2)
                            : Colors.white.withOpacity(0.07),
                        border: Border.all(
                          color: !isManual
                              ? const Color.fromARGB(
                                  255,
                                  107,
                                  151,
                                  227,
                                ).withOpacity(0.4)
                              : Colors.white.withOpacity(0.1),
                        ),
                      ),
                      child: Text(
                        'Auto ✨',
                        style: TextStyle(
                          color: !isManual
                              ? const Color.fromARGB(255, 107, 151, 227)
                              : Colors.white.withOpacity(0.5),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Wrap(
                spacing: 10,
                runSpacing: 10,
                children: ambiances.map((a) {
                  final isSelected = current == a && isManual;
                  return GestureDetector(
                    onTap: () => onSelect(a),
                    child: AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        color: isSelected
                            ? a.accentColor.withOpacity(0.2)
                            : Colors.white.withOpacity(0.06),
                        border: Border.all(
                          color: isSelected
                              ? a.accentColor.withOpacity(0.6)
                              : Colors.white.withOpacity(0.1),
                          width: isSelected ? 1.5 : 1,
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(a.emoji, style: const TextStyle(fontSize: 18)),
                          const SizedBox(width: 8),
                          Text(
                            a.label,
                            style: TextStyle(
                              color: isSelected
                                  ? a.accentColor
                                  : Colors.white.withOpacity(0.7),
                              fontSize: 13,
                              fontWeight: isSelected
                                  ? FontWeight.w700
                                  : FontWeight.w400,
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Sticker Picker ────────────────────────────────────────────
class _StickerPicker extends StatelessWidget {
  final _ChatAmbiance ambiance;
  final void Function(String) onStickerSelected;
  const _StickerPicker({
    required this.ambiance,
    required this.onStickerSelected,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
        child: Container(
          height: MediaQuery.of(context).size.height * 0.52,
          decoration: BoxDecoration(
            color: const Color.fromARGB(235, 16, 16, 24),
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            border: Border(
              top: BorderSide(color: Colors.white.withOpacity(0.1)),
            ),
          ),
          child: Column(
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
                padding: const EdgeInsets.fromLTRB(20, 14, 20, 8),
                child: Row(
                  children: [
                    const Text('🖼️', style: TextStyle(fontSize: 18)),
                    const SizedBox(width: 8),
                    const Text(
                      'Mes stickers',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: _MyStickersTab(onStickerSelected: onStickerSelected),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ── Mes Stickers (images importées) ──────────────────────────
class _MyStickersTab extends StatefulWidget {
  final void Function(String) onStickerSelected;
  const _MyStickersTab({required this.onStickerSelected});

  @override
  State<_MyStickersTab> createState() => _MyStickersTabState();
}

class _MyStickersTabState extends State<_MyStickersTab> {
  final _supabase = Supabase.instance.client;
  List<String> _stickerUrls = [];
  bool _isLoading = true;
  bool _isUploading = false;

  @override
  void initState() {
    super.initState();
    _loadMyStickers();
  }

  Future<void> _loadMyStickers() async {
    try {
      final userId = Supabase.instance.client.auth.currentUser!.id;
      final files = await Supabase.instance.client.storage
          .from('stickers')
          .list(path: userId);
      final urls = <String>[];
      for (final f in files) {
        if (f.name != '.emptyFolderPlaceholder') {
          urls.add(
            Supabase.instance.client.storage
                .from('stickers')
                .getPublicUrl('$userId/${f.name}'),
          );
        }
      }
      if (mounted)
        setState(() {
          _stickerUrls = urls;
          _isLoading = false;
        });
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _importSticker() async {
    try {
      setState(() => _isUploading = true);
      final userId = Supabase.instance.client.auth.currentUser!.id;

      final result = await FilePicker.platform.pickFiles(
        type: FileType.image,
        withData: true,
      );
      if (result == null || result.files.isEmpty) {
        if (mounted) setState(() => _isUploading = false);
        return;
      }
      final file = result.files.first;
      final bytes = Uint8List.fromList(file.bytes!);
      final ext = file.extension ?? 'jpg';
      final mime = ext == 'png'
          ? 'image/png'
          : ext == 'gif'
          ? 'image/gif'
          : 'image/jpeg';
      final fileName = '$userId/${DateTime.now().millisecondsSinceEpoch}.$ext';

      await Supabase.instance.client.storage
          .from('stickers')
          .uploadBinary(
            fileName,
            bytes,
            fileOptions: FileOptions(contentType: mime),
          );
      await _loadMyStickers();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur : $e'),
            backgroundColor: const Color(0xFFFF375F),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isUploading = false);
    }
  }

  Future<dynamic> _loadHtml() async {
    return null; // unused, kept for compatibility
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading)
      return const Center(
        child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
      );
    return GridView.builder(
      padding: const EdgeInsets.all(12),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 4,
        mainAxisSpacing: 10,
        crossAxisSpacing: 10,
      ),
      itemCount: _stickerUrls.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) {
          return GestureDetector(
            onTap: _isUploading ? null : _importSticker,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.white.withOpacity(0.2)),
                color: Colors.white.withOpacity(0.05),
              ),
              child: _isUploading
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Colors.white,
                        strokeWidth: 2,
                      ),
                    )
                  : Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          Icons.add_rounded,
                          color: Colors.white.withOpacity(0.5),
                          size: 28,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Importer',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.35),
                            fontSize: 10,
                          ),
                        ),
                      ],
                    ),
            ),
          );
        }
        final url = _stickerUrls[i - 1];
        return GestureDetector(
          onTap: () => widget.onStickerSelected(url),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(14),
            child: Image.network(url, fit: BoxFit.cover),
          ),
        );
      },
    );
  }
}

// ── Dialog Transfert Sparks ───────────────────────────────────
void showSparksTransferDialog({
  required BuildContext context,
  required SupabaseClient supabase,
  required String currentUserId,
  required String targetUserId,
  required String targetName,
  required void Function(int amount) onSuccess,
}) {
  final controller = TextEditingController();
  int? currentBalance;

  // Récupérer le solde
  supabase
      .from('profiles')
      .select('sparks_balance')
      .eq('id', currentUserId)
      .single()
      .then((data) {
        currentBalance = (data['sparks_balance'] ?? 0) as int;
      });

  showDialog(
    context: context,
    barrierColor: Colors.black.withOpacity(0.5),
    builder: (_) => BackdropFilter(
      filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
      child: StatefulBuilder(
        builder: (ctx, setDState) {
          return AlertDialog(
            backgroundColor: const Color(0xFF1C1C1E),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
            contentPadding: const EdgeInsets.fromLTRB(24, 20, 24, 8),
            titlePadding: const EdgeInsets.fromLTRB(24, 20, 24, 0),
            title: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: const Color(0xFFFFD60A).withOpacity(0.15),
                  ),
                  child: const Center(
                    child: Text('⚡', style: TextStyle(fontSize: 22)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Envoyer des Sparks',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'à $targetName',
                        style: TextStyle(
                          color: Colors.white.withOpacity(0.45),
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 16),
                if (currentBalance != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Ton solde : ',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.45),
                            fontSize: 13,
                          ),
                        ),
                        Text(
                          '$currentBalance ⚡',
                          style: const TextStyle(
                            color: Color(0xFFFFD60A),
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: Colors.white.withOpacity(0.07),
                    border: Border.all(color: Colors.white.withOpacity(0.12)),
                  ),
                  child: TextField(
                    controller: controller,
                    keyboardType: TextInputType.number,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                    ),
                    textAlign: TextAlign.center,
                    decoration: InputDecoration(
                      hintText: 'Montant...',
                      hintStyle: TextStyle(
                        color: Colors.white.withOpacity(0.25),
                        fontSize: 16,
                      ),
                      suffix: const Text(' ⚡', style: TextStyle(fontSize: 18)),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 14,
                        horizontal: 16,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(
                  'Annuler',
                  style: TextStyle(color: Colors.white.withOpacity(0.4)),
                ),
              ),
              TextButton(
                onPressed: () async {
                  final amount = int.tryParse(controller.text.trim());
                  if (amount == null || amount <= 0) return;
                  if (currentBalance != null && amount > currentBalance!) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Solde insuffisant ⚡'),
                        backgroundColor: Color(0xFFFF375F),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                    return;
                  }
                  Navigator.pop(ctx);
                  // Débiter l'envoyeur
                  await SparksService.spend(
                    amount,
                    'transfer_to_$targetUserId',
                  );
                  // Créditer le destinataire
                  try {
                    final targetProfile = await supabase
                        .from('profiles')
                        .select('sparks_balance')
                        .eq('id', targetUserId)
                        .single();
                    final targetBalance =
                        (targetProfile['sparks_balance'] ?? 0) as int;
                    await supabase
                        .from('profiles')
                        .update({'sparks_balance': targetBalance + amount})
                        .eq('id', targetUserId);
                    await supabase.from('sparks_transactions').insert({
                      'user_id': targetUserId,
                      'amount': amount,
                      'type': 'earn',
                      'reason': 'transfer_received',
                    });
                    // Notification cloche pour le destinataire
                    await supabase.from('notifications').insert({
                      'user_id': targetUserId,
                      'from_user_id': currentUserId,
                      'type': 'sparks_transfer',
                      'is_read': false,
                      'amount': amount,
                    });
                    // Notification cloche pour l'envoyeur (confirmation)
                    await supabase.from('notifications').insert({
                      'user_id': currentUserId,
                      'from_user_id': currentUserId,
                      'type': 'sparks_sent',
                      'is_read': false,
                      'amount': amount,
                    });
                  } catch (_) {}
                  onSuccess(amount);
                },
                child: const Text(
                  'Envoyer ⚡',
                  style: TextStyle(
                    color: Color(0xFFFFD60A),
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    ),
  );
}

// ── MenuAction ────────────────────────────────────────────────
class _MenuAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool isLast;

  const _MenuAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    required this.isLast,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        color: Colors.transparent,
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 15),
              color: Colors.white.withOpacity(0.05),
              child: Row(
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
                  const SizedBox(width: 14),
                  Text(
                    label,
                    style: TextStyle(
                      color: color == const Color(0xFFFF375F)
                          ? color
                          : Colors.white,
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
            if (!isLast)
              Divider(
                color: Colors.white.withOpacity(0.06),
                height: 1,
                indent: 70,
              ),
          ],
        ),
      ),
    );
  }
}

// ── Widget item menu contact ───────────────────────────────────
class _ContactMenuItem extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool isDestructive;

  const _ContactMenuItem({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.isDestructive = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () {
        HapticFeedback.lightImpact();
        onTap();
      },
      child: Container(
        color: Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                color: color.withOpacity(0.15),
              ),
              child: Icon(icon, color: color, size: 20),
            ),
            const SizedBox(width: 14),
            Text(
              label,
              style: TextStyle(
                color: isDestructive ? color : Colors.white,
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
            const Spacer(),
            Icon(
              Icons.chevron_right_rounded,
              color: Colors.white.withOpacity(0.2),
              size: 18,
            ),
          ],
        ),
      ),
    );
  }
}

// ── Bulle note vocale ─────────────────────────────────────────
class _VoiceMessageBubble extends StatefulWidget {
  final String url;
  final String duration;
  final bool isMe;
  const _VoiceMessageBubble({
    required this.url,
    required this.duration,
    required this.isMe,
  });

  @override
  State<_VoiceMessageBubble> createState() => _VoiceMessageBubbleState();
}

class _VoiceMessageBubbleState extends State<_VoiceMessageBubble> {
  final _player = AudioPlayer();
  bool _isPlaying = false;

  @override
  void dispose() {
    _player.dispose();
    super.dispose();
  }

  Future<void> _toggle() async {
    if (_isPlaying) {
      await _player.pause();
      setState(() => _isPlaying = false);
    } else {
      await _player.play(UrlSource(widget.url));
      setState(() => _isPlaying = true);
      _player.onPlayerComplete.listen((_) {
        if (mounted) setState(() => _isPlaying = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _toggle,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: widget.isMe
              ? const Color.fromARGB(255, 107, 151, 227).withOpacity(0.15)
              : Colors.white.withOpacity(0.07),
          border: Border.all(
            color: widget.isMe
                ? const Color.fromARGB(255, 107, 151, 227).withOpacity(0.3)
                : Colors.white.withOpacity(0.1),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              _isPlaying
                  ? Icons.pause_circle_rounded
                  : Icons.play_circle_rounded,
              color: widget.isMe
                  ? const Color.fromARGB(255, 107, 151, 227)
                  : Colors.white.withOpacity(0.8),
              size: 32,
            ),
            const SizedBox(width: 10),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Note vocale',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  '${widget.duration}s',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.5),
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

// ── Skeleton Loading ─────────────────────────────────────────
class _SkeletonBox extends StatelessWidget {
  final double width;
  final double height;
  final double borderRadius;
  const _SkeletonBox({
    required this.width,
    required this.height,
    this.borderRadius = 8,
  });

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: Colors.white.withOpacity(0.08),
      highlightColor: Colors.white.withOpacity(0.18),
      child: Container(
        width: width,
        height: height,
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.1),
          borderRadius: BorderRadius.circular(borderRadius),
        ),
      ),
    );
  }
}

class _SkeletonCircle extends StatelessWidget {
  final double size;
  const _SkeletonCircle({required this.size});

  @override
  Widget build(BuildContext context) {
    return Shimmer.fromColors(
      baseColor: Colors.white.withOpacity(0.08),
      highlightColor: Colors.white.withOpacity(0.18),
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: Colors.white.withOpacity(0.1),
        ),
      ),
    );
  }
}

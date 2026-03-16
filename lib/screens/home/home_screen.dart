import 'package:flutter/material.dart';
import 'package:shimmer/shimmer.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';

import '../../services/chat_service.dart';
import '../../services/auth_services.dart';
import '../chat/chat_screen.dart';
import '../settings/settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> with TickerProviderStateMixin {
  final _supabase = Supabase.instance.client;
  final _chatService = ChatService();
  final _authService = AuthService();
  late AnimationController _bgController;
  final _pageController = PageController(initialPage: 0);
  String get _currentUserId => _supabase.auth.currentUser!.id;

  List<Map<String, dynamic>> _conversations = [];
  bool _isLoading = true;
  int _selectedFilter = 0;
  String _searchQuery = '';
  final List<String> _filters = ['Toutes', 'Non lues', 'Favoris', 'Groupes'];
  final _searchController = TextEditingController();
  RealtimeChannel? _realtimeChannel;

  List<String> _parseParticipants(dynamic raw) {
    if (raw == null) return [];
    if (raw is List) return List<String>.from(raw);
    if (raw is String) {
      return raw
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

  @override
  void initState() {
    super.initState();
    _bgController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 8),
    )..repeat(reverse: true);
    _loadConversations();
    _subscribeRealtime();
  }

  void _subscribeRealtime() {
    _realtimeChannel = _supabase
        .channel('home_realtime')
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'messages',
          callback: (_) => _loadConversations(),
        )
        .onPostgresChanges(
          event: PostgresChangeEvent.all,
          schema: 'public',
          table: 'conversations',
          callback: (_) => _loadConversations(),
        )
        .subscribe();
  }

  Future<void> _loadConversations() async {
    try {
      // 1. Charger toutes les conversations
      final all = await _supabase.from('conversations').select();

      // Filtrer les conversations de l'utilisateur
      final myConvs = <Map<String, dynamic>>[];
      for (final c in all) {
        final conv = Map<String, dynamic>.from(c);
        final participants = _parseParticipants(conv['participants']);
        if (!participants.contains(_currentUserId)) continue;
        final deletedFor = conv['deleted_for'];
        if (deletedFor is List && deletedFor.contains(_currentUserId)) continue;
        myConvs.add(conv);
      }

      if (myConvs.isEmpty) {
        if (mounted)
          setState(() {
            _conversations = [];
            _isLoading = false;
          });
        return;
      }

      final convIds = myConvs.map((c) => c['id'].toString()).toList();

      // 2. Charger tous les derniers messages en une seule requête
      final allMessages = await _supabase
          .from('messages')
          .select(
            'conversation_id, content, type, created_at, sender_id, is_read',
          )
          .inFilter('conversation_id', convIds)
          .order('created_at', ascending: false);

      // Grouper les messages par conversation
      final Map<String, Map<String, dynamic>> lastMsgMap = {};
      final Map<String, int> unreadMap = {};
      for (final msg in allMessages as List) {
        final cid = msg['conversation_id'].toString();
        if (!lastMsgMap.containsKey(cid)) {
          lastMsgMap[cid] = msg;
        }
        if (msg['is_read'] == false &&
            msg['sender_id'].toString() != _currentUserId) {
          unreadMap[cid] = (unreadMap[cid] ?? 0) + 1;
        }
      }

      // 3. Collecter tous les IDs des autres utilisateurs
      final otherUserIds = <String>{};
      for (final conv in myConvs) {
        if (conv['is_group'] == true) continue;
        final parts = _parseParticipants(conv['participants']);
        final other = parts.firstWhere(
          (p) => p != _currentUserId,
          orElse: () => '',
        );
        if (other.isNotEmpty) otherUserIds.add(other);
      }

      // 4. Charger tous les profils en une seule requête
      final Map<String, Map<String, dynamic>> profileMap = {};
      if (otherUserIds.isNotEmpty) {
        final profiles = await _supabase
            .from('profiles')
            .select('id, name, photo_url, is_online')
            .inFilter('id', otherUserIds.toList());
        for (final p in profiles as List) {
          profileMap[p['id'].toString()] = p;
        }
      }

      // 5. Assembler les données
      final safe = <Map<String, dynamic>>[];
      for (final conv in myConvs) {
        final cid = conv['id'].toString();
        final lastMsg = lastMsgMap[cid];

        // Dernier message
        if (lastMsg != null) {
          final msgType = lastMsg['type']?.toString() ?? 'text';
          final msgContent = lastMsg['content']?.toString() ?? '';
          String preview;
          if (msgType == 'image')
            preview = '📷 Photo';
          else if (msgType == 'voice')
            preview = '🎤 Note vocale';
          else if (msgType == 'file')
            preview = '📎 Fichier';
          else if (msgType == 'location')
            preview = '📍 Localisation';
          else if (msgType == 'sticker')
            preview = '🖼️ Sticker';
          else if (msgType == 'contact')
            preview = '👤 Contact';
          else
            preview = msgContent;
          conv['last_message'] = preview;
          conv['last_message_at'] = lastMsg['created_at'];
        }

        // Unread count
        conv['unread_count'] = unreadMap[cid] ?? 0;

        // Profil
        if (conv['is_group'] != true) {
          final parts = _parseParticipants(conv['participants']);
          final otherId = parts.firstWhere(
            (p) => p != _currentUserId,
            orElse: () => '',
          );
          if (otherId.isNotEmpty && profileMap.containsKey(otherId)) {
            final profile = profileMap[otherId]!;
            conv['other_name'] = profile['name'] ?? '';
            conv['other_photo'] = profile['photo_url'];
            conv['other_online'] = profile['is_online'] ?? false;
          } else {
            conv['other_name'] = '';
          }
        }
        safe.add(conv);
      }

      // Trier : épinglées en premier, puis par last_message_at
      safe.sort((a, b) {
        final aPinned = a['is_pinned'] == true ? 0 : 1;
        final bPinned = b['is_pinned'] == true ? 0 : 1;
        if (aPinned != bPinned) return aPinned.compareTo(bPinned);
        final aTime = a['last_message_at']?.toString() ?? '';
        final bTime = b['last_message_at']?.toString() ?? '';
        return bTime.compareTo(aTime);
      });

      if (mounted) {
        setState(() {
          _conversations = safe;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // ── Filtrage ─────────────────────────────────────────────────
  List<Map<String, dynamic>> get _filteredConversations {
    var list = List<Map<String, dynamic>>.from(_conversations);

    // Filtre par recherche
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      list = list.where((c) {
        final name = (c['other_name'] ?? '').toString().toLowerCase();
        final last = (c['last_message'] ?? '').toString().toLowerCase();
        return name.contains(q) || last.contains(q);
      }).toList();
    }

    // Filtre par chip
    switch (_selectedFilter) {
      case 1: // Non lues
        list = list.where((c) => (c['unread_count'] ?? 0) > 0).toList();
        break;
      case 2: // Favoris
        list = list.where((c) => c['is_favorite'] == true).toList();
        break;
      case 3: // Groupes
        list = list.where((c) {
          final p = _parseParticipants(c['participants']);
          return p.length >= 3;
        }).toList();
        break;
      default:
        break; // Toutes
    }
    return list;
  }

  // ── Menu appui long ──────────────────────────────────────────
  void _showConvMenu(Map<String, dynamic> conv) {
    HapticFeedback.mediumImpact();
    final convId = conv['id'].toString();
    final isPinned = conv['is_pinned'] == true;
    final isFavorite = conv['is_favorite'] == true;
    final name = _convDisplayName(conv);

    showModalBottomSheet(
      context: context,
      backgroundColor: const Color.fromARGB(0, 9, 9, 9),
      useRootNavigator: true,
      isScrollControlled: true,
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.only(bottom: 0),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
              child: Container(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
                decoration: BoxDecoration(
                  color: const Color.fromARGB(235, 16, 16, 24),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  border: Border(
                    top: BorderSide(color: Colors.white.withOpacity(0.1)),
                  ),
                ),
                child: SingleChildScrollView(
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
                      const SizedBox(height: 12),
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          name,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      ClipRRect(
                        borderRadius: BorderRadius.circular(18),
                        child: Column(
                          children: [
                            _ConvMenuAction(
                              icon: isPinned
                                  ? Icons.push_pin_outlined
                                  : Icons.push_pin_rounded,
                              label: isPinned ? 'Détacher' : 'Épingler',
                              color: const Color(0xFFFF9F0A),
                              onTap: () async {
                                Navigator.pop(context);
                                await _supabase
                                    .from('conversations')
                                    .update({'is_pinned': !isPinned})
                                    .eq('id', convId);
                                await _loadConversations();
                              },
                            ),
                            _ConvMenuAction(
                              icon: isFavorite
                                  ? Icons.star_rounded
                                  : Icons.star_outline_rounded,
                              label: isFavorite
                                  ? 'Retirer des favoris'
                                  : 'Ajouter aux favoris',
                              color: const Color(0xFFFFD60A),
                              onTap: () async {
                                Navigator.pop(context);
                                await _supabase
                                    .from('conversations')
                                    .update({'is_favorite': !isFavorite})
                                    .eq('id', convId);
                                await _loadConversations();
                              },
                            ),
                            _ConvMenuAction(
                              icon: Icons.done_all_rounded,
                              label: 'Marquer comme lue',
                              color: const Color(0xFF30D158),
                              onTap: () async {
                                Navigator.pop(context);
                                await _supabase
                                    .from('messages')
                                    .update({'is_read': true})
                                    .eq('conversation_id', convId)
                                    .neq('sender_id', _currentUserId);
                                await _loadConversations();
                              },
                            ),
                            _ConvMenuAction(
                              icon: Icons.mark_chat_unread_rounded,
                              label: 'Marquer comme non lue',
                              color: const Color(0xFF5E5CE6),
                              onTap: () async {
                                Navigator.pop(context);
                                final msgs = await _supabase
                                    .from('messages')
                                    .select('id')
                                    .eq('conversation_id', convId)
                                    .neq('sender_id', _currentUserId)
                                    .order('created_at', ascending: false)
                                    .limit(1);
                                if (msgs.isNotEmpty) {
                                  await _supabase
                                      .from('messages')
                                      .update({'is_read': false})
                                      .eq('id', msgs.first['id']);
                                }
                                await _loadConversations();
                              },
                            ),
                            _ConvMenuAction(
                              icon: Icons.delete_outline_rounded,
                              label: 'Effacer la discussion',
                              color: const Color(0xFFFF375F),
                              isLast: true,
                              onTap: () async {
                                Navigator.pop(context);
                                await _confirmDelete(convId);
                              },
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
      ),
    );
  }

  Future<void> _confirmDelete(String convId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: const Color.fromARGB(255, 22, 22, 30),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Effacer la discussion ?',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Elle sera supprimée uniquement pour toi.',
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
              'Effacer',
              style: TextStyle(
                color: Color(0xFFFF375F),
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      final conv = await _supabase
          .from('conversations')
          .select('deleted_for')
          .eq('id', convId)
          .single();
      final current = conv['deleted_for'];
      final List<dynamic> deletedFor = current is List
          ? List.from(current)
          : [];
      if (!deletedFor.contains(_currentUserId)) deletedFor.add(_currentUserId);
      await _supabase
          .from('conversations')
          .update({'deleted_for': deletedFor})
          .eq('id', convId);
      await _loadConversations();
    }
  }

  String _convDisplayName(Map<String, dynamic> conv) {
    if (conv['is_group'] == true) {
      return conv['group_name']?.toString().isNotEmpty == true
          ? conv['group_name']
          : 'Groupe';
    }
    return conv['other_name']?.toString().isNotEmpty == true
        ? conv['other_name']
        : 'Utilisateur';
  }

  // ── Créer un groupe ──────────────────────────────────────────
  void _createGroup() async {
    // Charger les contacts (utilisateurs avec qui on a déjà discuté)
    final allConvs = await _supabase.from('conversations').select();
    final contactIds = <String>{};
    for (final c in allConvs) {
      final parts = _parseParticipants(c['participants']);
      if (parts.contains(_currentUserId) && c['is_group'] != true) {
        for (final id in parts) {
          if (id != _currentUserId) contactIds.add(id);
        }
      }
    }
    final contacts = <Map<String, dynamic>>[];
    for (final id in contactIds) {
      try {
        final p = await _supabase
            .from('profiles')
            .select('id, name, photo_url')
            .eq('id', id)
            .single();
        contacts.add(Map<String, dynamic>.from(p));
      } catch (_) {}
    }

    final nameCtrl = TextEditingController();
    final selected = <String>{};
    String? groupPhotoUrl;

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setS) => Padding(
          padding: EdgeInsets.only(
            bottom:
                MediaQuery.of(ctx).viewInsets.bottom +
                MediaQuery.of(ctx).padding.bottom,
          ),
          child: ClipRRect(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
              child: Container(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.of(ctx).size.height * 0.75,
                ),
                decoration: BoxDecoration(
                  color: const Color.fromARGB(240, 14, 14, 22),
                  borderRadius: const BorderRadius.vertical(
                    top: Radius.circular(28),
                  ),
                  border: Border(
                    top: BorderSide(color: Colors.white.withOpacity(0.1)),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Handle
                    Center(
                      child: Container(
                        width: 36,
                        height: 4,
                        margin: const EdgeInsets.only(bottom: 16),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.2),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                    ),
                    const Text(
                      'Nouveau groupe',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Photo + nom
                    Row(
                      children: [
                        GestureDetector(
                          onTap: () async {
                            final result = await FilePicker.platform.pickFiles(
                              type: FileType.image,
                              withData: true,
                            );
                            if (result == null || result.files.isEmpty) return;
                            final uint8 =
                                result.files.first.bytes ?? Uint8List(0);
                            final fileName =
                                'groups/${DateTime.now().millisecondsSinceEpoch}.jpg';
                            await _supabase.storage
                                .from('avatars')
                                .uploadBinary(
                                  fileName,
                                  uint8,
                                  fileOptions: const FileOptions(
                                    contentType: 'image/jpeg',
                                  ),
                                );
                            final url = _supabase.storage
                                .from('avatars')
                                .getPublicUrl(fileName);
                            setS(() => groupPhotoUrl = url);
                          },
                          child: Container(
                            width: 60,
                            height: 60,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: Colors.white.withOpacity(0.08),
                              border: Border.all(
                                color: Colors.white.withOpacity(0.2),
                              ),
                              image: groupPhotoUrl != null
                                  ? DecorationImage(
                                      image: NetworkImage(groupPhotoUrl!),
                                      fit: BoxFit.cover,
                                    )
                                  : null,
                            ),
                            child: groupPhotoUrl == null
                                ? Icon(
                                    Icons.camera_alt_rounded,
                                    color: Colors.white.withOpacity(0.4),
                                    size: 24,
                                  )
                                : null,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: TextField(
                            controller: nameCtrl,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 15,
                            ),
                            decoration: InputDecoration(
                              hintText: 'Nom du groupe',
                              hintStyle: TextStyle(
                                color: Colors.white.withOpacity(0.35),
                              ),
                              filled: true,
                              fillColor: Colors.white.withOpacity(0.07),
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(14),
                                borderSide: BorderSide.none,
                              ),
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),

                    // Label membres
                    Text(
                      'Membres',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.5),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(height: 8),

                    // Liste des contacts
                    contacts.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'Aucun contact — commence une discussion d\'abord',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.35),
                                fontSize: 13,
                              ),
                            ),
                          )
                        : Flexible(
                            child: ListView.builder(
                              shrinkWrap: true,
                              itemCount: contacts.length,
                              itemBuilder: (_, i) {
                                final c = contacts[i];
                                final id = c['id'].toString();
                                final name =
                                    c['name']?.toString() ?? 'Utilisateur';
                                final isSelected = selected.contains(id);
                                return GestureDetector(
                                  onTap: () => setS(
                                    () => isSelected
                                        ? selected.remove(id)
                                        : selected.add(id),
                                  ),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 200),
                                    margin: const EdgeInsets.only(bottom: 6),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(14),
                                      color: isSelected
                                          ? const Color(
                                              0xFF5E5CE6,
                                            ).withOpacity(0.2)
                                          : Colors.white.withOpacity(0.05),
                                      border: Border.all(
                                        color: isSelected
                                            ? const Color(
                                                0xFF5E5CE6,
                                              ).withOpacity(0.5)
                                            : Colors.transparent,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          width: 36,
                                          height: 36,
                                          decoration: const BoxDecoration(
                                            shape: BoxShape.circle,
                                            gradient: LinearGradient(
                                              colors: [
                                                Color.fromARGB(
                                                  255,
                                                  205,
                                                  202,
                                                  202,
                                                ),
                                                Color(0xFF1A1A1A),
                                              ],
                                            ),
                                          ),
                                          child: Center(
                                            child: Text(
                                              name[0].toUpperCase(),
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontWeight: FontWeight.w700,
                                              ),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: Text(
                                            name,
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 14,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                        ),
                                        AnimatedContainer(
                                          duration: const Duration(
                                            milliseconds: 200,
                                          ),
                                          width: 22,
                                          height: 22,
                                          decoration: BoxDecoration(
                                            shape: BoxShape.circle,
                                            gradient: isSelected
                                                ? const LinearGradient(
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
                                                      Color.fromARGB(
                                                        255,
                                                        0,
                                                        0,
                                                        2,
                                                      ),
                                                    ],
                                                    begin: Alignment.topLeft,
                                                    end: Alignment.bottomRight,
                                                  )
                                                : null,
                                            border: Border.all(
                                              color: isSelected
                                                  ? Colors.transparent
                                                  : Colors.white.withOpacity(
                                                      0.3,
                                                    ),
                                            ),
                                          ),
                                          child: isSelected
                                              ? const Icon(
                                                  Icons.check_rounded,
                                                  color: Colors.white,
                                                  size: 14,
                                                )
                                              : null,
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                    const SizedBox(height: 16),

                    // Bouton créer
                    GestureDetector(
                      onTap: () async {
                        final gName = nameCtrl.text.trim();
                        if (gName.isEmpty || selected.isEmpty) {
                          ScaffoldMessenger.of(ctx).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Ajoute un nom et sélectionne au moins un membre',
                              ),
                            ),
                          );
                          return;
                        }
                        final participants = [_currentUserId, ...selected];
                        final conv = await _supabase
                            .from('conversations')
                            .insert({
                              'participants': participants,
                              'is_group': true,
                              'group_name': gName,
                              'group_photo': groupPhotoUrl ?? '',
                              'last_message': '',
                              'last_message_at': DateTime.now()
                                  .toIso8601String(),
                            })
                            .select()
                            .single();
                        Navigator.pop(ctx);
                        await _loadConversations();
                        if (mounted) {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => ChatScreen(
                                conversationId: conv['id'],
                                otherUserName: gName,
                                otherUserId: '',
                              ),
                            ),
                          );
                        }
                      },
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(16),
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
                        child: Center(
                          child: Text(
                            selected.isEmpty
                                ? 'Créer le groupe'
                                : 'Créer le groupe (${selected.length})',
                            style: const TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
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

  void _startNewChat() async {
    final emailController = TextEditingController();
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
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withOpacity(0.15),
                    Colors.white.withOpacity(0.05),
                  ],
                ),
                border: Border(
                  top: BorderSide(color: Colors.white.withOpacity(0.2)),
                ),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Nouveau message',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Entre l\'email de ton contact',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.5),
                      fontSize: 14,
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      color: Colors.white.withOpacity(0.1),
                      border: Border.all(color: Colors.white.withOpacity(0.2)),
                    ),
                    child: TextField(
                      controller: emailController,
                      keyboardType: TextInputType.emailAddress,
                      autofocus: true,
                      style: const TextStyle(color: Colors.white),
                      decoration: InputDecoration(
                        hintText: 'email@exemple.com',
                        hintStyle: TextStyle(
                          color: Colors.white.withOpacity(0.35),
                        ),
                        prefixIcon: Icon(
                          Icons.search_rounded,
                          color: Colors.white.withOpacity(0.4),
                        ),
                        border: InputBorder.none,
                        contentPadding: const EdgeInsets.symmetric(
                          vertical: 16,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    height: 52,
                    child: ElevatedButton(
                      onPressed: () async {
                        final email = emailController.text.trim();
                        if (email.isEmpty) return;
                        final users = await _supabase
                            .from('profiles')
                            .select()
                            .eq('email', email);
                        if (users.isEmpty) {
                          Navigator.pop(context);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: const Text('Utilisateur introuvable'),
                              backgroundColor: Colors.red.withOpacity(0.85),
                              behavior: SnackBarBehavior.floating,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                              margin: const EdgeInsets.all(16),
                            ),
                          );
                          return;
                        }
                        final otherUser = users.first;
                        final convId = await _chatService
                            .getOrCreateConversation(
                              _currentUserId,
                              otherUser['id'],
                            );
                        Navigator.pop(context);
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (_) => ChatScreen(
                              conversationId: convId,
                              otherUserName: otherUser['name'] ?? 'Utilisateur',
                              otherUserId: otherUser['id'],
                              isOnline: otherUser['is_online'] ?? false,
                            ),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color.fromARGB(
                          255,
                          71,
                          102,
                          156,
                        ),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                      child: const Text(
                        'Démarrer la conversation',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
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
    return PageView(
      controller: _pageController,
      children: [
        _buildConversationsPage(),
        SettingsScreen(authService: _authService),
      ],
    );
  }

  Widget _buildConvSkeleton() {
    return ListView.builder(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      itemCount: 6,
      itemBuilder: (_, __) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(18),
                color: Colors.white.withOpacity(0.05),
                border: Border.all(color: Colors.white.withOpacity(0.07)),
              ),
              child: Row(
                children: [
                  const _SkeletonCircle(size: 48),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SkeletonBox(width: 120, height: 14, borderRadius: 6),
                        const SizedBox(height: 7),
                        _SkeletonBox(
                          width: double.infinity,
                          height: 12,
                          borderRadius: 6,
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
    );
  }

  Widget _buildConversationsPage() {
    return Scaffold(
      body: Container(
        color: const Color.fromARGB(255, 18, 18, 28),
        child: Stack(
          children: [
            // Bulles glassmorphiques fond
            Positioned(
              top: -80,
              left: -60,
              child: Container(
                width: 260,
                height: 260,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color.fromARGB(
                    255,
                    107,
                    151,
                    227,
                  ).withOpacity(0.12),
                ),
              ),
            ),
            Positioned(
              top: 300,
              right: -80,
              child: Container(
                width: 200,
                height: 200,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFF6B21A8).withOpacity(0.1),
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
                  color: const Color(0xFF0F3460).withOpacity(0.15),
                ),
              ),
            ),
            Column(
              children: [
                // ── AppBar sans séparation ────────────────────
                SafeArea(
                  bottom: false,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 16,
                    ),
                    color: Colors.transparent,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Conversations',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 28,
                            fontWeight: FontWeight.w700,
                            letterSpacing: -0.5,
                          ),
                        ),
                        Row(
                          children: [
                            GestureDetector(
                              onTap: _startNewChat,
                              child: Container(
                                padding: const EdgeInsets.all(8),
                                child: const Icon(
                                  Icons.edit_outlined,
                                  color: Colors.white,
                                  size: 20,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),

                // ── Recherche + filtres ───────────────────────
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      child: Container(
                        height: 40,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          color: Colors.white.withOpacity(0.08),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.12),
                          ),
                        ),
                        child: Row(
                          children: [
                            const SizedBox(width: 12),
                            Icon(
                              Icons.search_rounded,
                              color: Colors.white.withOpacity(0.35),
                              size: 18,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: TextField(
                                controller: _searchController,
                                onChanged: (v) =>
                                    setState(() => _searchQuery = v),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 14,
                                ),
                                decoration: InputDecoration(
                                  hintText: 'Rechercher',
                                  hintStyle: TextStyle(
                                    color: Colors.white.withOpacity(0.35),
                                    fontSize: 14,
                                  ),
                                  border: InputBorder.none,
                                  isDense: true,
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                            if (_searchQuery.isNotEmpty)
                              GestureDetector(
                                onTap: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                                child: Padding(
                                  padding: const EdgeInsets.only(right: 10),
                                  child: Icon(
                                    Icons.close_rounded,
                                    color: Colors.white.withOpacity(0.4),
                                    size: 16,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    SizedBox(
                      height: 48,
                      child: ListView.builder(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        itemCount: 3,
                        itemBuilder: (context, index) {
                          if (index == 0) {
                            // Chip Toutes
                            final isSelected = _selectedFilter == 0;
                            return Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: GestureDetector(
                                onTap: () =>
                                    setState(() => _selectedFilter = 0),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(20),
                                    gradient: isSelected
                                        ? const LinearGradient(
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
                                          )
                                        : null,
                                    color: isSelected
                                        ? null
                                        : Colors.white.withOpacity(0.08),
                                    border: Border.all(
                                      color: isSelected
                                          ? const Color.fromARGB(
                                              255,
                                              107,
                                              151,
                                              227,
                                            ).withOpacity(0.5)
                                          : Colors.white.withOpacity(0.15),
                                    ),
                                  ),
                                  child: Text(
                                    'Toutes',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(
                                        isSelected ? 1.0 : 0.7,
                                      ),
                                      fontSize: 13,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          } else if (index == 1) {
                            // Chip Groupes
                            final isSelected = _selectedFilter == 3;
                            return Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: GestureDetector(
                                onTap: () => setState(
                                  () => _selectedFilter = isSelected ? 0 : 3,
                                ),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(20),
                                    gradient: isSelected
                                        ? const LinearGradient(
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
                                          )
                                        : null,
                                    color: isSelected
                                        ? null
                                        : Colors.white.withOpacity(0.08),
                                    border: Border.all(
                                      color: isSelected
                                          ? const Color.fromARGB(
                                              255,
                                              107,
                                              151,
                                              227,
                                            ).withOpacity(0.5)
                                          : Colors.white.withOpacity(0.15),
                                    ),
                                  ),
                                  child: Text(
                                    'Groupes',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(
                                        isSelected ? 1.0 : 0.7,
                                      ),
                                      fontSize: 13,
                                      fontWeight: isSelected
                                          ? FontWeight.w600
                                          : FontWeight.w400,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          } else if (index == 2) {
                            // Bouton +
                            return Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: GestureDetector(
                                onTap: _createGroup,
                                child: Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: Colors.white.withOpacity(0.10),
                                    border: Border.all(
                                      color: Colors.white.withOpacity(0.2),
                                    ),
                                  ),
                                  child: Icon(
                                    Icons.add_rounded,
                                    color: Colors.white.withOpacity(0.6),
                                    size: 16,
                                  ),
                                ),
                              ),
                            );
                          }
                        },
                      ),
                    ),
                  ],
                ),

                // ── Liste conversations ───────────────────────
                Expanded(
                  child: _isLoading
                      ? _buildConvSkeleton()
                      : _filteredConversations.isEmpty
                      ? Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                _selectedFilter == 1
                                    ? '✅'
                                    : _selectedFilter == 2
                                    ? '⭐'
                                    : _selectedFilter == 3
                                    ? '👥'
                                    : '💬',
                                style: const TextStyle(fontSize: 64),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                _searchQuery.isNotEmpty
                                    ? 'Aucun résultat pour "$_searchQuery"'
                                    : _selectedFilter == 1
                                    ? 'Aucun message non lu'
                                    : _selectedFilter == 2
                                    ? 'Aucune conversation favorite'
                                    : _selectedFilter == 3
                                    ? 'Aucun groupe'
                                    : 'Aucune conversation',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                ),
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 8),
                              if (_searchQuery.isEmpty && _selectedFilter == 0)
                                Text(
                                  'Appuie sur ✏️ pour démarrer',
                                  style: TextStyle(
                                    color: Colors.white.withOpacity(0.5),
                                    fontSize: 15,
                                  ),
                                ),
                            ],
                          ),
                        )
                      : CustomScrollView(
                          slivers: [
                            if (_filteredConversations.any(
                              (c) =>
                                  c['is_pinned'] == true ||
                                  c['is_favorite'] == true,
                            ))
                              SliverToBoxAdapter(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        20,
                                        8,
                                        20,
                                        10,
                                      ),
                                      child: Text(
                                        'Épinglées',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.4),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      height: 100,
                                      child: ListView.separated(
                                        scrollDirection: Axis.horizontal,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 16,
                                        ),
                                        separatorBuilder: (_, __) =>
                                            const SizedBox(width: 10),
                                        itemCount: _filteredConversations
                                            .where(
                                              (c) =>
                                                  c['is_pinned'] == true ||
                                                  c['is_favorite'] == true,
                                            )
                                            .length,
                                        itemBuilder: (_, i) {
                                          final pinnedList =
                                              _filteredConversations
                                                  .where(
                                                    (c) =>
                                                        c['is_pinned'] ==
                                                            true ||
                                                        c['is_favorite'] ==
                                                            true,
                                                  )
                                                  .toList();
                                          final conv = pinnedList[i];
                                          final participants =
                                              _parseParticipants(
                                                conv['participants'],
                                              );
                                          final otherUserId = participants
                                              .firstWhere(
                                                (id) => id != _currentUserId,
                                                orElse: () => '',
                                              );
                                          final name = _convDisplayName(conv);
                                          final unread =
                                              (conv['unread_count'] ?? 0)
                                                  as int;
                                          final isPinned =
                                              conv['is_pinned'] == true;
                                          final convId = conv['id'].toString();
                                          final isOnline =
                                              conv['other_online'] == true;
                                          return GestureDetector(
                                            onTap: () => Navigator.push(
                                              context,
                                              MaterialPageRoute(
                                                builder: (_) => ChatScreen(
                                                  conversationId: convId,
                                                  otherUserName: name,
                                                  otherUserId: otherUserId,
                                                ),
                                              ),
                                            ).then((_) => _loadConversations()),
                                            onLongPress: () =>
                                                _showConvMenu(conv),
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Stack(
                                                  children: [
                                                    Container(
                                                      width: 58,
                                                      height: 58,
                                                      decoration: BoxDecoration(
                                                        shape: BoxShape.circle,
                                                        gradient: LinearGradient(
                                                          colors: isPinned
                                                              ? [
                                                                  const Color(
                                                                    0xFF1A0A00,
                                                                  ),
                                                                  const Color.fromARGB(
                                                                    200,
                                                                    255,
                                                                    159,
                                                                    10,
                                                                  ),
                                                                ]
                                                              : [
                                                                  const Color(
                                                                    0xFF00001A,
                                                                  ),
                                                                  const Color.fromARGB(
                                                                    200,
                                                                    107,
                                                                    151,
                                                                    227,
                                                                  ),
                                                                ],
                                                        ),
                                                        border: Border.all(
                                                          color: isPinned
                                                              ? const Color(
                                                                  0xFFFF9F0A,
                                                                ).withOpacity(
                                                                  0.6,
                                                                )
                                                              : const Color.fromARGB(
                                                                  255,
                                                                  107,
                                                                  151,
                                                                  227,
                                                                ).withOpacity(
                                                                  0.5,
                                                                ),
                                                          width: 1.5,
                                                        ),
                                                      ),
                                                      child: Center(
                                                        child: Text(
                                                          name.isNotEmpty
                                                              ? name[0]
                                                                    .toUpperCase()
                                                              : '?',
                                                          style:
                                                              const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                                fontSize: 22,
                                                              ),
                                                        ),
                                                      ),
                                                    ),
                                                    if (isOnline)
                                                      Positioned(
                                                        bottom: 2,
                                                        right: 2,
                                                        child: Container(
                                                          width: 14,
                                                          height: 14,
                                                          decoration: BoxDecoration(
                                                            shape:
                                                                BoxShape.circle,
                                                            color: const Color(
                                                              0xFF30D158,
                                                            ),
                                                            border: Border.all(
                                                              color:
                                                                  const Color.fromARGB(
                                                                    255,
                                                                    18,
                                                                    18,
                                                                    28,
                                                                  ),
                                                              width: 2,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                    if (unread > 0)
                                                      Positioned(
                                                        top: 0,
                                                        right: 0,
                                                        child: Container(
                                                          width: 18,
                                                          height: 18,
                                                          decoration:
                                                              const BoxDecoration(
                                                                shape: BoxShape
                                                                    .circle,
                                                                color: Color(
                                                                  0xFFFF375F,
                                                                ),
                                                              ),
                                                          child: Center(
                                                            child: Text(
                                                              '$unread',
                                                              style: const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontSize: 10,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
                                                              ),
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                const SizedBox(height: 5),
                                                SizedBox(
                                                  width: 64,
                                                  child: Text(
                                                    name,
                                                    style: const TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    textAlign: TextAlign.center,
                                                    maxLines: 1,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          );
                                        },
                                      ),
                                    ),
                                    const SizedBox(height: 4),
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(
                                        20,
                                        12,
                                        20,
                                        8,
                                      ),
                                      child: Text(
                                        'Toutes les conversations',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.4),
                                          fontSize: 11,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: 1.2,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            SliverList(
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  final allConvs = _filteredConversations
                                      .where(
                                        (c) =>
                                            c['is_pinned'] != true &&
                                            c['is_favorite'] != true,
                                      )
                                      .toList();
                                  if (index >= allConvs.length) return null;
                                  final conv = allConvs[index];
                                  final participants = _parseParticipants(
                                    conv['participants'],
                                  );
                                  final otherUserId = participants.firstWhere(
                                    (id) => id != _currentUserId,
                                    orElse: () => '',
                                  );
                                  final isGroup = conv['is_group'] == true;
                                  final name = _convDisplayName(conv);
                                  final lastMessage =
                                      conv['last_message']?.toString() ?? '';
                                  final unread =
                                      (conv['unread_count'] ?? 0) as int;
                                  final convId = conv['id'].toString();
                                  final isOnline = conv['other_online'] == true;
                                  return GestureDetector(
                                    onTap: () => Navigator.push(
                                      context,
                                      MaterialPageRoute(
                                        builder: (_) => ChatScreen(
                                          conversationId: convId,
                                          otherUserName: name,
                                          otherUserId: otherUserId,
                                        ),
                                      ),
                                    ).then((_) => _loadConversations()),
                                    onLongPress: () => _showConvMenu(conv),
                                    child: Padding(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 16,
                                        vertical: 3,
                                      ),
                                      child: ClipRRect(
                                        borderRadius: BorderRadius.circular(18),
                                        child: BackdropFilter(
                                          filter: ImageFilter.blur(
                                            sigmaX: 20,
                                            sigmaY: 20,
                                          ),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 11,
                                            ),
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(18),
                                              color: Colors.white.withOpacity(
                                                0.05,
                                              ),
                                              border: Border.all(
                                                color: Colors.white.withOpacity(
                                                  unread > 0 ? 0.18 : 0.07,
                                                ),
                                              ),
                                            ),
                                            child: Row(
                                              children: [
                                                Stack(
                                                  children: [
                                                    Container(
                                                      width: 48,
                                                      height: 48,
                                                      decoration: BoxDecoration(
                                                        shape: BoxShape.circle,
                                                        gradient: LinearGradient(
                                                          colors: isGroup
                                                              ? [
                                                                  const Color(
                                                                    0xFF5E5CE6,
                                                                  ),
                                                                  const Color(
                                                                    0xFF1A1A1A,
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
                                                      child: Center(
                                                        child: Text(
                                                          isGroup
                                                              ? '👥'
                                                              : (name.isNotEmpty
                                                                    ? name[0]
                                                                          .toUpperCase()
                                                                    : '?'),
                                                          style: TextStyle(
                                                            color: Colors.white,
                                                            fontWeight:
                                                                FontWeight.w700,
                                                            fontSize: isGroup
                                                                ? 20
                                                                : 18,
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                    if (isOnline)
                                                      Positioned(
                                                        bottom: 1,
                                                        right: 1,
                                                        child: Container(
                                                          width: 13,
                                                          height: 13,
                                                          decoration: BoxDecoration(
                                                            shape:
                                                                BoxShape.circle,
                                                            color: const Color(
                                                              0xFF30D158,
                                                            ),
                                                            border: Border.all(
                                                              color:
                                                                  const Color.fromARGB(
                                                                    255,
                                                                    18,
                                                                    18,
                                                                    28,
                                                                  ),
                                                              width: 2,
                                                            ),
                                                          ),
                                                        ),
                                                      ),
                                                  ],
                                                ),
                                                const SizedBox(width: 13),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      Text(
                                                        name,
                                                        style: TextStyle(
                                                          color: Colors.white,
                                                          fontWeight: unread > 0
                                                              ? FontWeight.w700
                                                              : FontWeight.w500,
                                                          fontSize: 15,
                                                        ),
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        lastMessage.isEmpty
                                                            ? 'Nouvelle conversation'
                                                            : lastMessage,
                                                        style: TextStyle(
                                                          color: unread > 0
                                                              ? Colors.white
                                                                    .withOpacity(
                                                                      0.85,
                                                                    )
                                                              : Colors.white
                                                                    .withOpacity(
                                                                      0.4,
                                                                    ),
                                                          fontSize: 13,
                                                          fontWeight: unread > 0
                                                              ? FontWeight.w500
                                                              : FontWeight.w400,
                                                        ),
                                                        maxLines: 1,
                                                        overflow: TextOverflow
                                                            .ellipsis,
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                if (unread > 0)
                                                  Container(
                                                    width: 22,
                                                    height: 22,
                                                    decoration:
                                                        const BoxDecoration(
                                                          shape:
                                                              BoxShape.circle,
                                                          gradient: LinearGradient(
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
                                                              Color.fromARGB(
                                                                255,
                                                                0,
                                                                0,
                                                                2,
                                                              ),
                                                            ],
                                                            begin: Alignment
                                                                .topLeft,
                                                            end: Alignment
                                                                .bottomRight,
                                                          ),
                                                        ),
                                                    child: Center(
                                                      child: Text(
                                                        '$unread',
                                                        style: const TextStyle(
                                                          color: Colors.white,
                                                          fontSize: 11,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                        ),
                                                      ),
                                                    ),
                                                  )
                                                else
                                                  Icon(
                                                    Icons.chevron_right_rounded,
                                                    color: Colors.white
                                                        .withOpacity(0.2),
                                                    size: 20,
                                                  ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                },
                                childCount: _filteredConversations
                                    .where(
                                      (c) =>
                                          c['is_pinned'] != true &&
                                          c['is_favorite'] != true,
                                    )
                                    .length,
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),

            // Indicateur swipe gauche → settings
            Positioned(
              right: 0,
              top: MediaQuery.of(context).size.height / 2 - 30,
              child: Container(
                width: 4,
                height: 60,
                decoration: BoxDecoration(
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(4),
                  ),
                  color: Colors.white.withOpacity(0.15),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  @override
  void dispose() {
    _realtimeChannel?.unsubscribe();
    _bgController.dispose();
    _pageController.dispose();
    _searchController.dispose();
    super.dispose();
  }
}

// ── ConvMenuAction ────────────────────────────────────────────
class _ConvMenuAction extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;
  final bool isLast;

  const _ConvMenuAction({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
    this.isLast = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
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

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';

class PrivacyScreen extends StatefulWidget {
  const PrivacyScreen({super.key});

  @override
  State<PrivacyScreen> createState() => _PrivacyScreenState();
}

class _PrivacyScreenState extends State<PrivacyScreen> {
  final _supabase = Supabase.instance.client;
  String get _userId => _supabase.auth.currentUser!.id;

  bool _isPrivateAccount = false;
  String _whoCanMessage = 'everyone'; // everyone | followers | nobody
  List<Map<String, dynamic>> _blockedUsers = [];
  bool _isLoading = true;
  bool _isSaving = false;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    try {
      final profile = await _supabase
          .from('profiles')
          .select('is_private, who_can_message')
          .eq('id', _userId)
          .single();

      final blocked = await _supabase
          .from('blocked_users')
          .select('blocked_id')
          .eq('blocker_id', _userId);

      final blockedIds = (blocked as List)
          .map((b) => b['blocked_id'].toString())
          .toList();

      List<Map<String, dynamic>> blockedProfiles = [];
      if (blockedIds.isNotEmpty) {
        final profiles = await _supabase
            .from('profiles')
            .select('id, name, photo_url')
            .inFilter('id', blockedIds);
        blockedProfiles = List<Map<String, dynamic>>.from(profiles);
      }

      if (mounted) {
        setState(() {
          _isPrivateAccount = profile['is_private'] ?? false;
          _whoCanMessage = profile['who_can_message'] ?? 'everyone';
          _blockedUsers = blockedProfiles;
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _savePrivacySettings() async {
    setState(() => _isSaving = true);
    HapticFeedback.lightImpact();
    try {
      await _supabase
          .from('profiles')
          .update({
            'is_private': _isPrivateAccount,
            'who_can_message': _whoCanMessage,
          })
          .eq('id', _userId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Paramètres enregistrés ✓'),
            backgroundColor: const Color(0xFF30D158).withOpacity(0.9),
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
            backgroundColor: Colors.red.withOpacity(0.9),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            margin: const EdgeInsets.all(16),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _unblockUser(String blockedId, String name) async {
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
            'Débloquer $name ?',
            style: const TextStyle(
              color: Colors.white,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: Text(
            '$name pourra à nouveau te contacter.',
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
    try {
      await _supabase
          .from('blocked_users')
          .delete()
          .eq('blocker_id', _userId)
          .eq('blocked_id', blockedId);
      setState(() => _blockedUsers.removeWhere((u) => u['id'] == blockedId));
      HapticFeedback.lightImpact();
    } catch (_) {}
  }

  Future<void> _deleteAccount() async {
    // Étape 1 : confirmation texte
    final ctrl = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: AlertDialog(
          backgroundColor: const Color(0xFF1C1C1E),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
          ),
          title: const Text(
            'Supprimer mon compte',
            style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Cette action est irréversible. Toutes tes données seront supprimées définitivement.',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.6),
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Tape SUPPRIMER pour confirmer :',
                style: TextStyle(
                  color: Colors.white.withOpacity(0.5),
                  fontSize: 13,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: Colors.white.withOpacity(0.07),
                  border: Border.all(color: Colors.white.withOpacity(0.12)),
                ),
                child: TextField(
                  controller: ctrl,
                  style: const TextStyle(color: Colors.white),
                  decoration: const InputDecoration(
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                  ),
                ),
              ),
            ],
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
              onPressed: () => Navigator.pop(context, ctrl.text == 'SUPPRIMER'),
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
      ),
    );

    if (confirmed != true) return;

    try {
      // Supprimer les données du profil
      await _supabase.from('profiles').delete().eq('id', _userId);
      await _supabase.auth.signOut();
      if (mounted) {
        Navigator.of(context, rootNavigator: true).pushAndRemoveUntil(
          MaterialPageRoute(builder: (_) => const _DeletedAccountScreen()),
          (route) => false,
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Erreur : $e'),
            backgroundColor: Colors.red.withOpacity(0.9),
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(14),
            ),
            margin: const EdgeInsets.all(16),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 33, 33, 33),
      body: Column(
        children: [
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
                    'Confidentialité',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                    ),
                  ),
                ],
              ),
            ),
          ),

          Expanded(
            child: _isLoading
                ? const Center(
                    child: CircularProgressIndicator(
                      color: Colors.white,
                      strokeWidth: 2,
                    ),
                  )
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 28, 16, 40),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // ── Compte privé ────────────────────────
                        _SectionTitle(label: 'VISIBILITÉ DU COMPTE'),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                color: Colors.white.withOpacity(0.05),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.1),
                                ),
                              ),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 16,
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(12),
                                      color: const Color(
                                        0xFF64D2FF,
                                      ).withOpacity(0.15),
                                    ),
                                    child: const Icon(
                                      Icons.lock_outline_rounded,
                                      color: Color(0xFF64D2FF),
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 14),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        const Text(
                                          'Compte privé',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 15,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        ),
                                        Text(
                                          _isPrivateAccount
                                              ? 'Seuls tes abonnés voient tes posts'
                                              : 'Tout le monde peut voir tes posts',
                                          style: TextStyle(
                                            color: Colors.white.withOpacity(
                                              0.4,
                                            ),
                                            fontSize: 12,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Switch(
                                    value: _isPrivateAccount,
                                    onChanged: (v) {
                                      HapticFeedback.lightImpact();
                                      setState(() => _isPrivateAccount = v);
                                    },
                                    activeThumbColor: const Color(0xFF64D2FF),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 28),

                        // ── Qui peut envoyer des messages ───────
                        _SectionTitle(label: 'QUI PEUT M\'ÉCRIRE'),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                color: Colors.white.withOpacity(0.05),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.1),
                                ),
                              ),
                              child: Column(
                                children: [
                                  _MessageOption(
                                    icon: Icons.public_rounded,
                                    label: 'Tout le monde',
                                    selected: _whoCanMessage == 'everyone',
                                    color: const Color(0xFF30D158),
                                    onTap: () => setState(
                                      () => _whoCanMessage = 'everyone',
                                    ),
                                    isLast: false,
                                  ),
                                  _MessageOption(
                                    icon: Icons.people_rounded,
                                    label: 'Mes abonnés uniquement',
                                    selected: _whoCanMessage == 'followers',
                                    color: const Color.fromARGB(
                                      255,
                                      107,
                                      151,
                                      227,
                                    ),
                                    onTap: () => setState(
                                      () => _whoCanMessage = 'followers',
                                    ),
                                    isLast: false,
                                  ),
                                  _MessageOption(
                                    icon: Icons.block_rounded,
                                    label: 'Personne',
                                    selected: _whoCanMessage == 'nobody',
                                    color: const Color(0xFFFF375F),
                                    onTap: () => setState(
                                      () => _whoCanMessage = 'nobody',
                                    ),
                                    isLast: true,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 28),

                        // ── Utilisateurs bloqués ────────────────
                        _SectionTitle(label: 'UTILISATEURS BLOQUÉS'),
                        const SizedBox(height: 12),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(20),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(20),
                                color: Colors.white.withOpacity(0.05),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.1),
                                ),
                              ),
                              child: _blockedUsers.isEmpty
                                  ? Padding(
                                      padding: const EdgeInsets.all(24),
                                      child: Column(
                                        children: [
                                          Icon(
                                            Icons.block_rounded,
                                            color: Colors.white.withOpacity(
                                              0.15,
                                            ),
                                            size: 36,
                                          ),
                                          const SizedBox(height: 10),
                                          Text(
                                            'Aucun utilisateur bloqué',
                                            style: TextStyle(
                                              color: Colors.white.withOpacity(
                                                0.35,
                                              ),
                                              fontSize: 14,
                                            ),
                                          ),
                                        ],
                                      ),
                                    )
                                  : Column(
                                      children: _blockedUsers.asMap().entries.map((
                                        entry,
                                      ) {
                                        final i = entry.key;
                                        final user = entry.value;
                                        final isLast =
                                            i == _blockedUsers.length - 1;
                                        final name =
                                            user['name'] ?? 'Utilisateur';
                                        final photo = user['photo_url'];
                                        return Column(
                                          children: [
                                            Padding(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 16,
                                                    vertical: 12,
                                                  ),
                                              child: Row(
                                                children: [
                                                  Container(
                                                    width: 42,
                                                    height: 42,
                                                    decoration: BoxDecoration(
                                                      shape: BoxShape.circle,
                                                      color: Colors.white
                                                          .withOpacity(0.08),
                                                    ),
                                                    child: photo != null
                                                        ? ClipOval(
                                                            child:
                                                                Image.network(
                                                                  photo,
                                                                  fit: BoxFit
                                                                      .cover,
                                                                ),
                                                          )
                                                        : Center(
                                                            child: Text(
                                                              name[0]
                                                                  .toUpperCase(),
                                                              style: const TextStyle(
                                                                color: Colors
                                                                    .white,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w700,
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
                                                        fontSize: 15,
                                                        fontWeight:
                                                            FontWeight.w500,
                                                      ),
                                                    ),
                                                  ),
                                                  GestureDetector(
                                                    onTap: () => _unblockUser(
                                                      user['id'],
                                                      name,
                                                    ),
                                                    child: Container(
                                                      padding:
                                                          const EdgeInsets.symmetric(
                                                            horizontal: 12,
                                                            vertical: 6,
                                                          ),
                                                      decoration: BoxDecoration(
                                                        borderRadius:
                                                            BorderRadius.circular(
                                                              10,
                                                            ),
                                                        color: const Color(
                                                          0xFF30D158,
                                                        ).withOpacity(0.12),
                                                        border: Border.all(
                                                          color: const Color(
                                                            0xFF30D158,
                                                          ).withOpacity(0.3),
                                                        ),
                                                      ),
                                                      child: const Text(
                                                        'Débloquer',
                                                        style: TextStyle(
                                                          color: Color(
                                                            0xFF30D158,
                                                          ),
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.w600,
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (!isLast)
                                              Divider(
                                                color: Colors.white.withOpacity(
                                                  0.07,
                                                ),
                                                height: 1,
                                                indent: 70,
                                              ),
                                          ],
                                        );
                                      }).toList(),
                                    ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 28),

                        // ── Bouton enregistrer ──────────────────
                        GestureDetector(
                          onTap: _isSaving ? null : _savePrivacySettings,
                          child: Container(
                            width: double.infinity,
                            height: 52,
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
                            alignment: Alignment.center,
                            child: _isSaving
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      color: Colors.white,
                                      strokeWidth: 2.5,
                                    ),
                                  )
                                : const Text(
                                    'Enregistrer',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                          ),
                        ),

                        const SizedBox(height: 16),

                        // ── Supprimer le compte ─────────────────
                        GestureDetector(
                          onTap: _deleteAccount,
                          child: Container(
                            width: double.infinity,
                            height: 52,
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              color: const Color(0xFFFF375F).withOpacity(0.08),
                              border: Border.all(
                                color: const Color(0xFFFF375F).withOpacity(0.3),
                              ),
                            ),
                            alignment: Alignment.center,
                            child: const Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.delete_forever_rounded,
                                  color: Color(0xFFFF375F),
                                  size: 18,
                                ),
                                SizedBox(width: 8),
                                Text(
                                  'Supprimer mon compte',
                                  style: TextStyle(
                                    color: Color(0xFFFF375F),
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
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
        ],
      ),
    );
  }
}

class _MessageOption extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final Color color;
  final VoidCallback onTap;
  final bool isLast;
  const _MessageOption({
    required this.icon,
    required this.label,
    required this.selected,
    required this.color,
    required this.onTap,
    required this.isLast,
  });
  @override
  Widget build(BuildContext context) => Column(
    children: [
      GestureDetector(
        onTap: () {
          HapticFeedback.lightImpact();
          onTap();
        },
        child: Container(
          color: Colors.transparent,
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: color.withOpacity(0.15),
                ),
                child: Icon(icon, color: color, size: 20),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
              AnimatedContainer(
                duration: const Duration(milliseconds: 200),
                width: 22,
                height: 22,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: selected ? color : Colors.transparent,
                  border: Border.all(
                    color: selected ? color : Colors.white.withOpacity(0.3),
                    width: 2,
                  ),
                ),
                child: selected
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
      ),
      if (!isLast)
        Divider(color: Colors.white.withOpacity(0.07), height: 1, indent: 74),
    ],
  );
}

class _SectionTitle extends StatelessWidget {
  final String label;
  const _SectionTitle({required this.label});
  @override
  Widget build(BuildContext context) => Text(
    label,
    style: TextStyle(
      color: Colors.white.withOpacity(0.4),
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 1.2,
    ),
  );
}

// Écran affiché après suppression du compte
class _DeletedAccountScreen extends StatelessWidget {
  const _DeletedAccountScreen();
  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: const Color.fromARGB(255, 33, 33, 33),
    body: Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          const Text('👋', style: TextStyle(fontSize: 64)),
          const SizedBox(height: 16),
          const Text(
            'Compte supprimé',
            style: TextStyle(
              color: Colors.white,
              fontSize: 22,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Toutes tes données ont été effacées.',
            style: TextStyle(color: Colors.white.withOpacity(0.4)),
          ),
        ],
      ),
    ),
  );
}

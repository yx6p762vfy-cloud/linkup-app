import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:ui';
import '../../utils/platform_helper.dart';

class CreatorDashboardScreen extends StatefulWidget {
  const CreatorDashboardScreen({super.key});

  @override
  State<CreatorDashboardScreen> createState() => _CreatorDashboardScreenState();
}

class _CreatorDashboardScreenState extends State<CreatorDashboardScreen> {
  final _supabase = Supabase.instance.client;
  String get _userId => _supabase.auth.currentUser!.id;

  Map<String, dynamic>? _profile;
  List<Map<String, dynamic>> _transactions = [];
  bool _isLoading = true;

  // Seuil de retrait : 10€ = 1000 Sparks
  static const int _withdrawThreshold = 1000;

  @override
  void initState() {
    super.initState();
    _loadData();
    _handleConnectReturn();
  }

  void _handleConnectReturn() {
    if (!kIsWeb) return;
    final url = getCurrentUrl();
    if (url.contains('connect=success')) {
      replaceUrl('/');
      Future.delayed(const Duration(milliseconds: 800), () {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text(
                '✅ Compte bancaire configuré ! Tu peux maintenant retirer tes gains.',
              ),
              backgroundColor: const Color(0xFF30D158).withOpacity(0.95),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              margin: const EdgeInsets.all(16),
              duration: const Duration(seconds: 4),
            ),
          );
          _loadData();
        }
      });
    } else if (url.contains('connect=refresh')) {
      replaceUrl('/');
      _startConnectOnboarding();
    }
  }

  Future<void> _loadData() async {
    try {
      final profile = await _supabase
          .from('profiles')
          .select(
            'name, photo_url, sparks_balance, total_earned, stripe_account_id',
          )
          .eq('id', _userId)
          .single();

      final txs = await _supabase
          .from('sparks_transactions')
          .select()
          .eq('user_id', _userId)
          .order('created_at', ascending: false)
          .limit(50);

      if (mounted) {
        setState(() {
          _profile = Map<String, dynamic>.from(profile);
          _transactions = List<Map<String, dynamic>>.from(txs);
          _isLoading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  int get _sparksBalance => (_profile?['sparks_balance'] ?? 0) as int;
  int get _totalEarned => (_profile?['total_earned'] ?? 0) as int;

  // Sparks reçus (type = 'received') = gains créateur
  int get _totalReceived => _transactions
      .where((t) => t['type'] == 'received')
      .fold(0, (sum, t) => sum + ((t['amount'] ?? 0) as int));

  double get _euroValue => _sparksBalance / 100.0;
  bool get _canWithdraw => _sparksBalance >= _withdrawThreshold;

  bool get _hasConnectAccount =>
      (_profile?['stripe_account_id'] ?? '').toString().isNotEmpty;

  Future<void> _startConnectOnboarding() async {
    try {
      final returnUrl = kIsWeb ? getOrigin() : 'linkup://app';
      final response = await _supabase.functions.invoke(
        'create-connect-account',
        body: {'user_id': _userId, 'return_url': returnUrl},
      );
      final url = response.data?['url'];
      if (url != null) {
        openExternalUrl(url);
      } else {
        throw Exception(response.data?['error'] ?? 'Erreur inconnue');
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
  }

  Future<void> _requestPayout() async {
    try {
      final response = await _supabase.functions.invoke(
        'create-payout',
        body: {'user_id': _userId},
      );
      if (response.data?['success'] == true) {
        final amountCents = response.data?['amount_cents'] ?? 0;
        final euros = (amountCents / 100).toStringAsFixed(2);
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text('✅ Virement de $euros € en cours !'),
              backgroundColor: const Color(0xFF30D158).withOpacity(0.95),
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              margin: const EdgeInsets.all(16),
              duration: const Duration(seconds: 4),
            ),
          );
          _loadData();
        }
      } else {
        throw Exception(response.data?['error'] ?? 'Erreur inconnue');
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
  }

  void _showWithdrawSheet() {
    HapticFeedback.mediumImpact();
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (_) => ClipRRect(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 30, sigmaY: 30),
          child: Container(
            padding: EdgeInsets.fromLTRB(
              24,
              20,
              24,
              MediaQuery.of(context).viewInsets.bottom + 40,
            ),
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
                  '💸 Retirer mes gains',
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Virement bancaire via Stripe',
                  style: TextStyle(
                    color: Colors.white.withOpacity(0.4),
                    fontSize: 13,
                  ),
                ),
                const SizedBox(height: 28),

                // Montant disponible
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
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
                  child: Row(
                    children: [
                      const Text('⚡', style: TextStyle(fontSize: 28)),
                      const SizedBox(width: 14),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$_sparksBalance Sparks disponibles',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '≈ ${_euroValue.toStringAsFixed(2)} €',
                            style: TextStyle(
                              color: Colors.white.withOpacity(0.6),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Info commission
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    color: Colors.white.withOpacity(0.04),
                    border: Border.all(color: Colors.white.withOpacity(0.08)),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        color: Colors.white.withOpacity(0.4),
                        size: 16,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'LinkUp prend 30% de commission. Tu recevras ${(_euroValue * 0.7).toStringAsFixed(2)} €.',
                          style: TextStyle(
                            color: Colors.white.withOpacity(0.5),
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 24),

                // Bouton configurer compte si pas encore fait
                if (!_hasConnectAccount) ...[
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                      _startConnectOnboarding();
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 16),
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
                      child: const Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.account_balance_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Configurer mon compte bancaire',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Tu seras redirigé vers Stripe pour configurer ton IBAN',
                    style: TextStyle(
                      color: Colors.white.withOpacity(0.3),
                      fontSize: 11,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ] else ...[
                  // Bouton retrait direct
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                      _requestPayout();
                    },
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        gradient: const LinearGradient(
                          colors: [Color(0xFF30D158), Color(0xFF25A244)],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                      ),
                      child: const Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.send_rounded,
                              color: Colors.white,
                              size: 18,
                            ),
                            SizedBox(width: 8),
                            Text(
                              'Demander le virement',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  GestureDetector(
                    onTap: () {
                      Navigator.pop(context);
                      _startConnectOnboarding();
                    },
                    child: Text(
                      'Modifier mon compte bancaire',
                      style: TextStyle(
                        color: Colors.white.withOpacity(0.3),
                        fontSize: 12,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color.fromARGB(255, 33, 33, 33),
      body: _isLoading
          ? const Center(
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2,
              ),
            )
          : CustomScrollView(
              slivers: [
                // ── AppBar ─────────────────────────────────────
                SliverAppBar(
                  backgroundColor: Colors.transparent,
                  expandedHeight: 0,
                  pinned: true,
                  leading: GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      margin: const EdgeInsets.all(8),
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
                  title: const Text(
                    'Espace Créateur',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  centerTitle: true,
                ),

                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 40),
                    child: Column(
                      children: [
                        // ── Carte solde principal ───────────────
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(24),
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
                                color: const Color.fromARGB(
                                  255,
                                  107,
                                  151,
                                  227,
                                ).withOpacity(0.3),
                                blurRadius: 32,
                                spreadRadius: 2,
                              ),
                            ],
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  const Text(
                                    '⚡',
                                    style: TextStyle(fontSize: 20),
                                  ),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Solde disponible',
                                    style: TextStyle(
                                      color: Colors.white.withOpacity(0.7),
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 12),
                              Text(
                                '$_sparksBalance Sparks',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 32,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                              Text(
                                '≈ ${_euroValue.toStringAsFixed(2)} €',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.6),
                                  fontSize: 16,
                                ),
                              ),
                              const SizedBox(height: 20),
                              GestureDetector(
                                onTap: _canWithdraw
                                    ? _showWithdrawSheet
                                    : () {
                                        HapticFeedback.lightImpact();
                                        if (!_hasConnectAccount) {
                                          _showWithdrawSheet();
                                        } else {
                                          ScaffoldMessenger.of(
                                            context,
                                          ).showSnackBar(
                                            SnackBar(
                                              content: Text(
                                                'Minimum $_withdrawThreshold Sparks (${(_withdrawThreshold / 100).toStringAsFixed(0)} €) pour retirer',
                                              ),
                                              backgroundColor: Colors.white
                                                  .withOpacity(0.15),
                                              behavior:
                                                  SnackBarBehavior.floating,
                                              shape: RoundedRectangleBorder(
                                                borderRadius:
                                                    BorderRadius.circular(14),
                                              ),
                                              margin: const EdgeInsets.all(16),
                                            ),
                                          );
                                        }
                                      },
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 20,
                                    vertical: 12,
                                  ),
                                  decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(14),
                                    color: !_hasConnectAccount
                                        ? const Color.fromARGB(
                                            255,
                                            107,
                                            151,
                                            227,
                                          ).withOpacity(0.2)
                                        : _canWithdraw
                                        ? const Color(0xFF30D158)
                                        : Colors.white.withOpacity(0.15),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        !_hasConnectAccount
                                            ? Icons.account_balance_rounded
                                            : _canWithdraw
                                            ? Icons.send_rounded
                                            : Icons.lock_rounded,
                                        color: Colors.white,
                                        size: 16,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        !_hasConnectAccount
                                            ? 'Configurer mon compte bancaire'
                                            : _canWithdraw
                                            ? 'Retirer mes gains'
                                            : 'Min. $_withdrawThreshold ⚡ pour retirer',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: 16),

                        // ── Stats ────────────────────────────────
                        Row(
                          children: [
                            Expanded(
                              child: _StatCard(
                                icon: Icons.trending_up_rounded,
                                label: 'Total reçu',
                                value: '$_totalReceived ⚡',
                                color: const Color(0xFF30D158),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _StatCard(
                                icon: Icons.people_rounded,
                                label: 'Transactions',
                                value: '${_transactions.length}',
                                color: const Color.fromARGB(255, 107, 151, 227),
                              ),
                            ),
                          ],
                        ),

                        const SizedBox(height: 16),

                        // ── Barre de progression retrait ─────────
                        ClipRRect(
                          borderRadius: BorderRadius.circular(16),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                            child: Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                color: Colors.white.withOpacity(0.05),
                                border: Border.all(
                                  color: Colors.white.withOpacity(0.1),
                                ),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        'Progression vers le retrait',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.6),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const Spacer(),
                                      Text(
                                        '$_sparksBalance / $_withdrawThreshold ⚡',
                                        style: TextStyle(
                                          color: Colors.white.withOpacity(0.6),
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 10),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(4),
                                    child: LinearProgressIndicator(
                                      value:
                                          (_sparksBalance / _withdrawThreshold)
                                              .clamp(0.0, 1.0),
                                      backgroundColor: Colors.white.withOpacity(
                                        0.1,
                                      ),
                                      valueColor: AlwaysStoppedAnimation<Color>(
                                        _canWithdraw
                                            ? const Color(0xFF30D158)
                                            : const Color.fromARGB(
                                                255,
                                                107,
                                                151,
                                                227,
                                              ),
                                      ),
                                      minHeight: 6,
                                    ),
                                  ),
                                  if (!_canWithdraw) ...[
                                    const SizedBox(height: 8),
                                    Text(
                                      'Il te manque ${_withdrawThreshold - _sparksBalance} Sparks',
                                      style: TextStyle(
                                        color: Colors.white.withOpacity(0.35),
                                        fontSize: 11,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: 24),

                        // ── Historique transactions ──────────────
                        Row(
                          children: [
                            Text(
                              'Historique',
                              style: TextStyle(
                                color: Colors.white.withOpacity(0.5),
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.8,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),

                        if (_transactions.isEmpty)
                          Center(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 32),
                              child: Text(
                                'Aucune transaction pour l\'instant',
                                style: TextStyle(
                                  color: Colors.white.withOpacity(0.25),
                                  fontSize: 14,
                                ),
                              ),
                            ),
                          )
                        else
                          ClipRRect(
                            borderRadius: BorderRadius.circular(20),
                            child: BackdropFilter(
                              filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
                              child: Container(
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(20),
                                  color: Colors.white.withOpacity(0.04),
                                  border: Border.all(
                                    color: Colors.white.withOpacity(0.08),
                                  ),
                                ),
                                child: Column(
                                  children: _transactions.asMap().entries.map((
                                    entry,
                                  ) {
                                    final i = entry.key;
                                    final tx = entry.value;
                                    final isLast =
                                        i == _transactions.length - 1;
                                    final amount = (tx['amount'] ?? 0) as int;
                                    final type = tx['type']?.toString() ?? '';
                                    final desc =
                                        tx['description']?.toString() ?? '';
                                    final isEarn =
                                        amount > 0 && type != 'purchase';
                                    final isPurchase = type == 'purchase';

                                    return Column(
                                      children: [
                                        ListTile(
                                          contentPadding:
                                              const EdgeInsets.symmetric(
                                                horizontal: 16,
                                                vertical: 6,
                                              ),
                                          leading: Container(
                                            width: 42,
                                            height: 42,
                                            decoration: BoxDecoration(
                                              borderRadius:
                                                  BorderRadius.circular(13),
                                              color: isPurchase
                                                  ? const Color.fromARGB(
                                                      255,
                                                      107,
                                                      151,
                                                      227,
                                                    ).withOpacity(0.15)
                                                  : isEarn
                                                  ? const Color(
                                                      0xFF30D158,
                                                    ).withOpacity(0.12)
                                                  : const Color(
                                                      0xFFFF375F,
                                                    ).withOpacity(0.12),
                                            ),
                                            child: Icon(
                                              isPurchase
                                                  ? Icons.shopping_bag_rounded
                                                  : isEarn
                                                  ? Icons.arrow_downward_rounded
                                                  : Icons.arrow_upward_rounded,
                                              color: isPurchase
                                                  ? const Color.fromARGB(
                                                      255,
                                                      107,
                                                      151,
                                                      227,
                                                    )
                                                  : isEarn
                                                  ? const Color(0xFF30D158)
                                                  : const Color(0xFFFF375F),
                                              size: 18,
                                            ),
                                          ),
                                          title: Text(
                                            desc.isNotEmpty
                                                ? desc
                                                : _typeLabel(type),
                                            style: const TextStyle(
                                              color: Colors.white,
                                              fontSize: 13,
                                              fontWeight: FontWeight.w500,
                                            ),
                                          ),
                                          subtitle: Text(
                                            _formatDate(
                                              tx['created_at']?.toString(),
                                            ),
                                            style: TextStyle(
                                              color: Colors.white.withOpacity(
                                                0.3,
                                              ),
                                              fontSize: 11,
                                            ),
                                          ),
                                          trailing: Text(
                                            '${isEarn || isPurchase ? '+' : ''}$amount ⚡',
                                            style: TextStyle(
                                              color: isPurchase
                                                  ? const Color.fromARGB(
                                                      255,
                                                      107,
                                                      151,
                                                      227,
                                                    )
                                                  : isEarn
                                                  ? const Color(0xFF30D158)
                                                  : const Color(0xFFFF375F),
                                              fontSize: 14,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        if (!isLast)
                                          Divider(
                                            color: Colors.white.withOpacity(
                                              0.05,
                                            ),
                                            height: 1,
                                            indent: 74,
                                          ),
                                      ],
                                    );
                                  }).toList(),
                                ),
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

  String _typeLabel(String type) {
    switch (type) {
      case 'purchase':
        return 'Achat de Sparks';
      case 'received':
        return 'Sparks reçus';
      case 'sent':
        return 'Sparks envoyés';
      case 'withdrawal':
        return 'Retrait';
      default:
        return type;
    }
  }

  String _formatDate(String? raw) {
    if (raw == null) return '';
    final dt = DateTime.tryParse(raw);
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return "À l'instant";
    if (diff.inHours < 1) return 'Il y a ${diff.inMinutes} min';
    if (diff.inDays < 1) return 'Il y a ${diff.inHours} h';
    if (diff.inDays < 30) return 'Il y a ${diff.inDays} j';
    return '${dt.day}/${dt.month}/${dt.year}';
  }
}

// ── Carte stat ────────────────────────────────────────────────
class _StatCard extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  const _StatCard({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 20, sigmaY: 20),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: Colors.white.withOpacity(0.05),
            border: Border.all(color: Colors.white.withOpacity(0.1)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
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
              const SizedBox(height: 10),
              Text(
                value,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: TextStyle(
                  color: Colors.white.withOpacity(0.4),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}


import 'package:supabase_flutter/supabase_flutter.dart';

class SparksService {
  static final _supabase = Supabase.instance.client;
  static String get _userId => _supabase.auth.currentUser!.id;

  // ── Ajouter des Sparks ──────────────────────────────────────
  static Future<void> earn(int amount, String reason) async {
    try {
      // Récupérer le solde actuel
      final profile = await _supabase
          .from('profiles')
          .select('sparks_balance')
          .eq('id', _userId)
          .single();
      final current = (profile['sparks_balance'] ?? 0) as int;

      // Mettre à jour le solde
      await _supabase
          .from('profiles')
          .update({'sparks_balance': current + amount})
          .eq('id', _userId);

      // Logger la transaction
      await _supabase.from('sparks_transactions').insert({
        'user_id': _userId,
        'amount': amount,
        'type': 'earn',
        'reason': reason,
      });
    } catch (_) {}
  }

  // ── Dépenser des Sparks ─────────────────────────────────────
  static Future<bool> spend(int amount, String reason) async {
    try {
      final profile = await _supabase
          .from('profiles')
          .select('sparks_balance')
          .eq('id', _userId)
          .single();
      final current = (profile['sparks_balance'] ?? 0) as int;
      if (current < amount) return false;

      await _supabase
          .from('profiles')
          .update({'sparks_balance': current - amount})
          .eq('id', _userId);

      await _supabase.from('sparks_transactions').insert({
        'user_id': _userId,
        'amount': -amount,
        'type': 'spend',
        'reason': reason,
      });
      return true;
    } catch (_) {
      return false;
    }
  }

  // ── Mettre à jour la mission du jour ────────────────────────
  static Future<void> updateMission(String field) async {
    try {
      final today = DateTime.now().toIso8601String().substring(0, 10);

      // Récupérer ou créer la mission du jour
      Map<String, dynamic>? mission;
      try {
        final data = await _supabase
            .from('daily_missions')
            .select()
            .eq('user_id', _userId)
            .eq('mission_date', today)
            .single();
        mission = Map<String, dynamic>.from(data);
      } catch (_) {
        // Créer la mission du jour si elle n'existe pas
        final inserted = await _supabase
            .from('daily_missions')
            .insert({'user_id': _userId, 'mission_date': today})
            .select()
            .single();
        mission = Map<String, dynamic>.from(inserted);
      }

      // Marquer le champ si pas déjà fait
      if (mission[field] == true) return;
      await _supabase
          .from('daily_missions')
          .update({field: true})
          .eq('user_id', _userId)
          .eq('mission_date', today);
    } catch (_) {}
  }

  // ── Vérifier et donner le bonus missions ────────────────────
  static Future<int> checkMissionBonus() async {
    try {
      final today = DateTime.now().toIso8601String().substring(0, 10);
      final data = await _supabase
          .from('daily_missions')
          .select()
          .eq('user_id', _userId)
          .eq('mission_date', today)
          .maybeSingle();

      if (data == null) return 0;
      final mission = Map<String, dynamic>.from(data);

      // Si toutes missions complétées et bonus pas encore réclamé
      if (mission['liked_post'] == true &&
          mission['commented_post'] == true &&
          mission['posted_content'] == true &&
          mission['started_conversation'] == true &&
          mission['bonus_claimed'] == false) {
        // Donner 25 Sparks bonus
        await earn(25, 'daily_missions_bonus');
        await _supabase
            .from('daily_missions')
            .update({'bonus_claimed': true, 'sparks_earned': 25})
            .eq('user_id', _userId)
            .eq('mission_date', today);
        return 25;
      }
      return 0;
    } catch (_) {
      return 0;
    }
  }

  // ── Récupérer les missions du jour ──────────────────────────
  static Future<Map<String, dynamic>> getTodayMissions() async {
    try {
      final today = DateTime.now().toIso8601String().substring(0, 10);
      try {
        final data = await _supabase
            .from('daily_missions')
            .select()
            .eq('user_id', _userId)
            .eq('mission_date', today)
            .single();
        return Map<String, dynamic>.from(data);
      } catch (_) {
        return {
          'liked_post': false,
          'commented_post': false,
          'posted_content': false,
          'started_conversation': false,
          'bonus_claimed': false,
        };
      }
    } catch (_) {
      return {
        'liked_post': false,
        'commented_post': false,
        'posted_content': false,
        'bonus_claimed': false,
      };
    }
  }

  // ── Récupérer l'historique des transactions ─────────────────
  static Future<List<Map<String, dynamic>>> getHistory({int limit = 20}) async {
    try {
      final data = await _supabase
          .from('sparks_transactions')
          .select()
          .eq('user_id', _userId)
          .order('created_at', ascending: false)
          .limit(limit);
      final safe = <Map<String, dynamic>>[];
      for (final item in data) {
        safe.add(Map<String, dynamic>.from(item));
      }
      return safe;
    } catch (_) {
      return [];
    }
  }
}

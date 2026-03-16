import 'package:supabase_flutter/supabase_flutter.dart';

class AuthService {
  final SupabaseClient _supabase = Supabase.instance.client;

  // Inscription
  Future<AuthResponse> signUp({
    required String email,
    required String password,
    required String name,
  }) async {
    final response = await _supabase.auth.signUp(
      email: email,
      password: password,
    );

    // Créer le profil dans la table profiles
    if (response.user != null) {
      await _supabase.from('profiles').insert({
        'id': response.user!.id,
        'name': name,
        'email': email,
        'is_online': true,
      });
    }
    return response;
  }

  // Connexion
  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) async {
    final response = await _supabase.auth.signInWithPassword(
      email: email,
      password: password,
    );

    // Mettre à jour le statut en ligne
    if (response.user != null) {
      await _supabase
          .from('profiles')
          .update({'is_online': true})
          .eq('id', response.user!.id);
    }

    return response;
  }

  // Déconnexion
  Future<void> signOut() async {
    final userId = _supabase.auth.currentUser?.id;
    if (userId != null) {
      await _supabase
          .from('profiles')
          .update({
            'is_online': false,
            'last_seen': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', userId);
    }
    await _supabase.auth.signOut();
  }

  // Utilisateur actuel
  User? get currentUser => _supabase.auth.currentUser;

  // Stream de l'état de connexion
  Stream<AuthState> get authStateChanges => _supabase.auth.onAuthStateChange;
}

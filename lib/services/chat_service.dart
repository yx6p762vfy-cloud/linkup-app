import 'package:supabase_flutter/supabase_flutter.dart';
import '../models/message_model.dart';

class ChatService {
  final SupabaseClient _supabase = Supabase.instance.client;

  // Envoyer un message
  Future<void> sendMessage({
    required String conversationId,
    required String senderId,
    required String content,
    String type = 'text',
    String? mediaUrl,
  }) async {
    try {
      final result = await _supabase.from('messages').insert({
        'conversation_id': conversationId,
        'sender_id': senderId,
        'content': content,
        'type': type,
        'is_read': false,
        'reactions': {},
      }).select();

      print('Message envoyé: $result');

      await _supabase
          .from('conversations')
          .update({'last_message': content, 'last_message_sender_id': senderId})
          .eq('id', conversationId);
    } catch (e) {
      print('Erreur envoi message: $e');
    }
  }

  // Stream des messages en temps réel
  Stream<List<MessageModel>> getMessages(String conversationId) {
    return _supabase
        .from('messages')
        .stream(primaryKey: ['id'])
        .eq('conversation_id', conversationId)
        .map(
          (data) =>
              data.map((m) => MessageModel.fromMap(m)).toList()
                ..sort((a, b) => a.createdAt.compareTo(b.createdAt)),
        );
  }

  // Créer ou récupérer une conversation entre 2 utilisateurs

  Future<String> getOrCreateConversation(String userId1, String userId2) async {
    final all = await _supabase.from('conversations').select();

    for (final conv in all) {
      List<String> participants = [];

      // Gérer les deux formats possibles
      if (conv['participants'] is List) {
        participants = List<String>.from(conv['participants']);
      } else if (conv['participants'] is String) {
        final str = conv['participants'] as String;
        participants = str
            .replaceAll('[', '')
            .replaceAll(']', '')
            .replaceAll('"', '')
            .split(',')
            .map((e) => e.trim())
            .toList();
      }

      if (participants.contains(userId1) && participants.contains(userId2)) {
        return conv['id'];
      }
    }

    final newConv = await _supabase
        .from('conversations')
        .insert({
          'participants': [userId1, userId2],
          'last_message': '',
        })
        .select()
        .single();

    return newConv['id'];
  }

  // Stream des conversations de l'utilisateur
  Stream<List<Map<String, dynamic>>> getConversations(String userId) {
    return _supabase
        .from('conversations')
        .stream(primaryKey: ['id'])
        .order('last_message_time', ascending: false)
        .map(
          (data) => data
              .where((c) => (c['participants'] as List).contains(userId))
              .toList(),
        );
  }

  // Marquer les messages comme lus
  Future<void> markAsRead(String conversationId, String userId) async {
    await _supabase
        .from('messages')
        .update({'is_read': true})
        .eq('conversation_id', conversationId)
        .neq('sender_id', userId);
  }

  // Ajouter une réaction
  Future<void> addReaction(
    String messageId,
    String userId,
    String emoji,
  ) async {
    final message = await _supabase
        .from('messages')
        .select()
        .eq('id', messageId)
        .single();

    final reactions = Map<String, String>.from(message['reactions'] ?? {});
    reactions[userId] = emoji;

    await _supabase
        .from('messages')
        .update({'reactions': reactions})
        .eq('id', messageId);
  }
}

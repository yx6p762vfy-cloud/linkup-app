class MessageModel {
  final String id;
  final String conversationId;
  final String senderId;
  final String content;
  final String type;
  final String? mediaUrl;
  final bool isRead;
  final bool isEdited;
  final bool isDeleted;
  final String? replyToId;
  final String? replyPreview;
  final String? storyMediaUrl;
  final String? storyType;
  final Map<String, String> reactions;
  final DateTime createdAt;
  // Nouveaux champs
  final String? fileName;
  final int? fileSize;
  final double? latitude;
  final double? longitude;
  final String? sharedUserId;
  final String? sharedUserName;
  final String? sharedUserPhoto;

  MessageModel({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.content,
    required this.type,
    this.mediaUrl,
    required this.isRead,
    this.isEdited = false,
    this.isDeleted = false,
    this.replyToId,
    this.replyPreview,
    this.storyMediaUrl,
    this.storyType,
    required this.reactions,
    required this.createdAt,
    this.fileName,
    this.fileSize,
    this.latitude,
    this.longitude,
    this.sharedUserId,
    this.sharedUserName,
    this.sharedUserPhoto,
  });

  factory MessageModel.fromMap(Map<String, dynamic> map) {
    return MessageModel(
      id: map['id']?.toString() ?? '',
      conversationId: map['conversation_id']?.toString() ?? '',
      senderId: map['sender_id']?.toString() ?? '',
      content: map['content']?.toString() ?? '',
      type: map['type']?.toString() ?? 'text',
      mediaUrl: map['media_url']?.toString(),
      isRead: map['is_read'] == true,
      isEdited: map['is_edited'] == true,
      isDeleted: map['is_deleted'] == true,
      replyToId: map['reply_to_id']?.toString(),
      replyPreview: map['reply_preview']?.toString(),
      storyMediaUrl: map['story_media_url']?.toString(),
      storyType: map['story_type']?.toString(),
      reactions: map['reactions'] is Map
          ? Map<String, String>.from(
              (map['reactions'] as Map).map(
                (k, v) => MapEntry(k.toString(), v.toString()),
              ),
            )
          : {},
      createdAt: map['created_at'] != null
          ? () {
              String raw = map['created_at'].toString();
              if (!raw.endsWith('Z') && !raw.contains('+')) raw += 'Z';
              return DateTime.tryParse(raw)?.toLocal() ?? DateTime.now();
            }()
          : DateTime.now(),
      fileName: map['file_name']?.toString(),
      fileSize: map['file_size'] as int?,
      latitude: map['latitude'] != null
          ? (map['latitude'] as num).toDouble()
          : null,
      longitude: map['longitude'] != null
          ? (map['longitude'] as num).toDouble()
          : null,
      sharedUserId: map['shared_user_id']?.toString(),
      sharedUserName: map['shared_user_name']?.toString(),
      sharedUserPhoto: map['shared_user_photo']?.toString(),
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'conversation_id': conversationId,
      'sender_id': senderId,
      'content': content,
      'type': type,
      'media_url': mediaUrl,
      'is_read': isRead,
      'is_edited': isEdited,
      'is_deleted': isDeleted,
      'reply_to_id': replyToId,
      'reply_preview': replyPreview,
      'story_media_url': storyMediaUrl,
      'story_type': storyType,
      'reactions': reactions,
      if (fileName != null) 'file_name': fileName,
      if (fileSize != null) 'file_size': fileSize,
      if (latitude != null) 'latitude': latitude,
      if (longitude != null) 'longitude': longitude,
      if (sharedUserId != null) 'shared_user_id': sharedUserId,
      if (sharedUserName != null) 'shared_user_name': sharedUserName,
      if (sharedUserPhoto != null) 'shared_user_photo': sharedUserPhoto,
    };
  }
}

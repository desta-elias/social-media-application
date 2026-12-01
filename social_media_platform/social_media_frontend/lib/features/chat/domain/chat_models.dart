enum ConversationType {
  direct,
  group;

  static ConversationType fromString(String? raw) {
    switch (raw?.toUpperCase()) {
      case 'GROUP':
        return ConversationType.group;
      default:
        return ConversationType.direct;
    }
  }
}

enum ChatMessageType {
  text,
  image,
  video,
  file,
  postShare,
  system;

  String get apiValue {
    switch (this) {
      case ChatMessageType.text:
        return 'TEXT';
      case ChatMessageType.image:
        return 'IMAGE';
      case ChatMessageType.video:
        return 'VIDEO';
      case ChatMessageType.file:
        return 'FILE';
      case ChatMessageType.postShare:
        return 'POST_SHARE';
      case ChatMessageType.system:
        return 'SYSTEM';
    }
  }

  static ChatMessageType fromString(String? raw) {
    switch (raw?.toUpperCase()) {
      case 'IMAGE':
        return ChatMessageType.image;
      case 'VIDEO':
        return ChatMessageType.video;
      case 'FILE':
        return ChatMessageType.file;
      case 'POST_SHARE':
        return ChatMessageType.postShare;
      case 'SYSTEM':
        return ChatMessageType.system;
      default:
        return ChatMessageType.text;
    }
  }
}

enum ChatMessageStatus {
  sending,
  sent,
  delivered,
  read,
  failed;

  static ChatMessageStatus fromString(String? raw) {
    switch (raw?.toUpperCase()) {
      case 'DELIVERED':
        return ChatMessageStatus.delivered;
      case 'READ':
        return ChatMessageStatus.read;
      case 'SENDING':
        return ChatMessageStatus.sending;
      case 'FAILED':
        return ChatMessageStatus.failed;
      default:
        return ChatMessageStatus.sent;
    }
  }
}

enum ChatAttachmentMediaType {
  image,
  video,
  file;

  static ChatAttachmentMediaType fromString(String? raw) {
    switch (raw?.toUpperCase()) {
      case 'IMAGE':
        return ChatAttachmentMediaType.image;
      case 'VIDEO':
        return ChatAttachmentMediaType.video;
      default:
        return ChatAttachmentMediaType.file;
    }
  }
}

class ChatUserModel {
  const ChatUserModel({
    required this.id,
    required this.username,
    required this.fullName,
    this.avatarUrl,
    this.isOnline = false,
    this.lastSeenAt,
  });

  final String id;
  final String username;
  final String fullName;
  final String? avatarUrl;
  final bool isOnline;
  final DateTime? lastSeenAt;

  ChatUserModel copyWith({
    bool? isOnline,
    DateTime? lastSeenAt,
    bool clearLastSeen = false,
  }) {
    return ChatUserModel(
      id: id,
      username: username,
      fullName: fullName,
      avatarUrl: avatarUrl,
      isOnline: isOnline ?? this.isOnline,
      lastSeenAt: clearLastSeen ? null : (lastSeenAt ?? this.lastSeenAt),
    );
  }

  factory ChatUserModel.fromJson(Map<String, dynamic> json) {
    return ChatUserModel(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? 'unknown').toString(),
      fullName: (json['fullName'] ?? json['username'] ?? 'User').toString(),
      avatarUrl: json['avatarUrl'] as String?,
      isOnline: json['isOnline'] as bool? ?? false,
      lastSeenAt: json['lastSeenAt'] != null
          ? DateTime.tryParse(json['lastSeenAt'].toString())
          : null,
    );
  }
}

class MessageAttachmentModel {
  const MessageAttachmentModel({
    required this.id,
    required this.mediaType,
    required this.mediaUrl,
    this.thumbnailUrl,
    required this.fileName,
    required this.fileSize,
    required this.mimeType,
    required this.createdAt,
  });

  final String id;
  final ChatAttachmentMediaType mediaType;
  final String mediaUrl;
  final String? thumbnailUrl;
  final String fileName;
  final int fileSize;
  final String mimeType;
  final DateTime createdAt;

  factory MessageAttachmentModel.fromJson(Map<String, dynamic> json) {
    return MessageAttachmentModel(
      id: (json['id'] ?? '').toString(),
      mediaType:
          ChatAttachmentMediaType.fromString(json['mediaType']?.toString()),
      mediaUrl: (json['mediaUrl'] ?? '').toString(),
      thumbnailUrl: json['thumbnailUrl'] as String?,
      fileName: (json['fileName'] ?? 'file').toString(),
      fileSize: (json['fileSize'] as num?)?.toInt() ?? 0,
      mimeType: (json['mimeType'] ?? 'application/octet-stream').toString(),
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

class MessageReactionModel {
  const MessageReactionModel({
    required this.emoji,
    required this.count,
    required this.reactedByMe,
    required this.userIds,
  });

  final String emoji;
  final int count;
  final bool reactedByMe;
  final List<String> userIds;

  factory MessageReactionModel.fromJson(
    Map<String, dynamic> json, {
    String? currentUserId,
  }) {
    final ids = (json['userIds'] as List<dynamic>? ?? const [])
        .map((e) => e.toString())
        .toList();
    final byMe = currentUserId != null
        ? ids.contains(currentUserId)
        : (json['reactedByMe'] as bool? ?? false);
    return MessageReactionModel(
      emoji: (json['emoji'] ?? '').toString(),
      count: (json['count'] as num?)?.toInt() ?? ids.length,
      reactedByMe: byMe,
      userIds: ids,
    );
  }
}

class ReplyMessagePreviewModel {
  const ReplyMessagePreviewModel({
    required this.id,
    required this.senderId,
    required this.senderUsername,
    required this.type,
    this.content,
    required this.isDeleted,
  });

  final String id;
  final String senderId;
  final String senderUsername;
  final ChatMessageType type;
  final String? content;
  final bool isDeleted;

  factory ReplyMessagePreviewModel.fromJson(Map<String, dynamic> json) {
    return ReplyMessagePreviewModel(
      id: (json['id'] ?? '').toString(),
      senderId: (json['senderId'] ?? '').toString(),
      senderUsername: (json['senderUsername'] ?? 'user').toString(),
      type: ChatMessageType.fromString(json['type']?.toString()),
      content: json['content'] as String?,
      isDeleted: json['isDeleted'] as bool? ?? false,
    );
  }
}

class SharedPostPreviewModel {
  const SharedPostPreviewModel({
    required this.id,
    required this.available,
    this.caption,
    this.authorId,
    this.authorUsername,
    this.authorFullName,
    this.authorAvatarUrl,
    this.thumbnailUrl,
    this.mediaCount = 0,
  });

  final String id;
  final bool available;
  final String? caption;
  final String? authorId;
  final String? authorUsername;
  final String? authorFullName;
  final String? authorAvatarUrl;
  final String? thumbnailUrl;
  final int mediaCount;

  factory SharedPostPreviewModel.fromJson(Map<String, dynamic> json) {
    return SharedPostPreviewModel(
      id: (json['id'] ?? '').toString(),
      available: json['available'] as bool? ?? false,
      caption: json['caption'] as String?,
      authorId: json['authorId'] as String?,
      authorUsername: json['authorUsername'] as String?,
      authorFullName: json['authorFullName'] as String?,
      authorAvatarUrl: json['authorAvatarUrl'] as String?,
      thumbnailUrl: json['thumbnailUrl'] as String?,
      mediaCount: (json['mediaCount'] as num?)?.toInt() ?? 0,
    );
  }
}

class ChatMessageModel {
  const ChatMessageModel({
    required this.id,
    required this.conversationId,
    required this.senderId,
    required this.sender,
    this.clientMessageId,
    required this.type,
    this.content,
    required this.status,
    this.deliveredAt,
    this.readAt,
    required this.isDeleted,
    this.editedAt,
    this.deletedAt,
    required this.createdAt,
    required this.updatedAt,
    this.replyToMessageId,
    this.replyTo,
    this.sharedPostId,
    this.sharedPost,
    this.attachments = const [],
    this.reactions = const [],
  });

  final String id;
  final String conversationId;
  final String senderId;
  final ChatUserModel sender;
  final String? clientMessageId;
  final ChatMessageType type;
  final String? content;
  final ChatMessageStatus status;
  final DateTime? deliveredAt;
  final DateTime? readAt;
  final bool isDeleted;
  final DateTime? editedAt;
  final DateTime? deletedAt;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String? replyToMessageId;
  final ReplyMessagePreviewModel? replyTo;
  final String? sharedPostId;
  final SharedPostPreviewModel? sharedPost;
  final List<MessageAttachmentModel> attachments;
  final List<MessageReactionModel> reactions;

  bool get isEdited => editedAt != null && !isDeleted;

  ChatMessageModel copyWith({
    String? content,
    ChatMessageStatus? status,
    DateTime? deliveredAt,
    DateTime? readAt,
    bool? isDeleted,
    DateTime? editedAt,
    DateTime? deletedAt,
    List<MessageReactionModel>? reactions,
  }) {
    return ChatMessageModel(
      id: id,
      conversationId: conversationId,
      senderId: senderId,
      sender: sender,
      clientMessageId: clientMessageId,
      type: type,
      content: isDeleted == true ? null : (content ?? this.content),
      status: status ?? this.status,
      deliveredAt: deliveredAt ?? this.deliveredAt,
      readAt: readAt ?? this.readAt,
      isDeleted: isDeleted ?? this.isDeleted,
      editedAt: editedAt ?? this.editedAt,
      deletedAt: deletedAt ?? this.deletedAt,
      createdAt: createdAt,
      updatedAt: updatedAt,
      replyToMessageId: replyToMessageId,
      replyTo: replyTo,
      sharedPostId: isDeleted == true ? null : sharedPostId,
      sharedPost: isDeleted == true ? null : sharedPost,
      attachments: isDeleted == true ? const [] : attachments,
      reactions: reactions ?? this.reactions,
    );
  }

  factory ChatMessageModel.fromJson(
    Map<String, dynamic> json, {
    String? currentUserId,
  }) {
    final senderMap = json['sender'] is Map<String, dynamic>
        ? json['sender'] as Map<String, dynamic>
        : <String, dynamic>{'id': json['senderId']};

    return ChatMessageModel(
      id: (json['id'] ?? '').toString(),
      conversationId: (json['conversationId'] ?? '').toString(),
      senderId: (json['senderId'] ?? '').toString(),
      sender: ChatUserModel.fromJson(senderMap),
      clientMessageId: json['clientMessageId'] as String?,
      type: ChatMessageType.fromString(json['type']?.toString()),
      content: json['content'] as String?,
      status: ChatMessageStatus.fromString(json['status']?.toString()),
      deliveredAt: json['deliveredAt'] != null
          ? DateTime.tryParse(json['deliveredAt'].toString())
          : null,
      readAt: json['readAt'] != null
          ? DateTime.tryParse(json['readAt'].toString())
          : null,
      isDeleted: json['isDeleted'] as bool? ?? json['deletedAt'] != null,
      editedAt: json['editedAt'] != null
          ? DateTime.tryParse(json['editedAt'].toString())
          : null,
      deletedAt: json['deletedAt'] != null
          ? DateTime.tryParse(json['deletedAt'].toString())
          : null,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
          DateTime.now(),
      replyToMessageId: json['replyToMessageId'] as String?,
      replyTo: json['replyTo'] is Map<String, dynamic>
          ? ReplyMessagePreviewModel.fromJson(
              json['replyTo'] as Map<String, dynamic>,
            )
          : null,
      sharedPostId: json['sharedPostId'] as String?,
      sharedPost: json['sharedPost'] is Map<String, dynamic>
          ? SharedPostPreviewModel.fromJson(
              json['sharedPost'] as Map<String, dynamic>,
            )
          : null,
      attachments: (json['attachments'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(MessageAttachmentModel.fromJson)
          .toList(),
      reactions: (json['reactions'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(
            (r) => MessageReactionModel.fromJson(
              r,
              currentUserId: currentUserId,
            ),
          )
          .toList(),
    );
  }
}

class ConversationModel {
  const ConversationModel({
    required this.id,
    required this.type,
    this.title,
    this.imageUrl,
    this.otherParticipant,
    this.participants = const [],
    this.lastMessage,
    this.unreadCount = 0,
    this.isMuted = false,
    this.isArchived = false,
    this.lastReadMessageId,
    this.lastReadAt,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final ConversationType type;
  final String? title;
  final String? imageUrl;
  final ChatUserModel? otherParticipant;
  final List<ChatUserModel> participants;
  final ChatMessageModel? lastMessage;
  final int unreadCount;
  final bool isMuted;
  final bool isArchived;
  final String? lastReadMessageId;
  final DateTime? lastReadAt;
  final DateTime createdAt;
  final DateTime updatedAt;

  String get displayTitle {
    if (title != null && title!.trim().isNotEmpty) {
      return title!;
    }
    return otherParticipant?.fullName ?? 'Conversation';
  }

  String? get displayAvatarUrl =>
      imageUrl ?? otherParticipant?.avatarUrl;

  ConversationModel copyWith({
    ChatUserModel? otherParticipant,
    ChatMessageModel? lastMessage,
    int? unreadCount,
    bool? isMuted,
    bool? isArchived,
    DateTime? updatedAt,
  }) {
    return ConversationModel(
      id: id,
      type: type,
      title: title,
      imageUrl: imageUrl,
      otherParticipant: otherParticipant ?? this.otherParticipant,
      participants: participants,
      lastMessage: lastMessage ?? this.lastMessage,
      unreadCount: unreadCount ?? this.unreadCount,
      isMuted: isMuted ?? this.isMuted,
      isArchived: isArchived ?? this.isArchived,
      lastReadMessageId: lastReadMessageId,
      lastReadAt: lastReadAt,
      createdAt: createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  factory ConversationModel.fromJson(
    Map<String, dynamic> json, {
    String? currentUserId,
  }) {
    return ConversationModel(
      id: (json['id'] ?? '').toString(),
      type: ConversationType.fromString(json['type']?.toString()),
      title: json['title'] as String?,
      imageUrl: json['imageUrl'] as String?,
      otherParticipant: json['otherParticipant'] is Map<String, dynamic>
          ? ChatUserModel.fromJson(
              json['otherParticipant'] as Map<String, dynamic>,
            )
          : null,
      participants: (json['participants'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(ChatUserModel.fromJson)
          .toList(),
      lastMessage: json['lastMessage'] is Map<String, dynamic>
          ? ChatMessageModel.fromJson(
              json['lastMessage'] as Map<String, dynamic>,
              currentUserId: currentUserId,
            )
          : null,
      unreadCount: (json['unreadCount'] as num?)?.toInt() ?? 0,
      isMuted: json['isMuted'] as bool? ?? false,
      isArchived: json['isArchived'] as bool? ?? false,
      lastReadMessageId: json['lastReadMessageId'] as String?,
      lastReadAt: json['lastReadAt'] != null
          ? DateTime.tryParse(json['lastReadAt'].toString())
          : null,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      updatedAt: DateTime.tryParse(json['updatedAt']?.toString() ?? '') ??
          DateTime.now(),
    );
  }
}

class PaginatedConversationsResult {
  const PaginatedConversationsResult({
    required this.items,
    required this.page,
    required this.totalPages,
    required this.total,
  });

  final List<ConversationModel> items;
  final int page;
  final int totalPages;
  final int total;

  bool get hasMore => page < totalPages;
}

class PaginatedMessagesResult {
  const PaginatedMessagesResult({
    required this.items,
    this.nextCursor,
    required this.hasMore,
  });

  final List<ChatMessageModel> items;
  final String? nextCursor;
  final bool hasMore;
}

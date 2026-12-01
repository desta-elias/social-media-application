enum NotificationType {
  newFollow,
  followRequest,
  followRequestAccepted,
  postLike,
  postComment,
  commentReply,
  newMessage,
  unknown;

  static NotificationType fromString(String? raw) {
    switch (raw?.toUpperCase()) {
      case 'NEW_FOLLOW':
        return NotificationType.newFollow;
      case 'FOLLOW_REQUEST':
        return NotificationType.followRequest;
      case 'FOLLOW_REQUEST_ACCEPTED':
        return NotificationType.followRequestAccepted;
      case 'POST_LIKE':
        return NotificationType.postLike;
      case 'POST_COMMENT':
        return NotificationType.postComment;
      case 'COMMENT_REPLY':
        return NotificationType.commentReply;
      case 'NEW_MESSAGE':
        return NotificationType.newMessage;
      default:
        return NotificationType.unknown;
    }
  }
}

class NotificationActorModel {
  const NotificationActorModel({
    required this.id,
    required this.username,
    required this.fullName,
    this.avatarUrl,
  });

  final String id;
  final String username;
  final String fullName;
  final String? avatarUrl;

  factory NotificationActorModel.fromJson(Map<String, dynamic> json) {
    return NotificationActorModel(
      id: (json['id'] ?? '').toString(),
      username: (json['username'] ?? '').toString(),
      fullName: (json['fullName'] ?? json['username'] ?? 'User').toString(),
      avatarUrl: json['avatarUrl'] as String?,
    );
  }
}

class NotificationModel {
  const NotificationModel({
    required this.id,
    required this.type,
    this.entityId,
    this.message,
    required this.isRead,
    required this.createdAt,
    this.actor,
  });

  final String id;
  final NotificationType type;
  final String? entityId;
  final String? message;
  final bool isRead;
  final DateTime createdAt;
  final NotificationActorModel? actor;

  NotificationModel copyWith({bool? isRead}) {
    return NotificationModel(
      id: id,
      type: type,
      entityId: entityId,
      message: message,
      isRead: isRead ?? this.isRead,
      createdAt: createdAt,
      actor: actor,
    );
  }

  factory NotificationModel.fromJson(Map<String, dynamic> json) {
    return NotificationModel(
      id: (json['id'] ?? '').toString(),
      type: NotificationType.fromString(json['type']?.toString()),
      entityId: json['entityId'] as String?,
      message: json['message'] as String?,
      isRead: json['isRead'] as bool? ?? false,
      createdAt: DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      actor: json['actor'] is Map<String, dynamic>
          ? NotificationActorModel.fromJson(
              json['actor'] as Map<String, dynamic>,
            )
          : null,
    );
  }
}

class PaginatedNotificationsResult {
  const PaginatedNotificationsResult({
    required this.items,
    required this.page,
    required this.totalPages,
    required this.total,
  });

  final List<NotificationModel> items;
  final int page;
  final int totalPages;
  final int total;

  bool get hasMore => page < totalPages;
}

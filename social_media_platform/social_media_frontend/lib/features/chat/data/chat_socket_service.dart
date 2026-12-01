import 'dart:async';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../../../core/config/app_config.dart';
import '../domain/chat_models.dart';

class TypingEventPayload {
  const TypingEventPayload({
    required this.conversationId,
    required this.userId,
  });

  final String conversationId;
  final String userId;
}

class PresenceEventPayload {
  const PresenceEventPayload({
    required this.userId,
    required this.isOnline,
    this.lastSeenAt,
  });

  final String userId;
  final bool isOnline;
  final DateTime? lastSeenAt;
}

class DeliveryReceiptEvent {
  const DeliveryReceiptEvent({
    required this.conversationId,
    required this.recipientId,
    required this.updatedMessageIds,
    this.deliveredAt,
  });

  final String conversationId;
  final String recipientId;
  final List<String> updatedMessageIds;
  final DateTime? deliveredAt;
}

class ReadReceiptEvent {
  const ReadReceiptEvent({
    required this.conversationId,
    required this.readerId,
    this.lastReadMessageId,
    required this.updatedMessageIds,
    this.readAt,
  });

  final String conversationId;
  final String readerId;
  final String? lastReadMessageId;
  final List<String> updatedMessageIds;
  final DateTime? readAt;
}

class MessageDeletedEvent {
  const MessageDeletedEvent({
    required this.id,
    required this.conversationId,
    this.deletedAt,
  });

  final String id;
  final String conversationId;
  final DateTime? deletedAt;
}

class ReactionUpdatedEvent {
  const ReactionUpdatedEvent({
    required this.conversationId,
    required this.messageId,
    required this.reactions,
  });

  final String conversationId;
  final String messageId;
  final List<MessageReactionModel> reactions;
}

/// Manages a single shared Socket.IO connection for the active authenticated user.
class ChatSocketService {
  io.Socket? _socket;
  String? _activeToken;
  String? _currentUserId;
  bool _hasConnectedBefore = false;

  final _connectedController = StreamController<bool>.broadcast();
  final _reconnectedController = StreamController<void>.broadcast();
  final _messageNewController = StreamController<ChatMessageModel>.broadcast();
  final _messageUpdatedController =
      StreamController<ChatMessageModel>.broadcast();
  final _messageDeletedController =
      StreamController<MessageDeletedEvent>.broadcast();
  final _messageDeliveredController =
      StreamController<DeliveryReceiptEvent>.broadcast();
  final _messageReadController = StreamController<ReadReceiptEvent>.broadcast();
  final _reactionUpdatedController =
      StreamController<ReactionUpdatedEvent>.broadcast();
  final _typingStartController =
      StreamController<TypingEventPayload>.broadcast();
  final _typingStopController =
      StreamController<TypingEventPayload>.broadcast();
  final _presenceController =
      StreamController<PresenceEventPayload>.broadcast();

  Stream<bool> get connectionStream => _connectedController.stream;
  Stream<void> get onReconnected => _reconnectedController.stream;
  Stream<ChatMessageModel> get onMessageNew => _messageNewController.stream;
  Stream<ChatMessageModel> get onMessageUpdated =>
      _messageUpdatedController.stream;
  Stream<MessageDeletedEvent> get onMessageDeleted =>
      _messageDeletedController.stream;
  Stream<DeliveryReceiptEvent> get onMessageDelivered =>
      _messageDeliveredController.stream;
  Stream<ReadReceiptEvent> get onMessageRead => _messageReadController.stream;
  Stream<ReactionUpdatedEvent> get onReactionUpdated =>
      _reactionUpdatedController.stream;
  Stream<TypingEventPayload> get onTypingStart => _typingStartController.stream;
  Stream<TypingEventPayload> get onTypingStop => _typingStopController.stream;
  Stream<PresenceEventPayload> get onPresenceChanged =>
      _presenceController.stream;

  bool get isConnected => _socket?.connected ?? false;

  void connect({
    required String accessToken,
    required String currentUserId,
  }) {
    if (_socket != null &&
        _activeToken == accessToken &&
        _currentUserId == currentUserId) {
      if (!(_socket?.connected ?? false)) {
        _socket?.connect();
      }
      return;
    }

    disconnect();
    _activeToken = accessToken;
    _currentUserId = currentUserId;
    _hasConnectedBefore = false;

    final socket = io.io(
      AppConfig.socketBaseUrl,
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': accessToken})
          .enableAutoConnect()
          .enableReconnection()
          .setReconnectionDelay(1000)
          .setReconnectionDelayMax(8000)
          .build(),
    );

    socket.onConnect((_) {
      _connectedController.add(true);
      if (_hasConnectedBefore) {
        _reconnectedController.add(null);
      }
      _hasConnectedBefore = true;
    });

    socket.onDisconnect((_) {
      _connectedController.add(false);
    });

    socket.on('message:new', (raw) {
      if (raw is Map<String, dynamic>) {
        _messageNewController.add(
          ChatMessageModel.fromJson(raw, currentUserId: _currentUserId),
        );
      } else if (raw is Map) {
        _messageNewController.add(
          ChatMessageModel.fromJson(
            Map<String, dynamic>.from(raw),
            currentUserId: _currentUserId,
          ),
        );
      }
    });

    socket.on('message:updated', (raw) {
      if (raw is Map) {
        _messageUpdatedController.add(
          ChatMessageModel.fromJson(
            Map<String, dynamic>.from(raw),
            currentUserId: _currentUserId,
          ),
        );
      }
    });

    socket.on('message:deleted', (raw) {
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        _messageDeletedController.add(
          MessageDeletedEvent(
            id: (map['id'] ?? '').toString(),
            conversationId: (map['conversationId'] ?? '').toString(),
            deletedAt: map['deletedAt'] != null
                ? DateTime.tryParse(map['deletedAt'].toString())
                : null,
          ),
        );
      }
    });

    socket.on('message:delivered', (raw) {
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        _messageDeliveredController.add(
          DeliveryReceiptEvent(
            conversationId: (map['conversationId'] ?? '').toString(),
            recipientId: (map['recipientId'] ?? '').toString(),
            updatedMessageIds: (map['updatedMessageIds'] as List<dynamic>? ??
                    const [])
                .map((e) => e.toString())
                .toList(),
            deliveredAt: map['deliveredAt'] != null
                ? DateTime.tryParse(map['deliveredAt'].toString())
                : null,
          ),
        );
      }
    });

    socket.on('message:read', (raw) {
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        _messageReadController.add(
          ReadReceiptEvent(
            conversationId: (map['conversationId'] ?? '').toString(),
            readerId: (map['readerId'] ?? '').toString(),
            lastReadMessageId: map['lastReadMessageId'] as String?,
            updatedMessageIds: (map['updatedMessageIds'] as List<dynamic>? ??
                    const [])
                .map((e) => e.toString())
                .toList(),
            readAt: map['readAt'] != null
                ? DateTime.tryParse(map['readAt'].toString())
                : null,
          ),
        );
      }
    });

    socket.on('message:reaction:updated', (raw) {
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        final rawReactions = map['reactions'] as List<dynamic>? ?? const [];
        _reactionUpdatedController.add(
          ReactionUpdatedEvent(
            conversationId: (map['conversationId'] ?? '').toString(),
            messageId: (map['messageId'] ?? '').toString(),
            reactions: rawReactions
                .whereType<Map>()
                .map(
                  (r) => MessageReactionModel.fromJson(
                    Map<String, dynamic>.from(r),
                    currentUserId: _currentUserId,
                  ),
                )
                .toList(),
          ),
        );
      }
    });

    socket.on('typing:start', (raw) {
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        _typingStartController.add(
          TypingEventPayload(
            conversationId: (map['conversationId'] ?? '').toString(),
            userId: (map['userId'] ?? '').toString(),
          ),
        );
      }
    });

    socket.on('typing:stop', (raw) {
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        _typingStopController.add(
          TypingEventPayload(
            conversationId: (map['conversationId'] ?? '').toString(),
            userId: (map['userId'] ?? '').toString(),
          ),
        );
      }
    });

    socket.on('user:online', (raw) {
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        _presenceController.add(
          PresenceEventPayload(
            userId: (map['userId'] ?? '').toString(),
            isOnline: true,
          ),
        );
      }
    });

    socket.on('user:offline', (raw) {
      if (raw is Map) {
        final map = Map<String, dynamic>.from(raw);
        _presenceController.add(
          PresenceEventPayload(
            userId: (map['userId'] ?? '').toString(),
            isOnline: false,
            lastSeenAt: map['lastSeenAt'] != null
                ? DateTime.tryParse(map['lastSeenAt'].toString())
                : null,
          ),
        );
      }
    });

    _socket = socket;
  }

  Future<Map<String, dynamic>?> _emitWithAck(
    String event,
    Map<String, dynamic> payload,
  ) async {
    final socket = _socket;
    if (socket == null || !socket.connected) {
      return null;
    }

    final completer = Completer<Map<String, dynamic>?>();
    final timer = Timer(const Duration(seconds: 6), () {
      if (!completer.isCompleted) {
        completer.complete(null);
      }
    });

    socket.emitWithAck(event, payload, ack: (dynamic response) {
      timer.cancel();
      if (!completer.isCompleted) {
        if (response is Map) {
          completer.complete(Map<String, dynamic>.from(response));
        } else {
          completer.complete(null);
        }
      }
    });

    return completer.future;
  }

  Future<void> joinConversation(String conversationId) async {
    await _emitWithAck('conversation:join', {'conversationId': conversationId});
  }

  Future<void> leaveConversation(String conversationId) async {
    await _emitWithAck('conversation:leave', {'conversationId': conversationId});
  }

  Future<ChatMessageModel?> sendMessage({
    required String conversationId,
    required ChatMessageType type,
    String? content,
    required String clientMessageId,
    String? replyToMessageId,
    List<String>? attachmentIds,
    String? sharedPostId,
  }) async {
    final ack = await _emitWithAck('message:send', {
      'conversationId': conversationId,
      'type': type.apiValue,
      if (content != null) 'content': content,
      'clientMessageId': clientMessageId,
      if (replyToMessageId != null) 'replyToMessageId': replyToMessageId,
      if (attachmentIds != null && attachmentIds.isNotEmpty)
        'attachmentIds': attachmentIds,
      if (sharedPostId != null) 'sharedPostId': sharedPostId,
    });
    if (ack != null &&
        ack['success'] == true &&
        ack['data'] is Map) {
      return ChatMessageModel.fromJson(
        Map<String, dynamic>.from(ack['data'] as Map),
        currentUserId: _currentUserId,
      );
    }
    return null;
  }

  Future<void> markDelivered(
    String conversationId, {
    List<String>? messageIds,
  }) async {
    await _emitWithAck('message:delivered', {
      'conversationId': conversationId,
      if (messageIds != null && messageIds.isNotEmpty) 'messageIds': messageIds,
    });
  }

  Future<void> markRead(
    String conversationId, {
    String? lastReadMessageId,
  }) async {
    await _emitWithAck('message:read', {
      'conversationId': conversationId,
      if (lastReadMessageId != null) 'lastReadMessageId': lastReadMessageId,
    });
  }

  void startTyping(String conversationId) {
    _socket?.emit('typing:start', {'conversationId': conversationId});
  }

  void stopTyping(String conversationId) {
    _socket?.emit('typing:stop', {'conversationId': conversationId});
  }

  Future<void> addReaction(String messageId, String emoji) async {
    await _emitWithAck('message:reaction:add', {
      'messageId': messageId,
      'emoji': emoji,
    });
  }

  Future<void> removeReaction(String messageId, String emoji) async {
    await _emitWithAck('message:reaction:remove', {
      'messageId': messageId,
      'emoji': emoji,
    });
  }

  void disconnect() {
    _socket?.dispose();
    _socket = null;
    _activeToken = null;
    _hasConnectedBefore = false;
    _connectedController.add(false);
  }

  void dispose() {
    disconnect();
    _connectedController.close();
    _reconnectedController.close();
    _messageNewController.close();
    _messageUpdatedController.close();
    _messageDeletedController.close();
    _messageDeliveredController.close();
    _messageReadController.close();
    _reactionUpdatedController.close();
    _typingStartController.close();
    _typingStopController.close();
    _presenceController.close();
  }
}

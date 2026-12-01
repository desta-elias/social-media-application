import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../authentication/presentation/auth_provider.dart';
import '../../../users/domain/user_model.dart';
import '../../data/chat_repository.dart';
import '../../data/chat_socket_service.dart';
import '../../domain/chat_models.dart';
import 'chat_socket_provider.dart';
import 'conversations_provider.dart';

class ChatMessagesState {
  const ChatMessagesState({
    this.conversation,
    this.messages = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.nextCursor,
    this.searchQuery = '',
    this.errorMessage,
    this.replyingTo,
    this.editingMessage,
    this.typingUserIds = const {},
    this.isSending = false,
  });

  final ConversationModel? conversation;
  final List<ChatMessageModel> messages;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final String? nextCursor;
  final String searchQuery;
  final String? errorMessage;
  final ChatMessageModel? replyingTo;
  final ChatMessageModel? editingMessage;
  final Set<String> typingUserIds;
  final bool isSending;

  ChatMessagesState copyWith({
    ConversationModel? conversation,
    List<ChatMessageModel>? messages,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    String? nextCursor,
    bool clearNextCursor = false,
    String? searchQuery,
    String? errorMessage,
    bool clearError = false,
    ChatMessageModel? replyingTo,
    bool clearReplyingTo = false,
    ChatMessageModel? editingMessage,
    bool clearEditingMessage = false,
    Set<String>? typingUserIds,
    bool? isSending,
  }) {
    return ChatMessagesState(
      conversation: conversation ?? this.conversation,
      messages: messages ?? this.messages,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      nextCursor: clearNextCursor ? null : (nextCursor ?? this.nextCursor),
      searchQuery: searchQuery ?? this.searchQuery,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      replyingTo: clearReplyingTo ? null : (replyingTo ?? this.replyingTo),
      editingMessage:
          clearEditingMessage ? null : (editingMessage ?? this.editingMessage),
      typingUserIds: typingUserIds ?? this.typingUserIds,
      isSending: isSending ?? this.isSending,
    );
  }
}

final chatMessagesProvider = StateNotifierProvider.autoDispose
    .family<ChatMessagesNotifier, ChatMessagesState, String>(
  (ref, conversationId) {
    final currentUser = ref.watch(authStateProvider).user;
    final repo = ref.watch(chatRepositoryProvider);
    final socket = ref.watch(chatSocketServiceProvider);
    final convNotifier = ref.read(conversationsProvider.notifier);

    final notifier = ChatMessagesNotifier(
      conversationId: conversationId,
      currentUser: currentUser,
      repository: repo,
      socketService: socket,
      conversationsNotifier: convNotifier,
    );
    notifier.initialize();
    return notifier;
  },
);

class ChatMessagesNotifier extends StateNotifier<ChatMessagesState> {
  ChatMessagesNotifier({
    required this.conversationId,
    required UserModel? currentUser,
    required ChatRepository repository,
    required ChatSocketService socketService,
    required ConversationsNotifier conversationsNotifier,
  })  : _currentUser = currentUser,
        _repository = repository,
        _socketService = socketService,
        _conversationsNotifier = conversationsNotifier,
        super(const ChatMessagesState());

  final String conversationId;
  final UserModel? _currentUser;
  final ChatRepository _repository;
  final ChatSocketService _socketService;
  final ConversationsNotifier _conversationsNotifier;

  final List<StreamSubscription<dynamic>> _subscriptions = [];
  Timer? _typingIdleTimer;
  Timer? _remoteTypingSafetyTimer;
  bool _isTypingEmitted = false;
  int _clientSequence = 0;

  String? get _currentUserId => _currentUser?.id;

  Future<void> initialize() async {
    _conversationsNotifier.setActiveConversation(conversationId);
    _bindSocketEvents();
    await loadInitial();
    await _socketService.joinConversation(conversationId);
  }

  void _bindSocketEvents() {
    _subscriptions.add(
      _socketService.onMessageNew.listen((msg) {
        if (msg.conversationId != conversationId) return;
        _mergeIncomingMessage(msg);
        if (msg.senderId != _currentUserId) {
          _socketService.markDelivered(conversationId, messageIds: [msg.id]);
          _socketService.markRead(conversationId, lastReadMessageId: msg.id);
        }
      }),
    );

    _subscriptions.add(
      _socketService.onMessageUpdated.listen((msg) {
        if (msg.conversationId != conversationId) return;
        _replaceMessage(msg);
      }),
    );

    _subscriptions.add(
      _socketService.onMessageDeleted.listen((evt) {
        if (evt.conversationId != conversationId) return;
        state = state.copyWith(
          messages: state.messages.map((m) {
            if (m.id != evt.id) return m;
            return m.copyWith(
              isDeleted: true,
              deletedAt: evt.deletedAt ?? DateTime.now(),
            );
          }).toList(),
        );
      }),
    );

    _subscriptions.add(
      _socketService.onMessageDelivered.listen((evt) {
        if (evt.conversationId != conversationId) return;
        final ids = evt.updatedMessageIds.toSet();
        state = state.copyWith(
          messages: state.messages.map((m) {
            if (!ids.contains(m.id)) return m;
            if (m.status == ChatMessageStatus.read) return m;
            return m.copyWith(
              status: ChatMessageStatus.delivered,
              deliveredAt: evt.deliveredAt ?? DateTime.now(),
            );
          }).toList(),
        );
      }),
    );

    _subscriptions.add(
      _socketService.onMessageRead.listen((evt) {
        if (evt.conversationId != conversationId) return;
        final ids = evt.updatedMessageIds.toSet();
        state = state.copyWith(
          messages: state.messages.map((m) {
            if (ids.contains(m.id) ||
                (m.senderId == _currentUserId &&
                    evt.readerId != _currentUserId &&
                    m.status != ChatMessageStatus.read)) {
              return m.copyWith(
                status: ChatMessageStatus.read,
                readAt: evt.readAt ?? DateTime.now(),
              );
            }
            return m;
          }).toList(),
        );
      }),
    );

    _subscriptions.add(
      _socketService.onReactionUpdated.listen((evt) {
        if (evt.conversationId != conversationId) return;
        state = state.copyWith(
          messages: state.messages.map((m) {
            if (m.id != evt.messageId) return m;
            return m.copyWith(reactions: evt.reactions);
          }).toList(),
        );
      }),
    );

    _subscriptions.add(
      _socketService.onTypingStart.listen((evt) {
        if (evt.conversationId != conversationId ||
            evt.userId == _currentUserId) {
          return;
        }
        _remoteTypingSafetyTimer?.cancel();
        state = state.copyWith(
          typingUserIds: {...state.typingUserIds, evt.userId},
        );
        _remoteTypingSafetyTimer = Timer(const Duration(seconds: 5), () {
          state = state.copyWith(typingUserIds: const {});
        });
      }),
    );

    _subscriptions.add(
      _socketService.onTypingStop.listen((evt) {
        if (evt.conversationId != conversationId ||
            evt.userId == _currentUserId) {
          return;
        }
        final next = {...state.typingUserIds}..remove(evt.userId);
        state = state.copyWith(typingUserIds: next);
      }),
    );

    _subscriptions.add(
      _socketService.onPresenceChanged.listen((evt) {
        final conv = state.conversation;
        final peer = conv?.otherParticipant;
        if (conv == null || peer == null || peer.id != evt.userId) return;
        state = state.copyWith(
          conversation: conv.copyWith(
            otherParticipant: peer.copyWith(
              isOnline: evt.isOnline,
              lastSeenAt: evt.lastSeenAt,
              clearLastSeen: evt.isOnline,
            ),
          ),
        );
      }),
    );

    _subscriptions.add(
      _socketService.onReconnected.listen((_) async {
        await _socketService.joinConversation(conversationId);
        await loadInitial(search: state.searchQuery);
      }),
    );
  }

  Future<void> loadInitial({String? search}) async {
    final nextSearch = search ?? state.searchQuery;
    state = state.copyWith(
      isLoading: true,
      searchQuery: nextSearch,
      clearError: true,
    );

    try {
      final results = await Future.wait([
        _repository.getConversation(
          conversationId,
          currentUserId: _currentUserId,
        ),
        _repository.listMessages(
          conversationId,
          search: nextSearch,
          currentUserId: _currentUserId,
        ),
      ]);

      final conv = results[0] as ConversationModel;
      final page = results[1] as PaginatedMessagesResult;

      state = state.copyWith(
        conversation: conv,
        messages: page.items,
        nextCursor: page.nextCursor,
        clearNextCursor: page.nextCursor == null,
        hasMore: page.hasMore,
        isLoading: false,
      );

      if (page.items.isNotEmpty) {
        final latestId = page.items.first.id;
        unawaited(markAsRead(lastReadMessageId: latestId));
      }
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> loadOlder() async {
    if (state.isLoadingMore || !state.hasMore || state.nextCursor == null) {
      return;
    }
    state = state.copyWith(isLoadingMore: true);
    try {
      final page = await _repository.listMessages(
        conversationId,
        cursor: state.nextCursor,
        search: state.searchQuery,
        currentUserId: _currentUserId,
      );
      final existingIds = state.messages.map((m) => m.id).toSet();
      final merged = [
        ...state.messages,
        ...page.items.where((m) => !existingIds.contains(m.id)),
      ];
      state = state.copyWith(
        messages: merged,
        nextCursor: page.nextCursor,
        clearNextCursor: page.nextCursor == null,
        hasMore: page.hasMore,
        isLoadingMore: false,
      );
    } catch (_) {
      state = state.copyWith(isLoadingMore: false);
    }
  }

  Future<void> markAsRead({String? lastReadMessageId}) async {
    _conversationsNotifier.markConversationReadLocally(conversationId);
    try {
      if (_socketService.isConnected) {
        await _socketService.markRead(
          conversationId,
          lastReadMessageId: lastReadMessageId,
        );
      } else {
        await _repository.markConversationRead(
          conversationId,
          lastReadMessageId: lastReadMessageId,
        );
      }
    } catch (_) {
      // Non-fatal: sync will reconcile on next fetch/reconnect.
    }
  }

  void notifyTyping() {
    if (!_isTypingEmitted) {
      _isTypingEmitted = true;
      _socketService.startTyping(conversationId);
    }
    _typingIdleTimer?.cancel();
    _typingIdleTimer = Timer(const Duration(seconds: 2), stopTyping);
  }

  void stopTyping() {
    _typingIdleTimer?.cancel();
    _typingIdleTimer = null;
    if (_isTypingEmitted) {
      _isTypingEmitted = false;
      _socketService.stopTyping(conversationId);
    }
  }

  void setReplyingTo(ChatMessageModel? message) {
    state = state.copyWith(
      replyingTo: message,
      clearReplyingTo: message == null,
      clearEditingMessage: true,
    );
  }

  void setEditingMessage(ChatMessageModel? message) {
    state = state.copyWith(
      editingMessage: message,
      clearEditingMessage: message == null,
      clearReplyingTo: true,
    );
  }

  Future<void> sendMessage({
    required ChatMessageType type,
    String? content,
    List<MessageAttachmentModel> uploadedAttachments = const [],
    String? sharedPostId,
  }) async {
    stopTyping();

    final editing = state.editingMessage;
    if (editing != null && content != null && content.trim().isNotEmpty) {
      state = state.copyWith(clearEditingMessage: true);
      await editMessage(editing.id, content.trim());
      return;
    }

    final replyTarget = state.replyingTo;
    state = state.copyWith(clearReplyingTo: true, isSending: true);

    final user = _currentUser;
    final clientMsgId =
        'cmsg_${DateTime.now().microsecondsSinceEpoch}_${++_clientSequence}';

    final optimistic = ChatMessageModel(
      id: clientMsgId,
      conversationId: conversationId,
      senderId: user?.id ?? '',
      sender: ChatUserModel(
        id: user?.id ?? '',
        username: user?.username ?? 'me',
        fullName: user?.displayName ?? 'Me',
        avatarUrl: user?.profile?.avatarUrl,
        isOnline: true,
      ),
      clientMessageId: clientMsgId,
      type: type,
      content: content?.trim(),
      status: ChatMessageStatus.sending,
      isDeleted: false,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      replyToMessageId: replyTarget?.id,
      replyTo: replyTarget != null
          ? ReplyMessagePreviewModel(
              id: replyTarget.id,
              senderId: replyTarget.senderId,
              senderUsername: replyTarget.sender.username,
              type: replyTarget.type,
              content: replyTarget.content,
              isDeleted: replyTarget.isDeleted,
            )
          : null,
      sharedPostId: sharedPostId,
      attachments: uploadedAttachments,
    );

    state = state.copyWith(messages: [optimistic, ...state.messages]);

    final attachmentIds = uploadedAttachments.map((a) => a.id).toList();

    try {
      ChatMessageModel? confirmed;
      if (_socketService.isConnected) {
        confirmed = await _socketService.sendMessage(
          conversationId: conversationId,
          type: type,
          content: content?.trim(),
          clientMessageId: clientMsgId,
          replyToMessageId: replyTarget?.id,
          attachmentIds: attachmentIds,
          sharedPostId: sharedPostId,
        );
      }

      confirmed ??= await _repository.sendMessage(
        conversationId,
        type: type,
        content: content?.trim(),
        clientMessageId: clientMsgId,
        replyToMessageId: replyTarget?.id,
        attachmentIds: attachmentIds,
        sharedPostId: sharedPostId,
        currentUserId: _currentUserId,
      );

      _mergeIncomingMessage(confirmed);
      state = state.copyWith(isSending: false);
    } catch (e) {
      state = state.copyWith(
        isSending: false,
        errorMessage: e.toString(),
        messages: state.messages.map((m) {
          if (m.clientMessageId == clientMsgId) {
            return m.copyWith(status: ChatMessageStatus.failed);
          }
          return m;
        }).toList(),
      );
    }
  }

  Future<void> editMessage(String messageId, String newContent) async {
    try {
      final updated = await _repository.editMessage(
        messageId,
        newContent,
        currentUserId: _currentUserId,
      );
      _replaceMessage(updated);
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<void> deleteMessage(String messageId) async {
    try {
      final deleted = await _repository.deleteMessage(
        messageId,
        currentUserId: _currentUserId,
      );
      _replaceMessage(deleted);
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  Future<void> toggleReaction(String messageId, String emoji) async {
    final msg = state.messages.where((m) => m.id == messageId).firstOrNull;
    if (msg == null || msg.isDeleted) return;
    final alreadyReacted = msg.reactions.any(
      (r) => r.emoji == emoji && r.reactedByMe,
    );

    try {
      final nextReactions = alreadyReacted
          ? await _repository.removeReaction(
              messageId,
              emoji,
              currentUserId: _currentUserId,
            )
          : await _repository.addReaction(
              messageId,
              emoji,
              currentUserId: _currentUserId,
            );
      state = state.copyWith(
        messages: state.messages.map((m) {
          if (m.id != messageId) return m;
          return m.copyWith(reactions: nextReactions);
        }).toList(),
      );
    } catch (e) {
      state = state.copyWith(errorMessage: e.toString());
    }
  }

  void _mergeIncomingMessage(ChatMessageModel incoming) {
    final byIdIndex = state.messages.indexWhere((m) => m.id == incoming.id);
    if (byIdIndex >= 0) {
      final next = [...state.messages];
      next[byIdIndex] = incoming;
      state = state.copyWith(messages: next);
      return;
    }

    if (incoming.clientMessageId != null) {
      final byClientIndex = state.messages.indexWhere(
        (m) => m.clientMessageId == incoming.clientMessageId,
      );
      if (byClientIndex >= 0) {
        final next = [...state.messages];
        next[byClientIndex] = incoming;
        state = state.copyWith(messages: next);
        return;
      }
    }

    state = state.copyWith(messages: [incoming, ...state.messages]);
  }

  void _replaceMessage(ChatMessageModel updated) {
    final next = state.messages.map((m) {
      if (m.id != updated.id) return m;
      return updated;
    }).toList();
    state = state.copyWith(messages: next);
  }

  @override
  void dispose() {
    stopTyping();
    _remoteTypingSafetyTimer?.cancel();
    _conversationsNotifier.setActiveConversation(null);
    unawaited(_socketService.leaveConversation(conversationId));
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    super.dispose();
  }
}

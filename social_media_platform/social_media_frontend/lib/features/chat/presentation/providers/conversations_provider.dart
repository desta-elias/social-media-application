import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../authentication/domain/auth_models.dart';
import '../../../authentication/presentation/auth_provider.dart';
import '../../data/chat_repository.dart';
import '../../data/chat_socket_service.dart';
import '../../domain/chat_models.dart';
import 'chat_socket_provider.dart';

class ConversationsState {
  const ConversationsState({
    this.items = const [],
    this.isLoading = false,
    this.isLoadingMore = false,
    this.hasMore = false,
    this.page = 1,
    this.searchQuery = '',
    this.showArchived = false,
    this.errorMessage,
    this.activeConversationId,
    this.typingUsersByConversation = const {},
  });

  final List<ConversationModel> items;
  final bool isLoading;
  final bool isLoadingMore;
  final bool hasMore;
  final int page;
  final String searchQuery;
  final bool showArchived;
  final String? errorMessage;
  final String? activeConversationId;
  final Map<String, Set<String>> typingUsersByConversation;

  int get totalUnreadCount => items
      .where((c) => !c.isArchived)
      .fold<int>(0, (sum, c) => sum + c.unreadCount);

  ConversationsState copyWith({
    List<ConversationModel>? items,
    bool? isLoading,
    bool? isLoadingMore,
    bool? hasMore,
    int? page,
    String? searchQuery,
    bool? showArchived,
    String? errorMessage,
    bool clearError = false,
    String? activeConversationId,
    bool clearActiveConversation = false,
    Map<String, Set<String>>? typingUsersByConversation,
  }) {
    return ConversationsState(
      items: items ?? this.items,
      isLoading: isLoading ?? this.isLoading,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      hasMore: hasMore ?? this.hasMore,
      page: page ?? this.page,
      searchQuery: searchQuery ?? this.searchQuery,
      showArchived: showArchived ?? this.showArchived,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      activeConversationId: clearActiveConversation
          ? null
          : (activeConversationId ?? this.activeConversationId),
      typingUsersByConversation:
          typingUsersByConversation ?? this.typingUsersByConversation,
    );
  }
}

final conversationsProvider =
    StateNotifierProvider<ConversationsNotifier, ConversationsState>((ref) {
  ref.watch(chatSocketLifecycleProvider);
  final authState = ref.watch(authStateProvider);
  final repo = ref.watch(chatRepositoryProvider);
  final socket = ref.watch(chatSocketServiceProvider);
  final notifier = ConversationsNotifier(
    repository: repo,
    socketService: socket,
    currentUserId: authState.user?.id,
  );
  if (authState.status == AuthStatus.authenticated && authState.user != null) {
    notifier.loadInitial();
  }
  return notifier;
});

final totalUnreadMessagesProvider = Provider<int>((ref) {
  return ref.watch(conversationsProvider).totalUnreadCount;
});

class ConversationsNotifier extends StateNotifier<ConversationsState> {
  ConversationsNotifier({
    required ChatRepository repository,
    required ChatSocketService socketService,
    required String? currentUserId,
  })  : _repository = repository,
        _socketService = socketService,
        _currentUserId = currentUserId,
        super(const ConversationsState()) {
    _bindSocketStreams();
  }

  final ChatRepository _repository;
  final ChatSocketService _socketService;
  final String? _currentUserId;
  final List<StreamSubscription<dynamic>> _subscriptions = [];
  final Map<String, Timer> _typingTimers = {};

  void _bindSocketStreams() {
    _subscriptions.add(
      _socketService.onMessageNew.listen(_handleIncomingMessage),
    );
    _subscriptions.add(
      _socketService.onMessageUpdated.listen(_handleUpdatedMessage),
    );
    _subscriptions.add(
      _socketService.onMessageDeleted.listen(_handleDeletedMessage),
    );
    _subscriptions.add(
      _socketService.onMessageRead.listen((evt) {
        if (evt.readerId == _currentUserId) {
          markConversationReadLocally(evt.conversationId);
        }
      }),
    );
    _subscriptions.add(
      _socketService.onPresenceChanged.listen(_handlePresenceChanged),
    );
    _subscriptions.add(
      _socketService.onTypingStart.listen((evt) {
        if (evt.userId == _currentUserId) return;
        _setTypingUser(evt.conversationId, evt.userId, true);
      }),
    );
    _subscriptions.add(
      _socketService.onTypingStop.listen((evt) {
        if (evt.userId == _currentUserId) return;
        _setTypingUser(evt.conversationId, evt.userId, false);
      }),
    );
    _subscriptions.add(
      _socketService.onReconnected.listen((_) {
        if (_currentUserId != null) {
          refresh();
        }
      }),
    );
  }

  void _handleIncomingMessage(ChatMessageModel message) {
    final idx = state.items.indexWhere((c) => c.id == message.conversationId);
    if (idx == -1) {
      // New conversation started by another user — refresh list from server
      refresh();
      return;
    }

    final existing = state.items[idx];
    final isFromOther = message.senderId != _currentUserId;
    final isCurrentlyViewing =
        state.activeConversationId == message.conversationId;
    final nextUnread =
        isFromOther && !isCurrentlyViewing ? existing.unreadCount + 1 : existing.unreadCount;

    final updated = existing.copyWith(
      lastMessage: message,
      unreadCount: nextUnread,
      updatedAt: message.createdAt,
    );

    final reordered = [
      updated,
      ...state.items.where((c) => c.id != message.conversationId),
    ];
    state = state.copyWith(items: reordered);
  }

  void _handleUpdatedMessage(ChatMessageModel message) {
    final idx = state.items.indexWhere((c) => c.id == message.conversationId);
    if (idx == -1) return;
    final conv = state.items[idx];
    if (conv.lastMessage?.id != message.id) return;

    final updatedList = [...state.items];
    updatedList[idx] = conv.copyWith(lastMessage: message);
    state = state.copyWith(items: updatedList);
  }

  void _handleDeletedMessage(MessageDeletedEvent evt) {
    final idx = state.items.indexWhere((c) => c.id == evt.conversationId);
    if (idx == -1) return;
    final conv = state.items[idx];
    if (conv.lastMessage?.id != evt.id) return;

    final updatedList = [...state.items];
    updatedList[idx] = conv.copyWith(
      lastMessage: conv.lastMessage!.copyWith(
        isDeleted: true,
        deletedAt: evt.deletedAt ?? DateTime.now(),
      ),
    );
    state = state.copyWith(items: updatedList);
  }

  void _handlePresenceChanged(PresenceEventPayload evt) {
    final updated = state.items.map((conv) {
      final peer = conv.otherParticipant;
      if (peer == null || peer.id != evt.userId) return conv;
      return conv.copyWith(
        otherParticipant: peer.copyWith(
          isOnline: evt.isOnline,
          lastSeenAt: evt.lastSeenAt,
          clearLastSeen: evt.isOnline,
        ),
      );
    }).toList();
    state = state.copyWith(items: updated);
  }

  void _setTypingUser(String conversationId, String userId, bool isTyping) {
    final key = '$conversationId:$userId';
    _typingTimers[key]?.cancel();
    _typingTimers.remove(key);

    final map = <String, Set<String>>{
      for (final entry in state.typingUsersByConversation.entries)
        entry.key: {...entry.value},
    };
    final current = map[conversationId] ?? <String>{};

    if (isTyping) {
      current.add(userId);
      map[conversationId] = current;
      _typingTimers[key] = Timer(const Duration(seconds: 5), () {
        _setTypingUser(conversationId, userId, false);
      });
    } else {
      current.remove(userId);
      if (current.isEmpty) {
        map.remove(conversationId);
      } else {
        map[conversationId] = current;
      }
    }

    state = state.copyWith(typingUsersByConversation: map);
  }

  void setActiveConversation(String? conversationId) {
    if (conversationId == null) {
      state = state.copyWith(clearActiveConversation: true);
    } else {
      state = state.copyWith(activeConversationId: conversationId);
      markConversationReadLocally(conversationId);
    }
  }

  void markConversationReadLocally(String conversationId) {
    final idx = state.items.indexWhere((c) => c.id == conversationId);
    if (idx == -1 || state.items[idx].unreadCount == 0) return;
    final updated = [...state.items];
    updated[idx] = updated[idx].copyWith(unreadCount: 0);
    state = state.copyWith(items: updated);
  }

  Future<void> loadInitial({
    String? search,
    bool? showArchived,
  }) async {
    if (_currentUserId == null) return;
    final nextSearch = search ?? state.searchQuery;
    final nextArchived = showArchived ?? state.showArchived;

    state = state.copyWith(
      isLoading: true,
      searchQuery: nextSearch,
      showArchived: nextArchived,
      clearError: true,
    );

    try {
      final result = await _repository.listConversations(
        page: 1,
        search: nextSearch,
        archived: nextArchived,
        currentUserId: _currentUserId,
      );
      state = state.copyWith(
        items: result.items,
        page: result.page,
        hasMore: result.hasMore,
        isLoading: false,
      );
    } catch (e) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: e.toString(),
      );
    }
  }

  Future<void> refresh() => loadInitial(
        search: state.searchQuery,
        showArchived: state.showArchived,
      );

  Future<void> loadMore() async {
    if (_currentUserId == null || state.isLoadingMore || !state.hasMore) return;
    state = state.copyWith(isLoadingMore: true);
    try {
      final result = await _repository.listConversations(
        page: state.page + 1,
        search: state.searchQuery,
        archived: state.showArchived,
        currentUserId: _currentUserId,
      );
      state = state.copyWith(
        items: [...state.items, ...result.items],
        page: result.page,
        hasMore: result.hasMore,
        isLoadingMore: false,
      );
    } catch (_) {
      state = state.copyWith(isLoadingMore: false);
    }
  }

  Future<ConversationModel> startDirectConversation(String targetUserId) async {
    final conversation = await _repository.startDirectConversation(
      targetUserId,
      currentUserId: _currentUserId,
    );
    final exists = state.items.any((c) => c.id == conversation.id);
    if (!exists) {
      state = state.copyWith(items: [conversation, ...state.items]);
    }
    return conversation;
  }

  Future<void> toggleMute(String conversationId) async {
    final idx = state.items.indexWhere((c) => c.id == conversationId);
    if (idx == -1) return;
    final target = state.items[idx];
    final nextMuted = !target.isMuted;

    await _repository.updatePreferences(conversationId, isMuted: nextMuted);
    final updated = [...state.items];
    updated[idx] = target.copyWith(isMuted: nextMuted);
    state = state.copyWith(items: updated);
  }

  Future<void> toggleArchive(String conversationId) async {
    final idx = state.items.indexWhere((c) => c.id == conversationId);
    if (idx == -1) return;
    final target = state.items[idx];
    final nextArchived = !target.isArchived;

    await _repository.updatePreferences(
      conversationId,
      isArchived: nextArchived,
    );
    state = state.copyWith(
      items: state.items.where((c) => c.id != conversationId).toList(),
    );
  }

  Future<void> deleteConversation(String conversationId) async {
    await _repository.updatePreferences(conversationId, isDeleted: true);
    state = state.copyWith(
      items: state.items.where((c) => c.id != conversationId).toList(),
    );
  }

  @override
  void dispose() {
    for (final sub in _subscriptions) {
      sub.cancel();
    }
    for (final timer in _typingTimers.values) {
      timer.cancel();
    }
    super.dispose();
  }
}

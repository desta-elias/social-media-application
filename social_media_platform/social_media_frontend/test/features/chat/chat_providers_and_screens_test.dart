import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:social_media_frontend/features/authentication/data/auth_repository.dart';
import 'package:social_media_frontend/features/authentication/presentation/auth_provider.dart';
import 'package:social_media_frontend/features/chat/data/chat_repository.dart';
import 'package:social_media_frontend/features/chat/data/chat_socket_service.dart';
import 'package:social_media_frontend/features/chat/domain/chat_models.dart';
import 'package:social_media_frontend/features/chat/presentation/providers/chat_messages_provider.dart';
import 'package:social_media_frontend/features/chat/presentation/providers/chat_socket_provider.dart';
import 'package:social_media_frontend/features/chat/presentation/providers/conversations_provider.dart';
import 'package:social_media_frontend/features/chat/presentation/screens/chat_screen.dart';
import 'package:social_media_frontend/features/chat/presentation/screens/conversations_screen.dart';
import 'package:social_media_frontend/features/users/domain/user_model.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockChatRepository extends Mock implements ChatRepository {}

class MockChatSocketService extends Mock implements ChatSocketService {}

void main() {
  const me = UserModel(
    id: 'user-me',
    username: 'maya_lin',
    email: 'maya@example.com',
  );

  const peer = ChatUserModel(
    id: 'user-peer',
    username: 'alex_rivera',
    fullName: 'Alex Rivera',
    isOnline: true,
  );

  late StreamController<ChatMessageModel> messageNewController;
  late StreamController<ChatMessageModel> messageUpdatedController;
  late StreamController<MessageDeletedEvent> messageDeletedController;
  late StreamController<DeliveryReceiptEvent> messageDeliveredController;
  late StreamController<ReadReceiptEvent> messageReadController;
  late StreamController<ReactionUpdatedEvent> reactionController;
  late StreamController<TypingEventPayload> typingStartController;
  late StreamController<TypingEventPayload> typingStopController;
  late StreamController<PresenceEventPayload> presenceController;
  late StreamController<bool> connectionController;
  late StreamController<void> reconnectedController;

  MockChatSocketService createStreamedSocket({bool isConnected = false}) {
    messageNewController = StreamController<ChatMessageModel>.broadcast();
    messageUpdatedController = StreamController<ChatMessageModel>.broadcast();
    messageDeletedController = StreamController<MessageDeletedEvent>.broadcast();
    messageDeliveredController =
        StreamController<DeliveryReceiptEvent>.broadcast();
    messageReadController = StreamController<ReadReceiptEvent>.broadcast();
    reactionController = StreamController<ReactionUpdatedEvent>.broadcast();
    typingStartController = StreamController<TypingEventPayload>.broadcast();
    typingStopController = StreamController<TypingEventPayload>.broadcast();
    presenceController = StreamController<PresenceEventPayload>.broadcast();
    connectionController = StreamController<bool>.broadcast();
    reconnectedController = StreamController<void>.broadcast();

    final socket = MockChatSocketService();
    when(() => socket.connectionStream)
        .thenAnswer((_) => connectionController.stream);
    when(() => socket.onReconnected)
        .thenAnswer((_) => reconnectedController.stream);
    when(() => socket.onMessageNew)
        .thenAnswer((_) => messageNewController.stream);
    when(() => socket.onMessageUpdated)
        .thenAnswer((_) => messageUpdatedController.stream);
    when(() => socket.onMessageDeleted)
        .thenAnswer((_) => messageDeletedController.stream);
    when(() => socket.onMessageDelivered)
        .thenAnswer((_) => messageDeliveredController.stream);
    when(() => socket.onMessageRead)
        .thenAnswer((_) => messageReadController.stream);
    when(() => socket.onReactionUpdated)
        .thenAnswer((_) => reactionController.stream);
    when(() => socket.onTypingStart)
        .thenAnswer((_) => typingStartController.stream);
    when(() => socket.onTypingStop)
        .thenAnswer((_) => typingStopController.stream);
    when(() => socket.onPresenceChanged)
        .thenAnswer((_) => presenceController.stream);
    when(() => socket.isConnected).thenReturn(isConnected);
    when(() => socket.joinConversation(any())).thenAnswer((_) async {});
    when(() => socket.leaveConversation(any())).thenAnswer((_) async {});
    when(
      () => socket.markRead(
        any(),
        lastReadMessageId: any(named: 'lastReadMessageId'),
      ),
    ).thenAnswer((_) async {});
    when(
      () => socket.markDelivered(
        any(),
        messageIds: any(named: 'messageIds'),
      ),
    ).thenAnswer((_) async {});
    return socket;
  }

  Future<void> closeSocketControllers() async {
    await messageNewController.close();
    await messageUpdatedController.close();
    await messageDeletedController.close();
    await messageDeliveredController.close();
    await messageReadController.close();
    await reactionController.close();
    await typingStartController.close();
    await typingStopController.close();
    await presenceController.close();
    await connectionController.close();
    await reconnectedController.close();
  }

  setUpAll(() {
    registerFallbackValue(ChatMessageType.text);
  });

  group('ChatModels parsing', () {
    test('parses message with POST_SHARE, attachments, and reactions', () {
      final msg = ChatMessageModel.fromJson({
        'id': 'm-1',
        'conversationId': 'conv-1',
        'senderId': 'user-peer',
        'sender': {
          'id': 'user-peer',
          'username': 'alex_rivera',
          'fullName': 'Alex Rivera',
          'isOnline': true,
        },
        'type': 'POST_SHARE',
        'content': 'Check this out',
        'status': 'DELIVERED',
        'isDeleted': false,
        'createdAt': '2026-06-01T10:00:00.000Z',
        'updatedAt': '2026-06-01T10:00:00.000Z',
        'sharedPost': {
          'id': 'post-1',
          'available': true,
          'caption': 'Sunset hike',
          'authorUsername': 'maya_lin',
          'authorFullName': 'Maya Lin',
          'mediaCount': 1,
        },
        'attachments': [
          {
            'id': 'att-1',
            'mediaType': 'FILE',
            'mediaUrl': '/api/v1/chat/attachments/att-1',
            'fileName': 'guide.pdf',
            'fileSize': 2048,
            'mimeType': 'application/pdf',
            'createdAt': '2026-06-01T10:00:00.000Z',
          },
        ],
        'reactions': [
          {
            'emoji': '🔥',
            'count': 2,
            'userIds': ['user-me', 'user-peer'],
          },
        ],
      }, currentUserId: 'user-me');

      expect(msg.type, ChatMessageType.postShare);
      expect(msg.status, ChatMessageStatus.delivered);
      expect(msg.sharedPost?.available, isTrue);
      expect(msg.sharedPost?.caption, 'Sunset hike');
      expect(msg.attachments.single.fileName, 'guide.pdf');
      expect(msg.attachments.single.mediaType, ChatAttachmentMediaType.file);
      expect(msg.reactions.single.reactedByMe, isTrue);
      expect(msg.reactions.single.count, 2);
    });
  });

  group('ConversationsNotifier & ChatMessagesNotifier', () {
    test('updates unread count, presence, and typing on live socket events',
        () async {
      final repo = MockChatRepository();
      final socket = createStreamedSocket();
      addTearDown(closeSocketControllers);

      final conv = ConversationModel(
        id: 'conv-1',
        type: ConversationType.direct,
        otherParticipant: peer.copyWith(isOnline: false),
        unreadCount: 0,
        createdAt: DateTime(2026, 6, 1),
        updatedAt: DateTime(2026, 6, 1),
      );

      when(
        () => repo.listConversations(
          page: any(named: 'page'),
          limit: any(named: 'limit'),
          search: any(named: 'search'),
          archived: any(named: 'archived'),
          currentUserId: any(named: 'currentUserId'),
        ),
      ).thenAnswer(
        (_) async => PaginatedConversationsResult(
          items: [conv],
          page: 1,
          totalPages: 1,
          total: 1,
        ),
      );

      final notifier = ConversationsNotifier(
        repository: repo,
        socketService: socket,
        currentUserId: me.id,
      );
      addTearDown(notifier.dispose);

      await notifier.loadInitial();
      expect(notifier.state.totalUnreadCount, 0);

      presenceController.add(
        const PresenceEventPayload(userId: 'user-peer', isOnline: true),
      );
      await Future<void>.delayed(Duration.zero);
      expect(notifier.state.items.first.otherParticipant?.isOnline, isTrue);

      typingStartController.add(
        const TypingEventPayload(conversationId: 'conv-1', userId: 'user-peer'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(
        notifier.state.typingUsersByConversation['conv-1'],
        contains('user-peer'),
      );

      messageNewController.add(
        ChatMessageModel(
          id: 'm-99',
          conversationId: 'conv-1',
          senderId: 'user-peer',
          sender: peer,
          type: ChatMessageType.text,
          content: 'Live ping',
          status: ChatMessageStatus.sent,
          isDeleted: false,
          createdAt: DateTime(2026, 6, 1, 12),
          updatedAt: DateTime(2026, 6, 1, 12),
        ),
      );
      await Future<void>.delayed(Duration.zero);
      expect(notifier.state.totalUnreadCount, 1);
      expect(notifier.state.items.first.lastMessage?.content, 'Live ping');

      notifier.markConversationReadLocally('conv-1');
      expect(notifier.state.totalUnreadCount, 0);
    });

    test('deduplicates optimistic message with socket ack by clientMessageId',
        () async {
      final repo = MockChatRepository();
      final socket = createStreamedSocket(isConnected: true);
      addTearDown(closeSocketControllers);

      final conv = ConversationModel(
        id: 'conv-1',
        type: ConversationType.direct,
        otherParticipant: peer,
        createdAt: DateTime(2026, 6, 1),
        updatedAt: DateTime(2026, 6, 1),
      );

      when(() => repo.getConversation('conv-1', currentUserId: me.id))
          .thenAnswer((_) async => conv);
      when(
        () => repo.listMessages(
          'conv-1',
          cursor: any(named: 'cursor'),
          limit: any(named: 'limit'),
          search: any(named: 'search'),
          currentUserId: me.id,
        ),
      ).thenAnswer(
        (_) async => const PaginatedMessagesResult(
          items: [],
          hasMore: false,
        ),
      );
      when(
        () => repo.listConversations(
          page: any(named: 'page'),
          limit: any(named: 'limit'),
          search: any(named: 'search'),
          archived: any(named: 'archived'),
          currentUserId: any(named: 'currentUserId'),
        ),
      ).thenAnswer(
        (_) async => PaginatedConversationsResult(
          items: [conv],
          page: 1,
          totalPages: 1,
          total: 1,
        ),
      );

      when(
        () => socket.sendMessage(
          conversationId: 'conv-1',
          type: ChatMessageType.text,
          content: 'Hello Alex',
          clientMessageId: any(named: 'clientMessageId'),
          replyToMessageId: any(named: 'replyToMessageId'),
          attachmentIds: any(named: 'attachmentIds'),
          sharedPostId: any(named: 'sharedPostId'),
        ),
      ).thenAnswer((invocation) async {
        final clientId =
            invocation.namedArguments[#clientMessageId] as String;
        return ChatMessageModel(
          id: 'srv-msg-1',
          conversationId: 'conv-1',
          senderId: me.id,
          sender: const ChatUserModel(
            id: 'user-me',
            username: 'maya_lin',
            fullName: 'Maya Lin',
          ),
          clientMessageId: clientId,
          type: ChatMessageType.text,
          content: 'Hello Alex',
          status: ChatMessageStatus.sent,
          isDeleted: false,
          createdAt: DateTime(2026, 6, 1, 12),
          updatedAt: DateTime(2026, 6, 1, 12),
        );
      });

      final convNotifier = ConversationsNotifier(
        repository: repo,
        socketService: socket,
        currentUserId: me.id,
      );
      addTearDown(convNotifier.dispose);

      final messagesNotifier = ChatMessagesNotifier(
        conversationId: 'conv-1',
        currentUser: me,
        repository: repo,
        socketService: socket,
        conversationsNotifier: convNotifier,
      );
      addTearDown(messagesNotifier.dispose);

      await messagesNotifier.initialize();
      await messagesNotifier.sendMessage(
        type: ChatMessageType.text,
        content: 'Hello Alex',
      );

      expect(messagesNotifier.state.messages, hasLength(1));
      expect(messagesNotifier.state.messages.first.id, 'srv-msg-1');
      expect(
        messagesNotifier.state.messages.first.status,
        ChatMessageStatus.sent,
      );
    });
  });

  group('Chat screens widget tests', () {
    testWidgets('ConversationsScreen shows conversations, unread badge, and search',
        (tester) async {
      final authRepo = MockAuthRepository();
      final chatRepo = MockChatRepository();
      final socket = createStreamedSocket();
      addTearDown(closeSocketControllers);

      when(() => authRepo.restoreSession()).thenAnswer((_) async => me);
      final conv = ConversationModel(
        id: 'conv-1',
        type: ConversationType.direct,
        otherParticipant: peer,
        unreadCount: 3,
        lastMessage: ChatMessageModel(
          id: 'm-1',
          conversationId: 'conv-1',
          senderId: 'user-peer',
          sender: peer,
          type: ChatMessageType.text,
          content: 'See you soon!',
          status: ChatMessageStatus.delivered,
          isDeleted: false,
          createdAt: DateTime.now(),
          updatedAt: DateTime.now(),
        ),
        createdAt: DateTime.now(),
        updatedAt: DateTime.now(),
      );

      when(
        () => chatRepo.listConversations(
          page: any(named: 'page'),
          limit: any(named: 'limit'),
          search: any(named: 'search'),
          archived: any(named: 'archived'),
          currentUserId: any(named: 'currentUserId'),
        ),
      ).thenAnswer(
        (_) async => PaginatedConversationsResult(
          items: [conv],
          page: 1,
          totalPages: 1,
          total: 1,
        ),
      );

      final authNotifier = AuthNotifier(authRepo);
      await authNotifier.restoreSession();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStateProvider.overrideWith((_) => authNotifier),
            chatSocketLifecycleProvider.overrideWith((_) {}),
            chatSocketServiceProvider.overrideWithValue(socket),
            chatRepositoryProvider.overrideWithValue(chatRepo),
          ],
          child: const MaterialApp(home: ConversationsScreen()),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Messages'), findsOneWidget);
      expect(find.text('Alex Rivera'), findsOneWidget);
      expect(find.text('See you soon!'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('ChatScreen renders messages, shared post, tombstone, and sends text',
        (tester) async {
      final authRepo = MockAuthRepository();
      final chatRepo = MockChatRepository();
      final socket = createStreamedSocket();
      addTearDown(closeSocketControllers);

      when(() => authRepo.restoreSession()).thenAnswer((_) async => me);
      final conv = ConversationModel(
        id: 'conv-1',
        type: ConversationType.direct,
        otherParticipant: peer,
        createdAt: DateTime(2026, 6, 1),
        updatedAt: DateTime(2026, 6, 1),
      );

      final existingMessages = [
        ChatMessageModel(
          id: 'm-2',
          conversationId: 'conv-1',
          senderId: 'user-peer',
          sender: peer,
          type: ChatMessageType.postShare,
          sharedPostId: 'p-9',
          sharedPost: const SharedPostPreviewModel(
            id: 'p-9',
            available: true,
            caption: 'Gallery evening',
            authorUsername: 'alex_rivera',
            authorFullName: 'Alex Rivera',
          ),
          status: ChatMessageStatus.read,
          isDeleted: false,
          createdAt: DateTime(2026, 6, 1, 11, 5),
          updatedAt: DateTime(2026, 6, 1, 11, 5),
        ),
        ChatMessageModel(
          id: 'm-1',
          conversationId: 'conv-1',
          senderId: me.id,
          sender: const ChatUserModel(
            id: 'user-me',
            username: 'maya_lin',
            fullName: 'Maya Lin',
          ),
          type: ChatMessageType.text,
          content: null,
          status: ChatMessageStatus.sent,
          isDeleted: true,
          deletedAt: DateTime(2026, 6, 1, 11),
          createdAt: DateTime(2026, 6, 1, 10, 55),
          updatedAt: DateTime(2026, 6, 1, 11),
        ),
      ];

      when(
        () => chatRepo.listConversations(
          page: any(named: 'page'),
          limit: any(named: 'limit'),
          search: any(named: 'search'),
          archived: any(named: 'archived'),
          currentUserId: any(named: 'currentUserId'),
        ),
      ).thenAnswer(
        (_) async => PaginatedConversationsResult(
          items: [conv],
          page: 1,
          totalPages: 1,
          total: 1,
        ),
      );
      when(() => chatRepo.getConversation('conv-1', currentUserId: me.id))
          .thenAnswer((_) async => conv);
      when(
        () => chatRepo.listMessages(
          'conv-1',
          cursor: any(named: 'cursor'),
          limit: any(named: 'limit'),
          search: any(named: 'search'),
          currentUserId: me.id,
        ),
      ).thenAnswer(
        (_) async => PaginatedMessagesResult(
          items: existingMessages,
          hasMore: false,
        ),
      );
      when(
        () => chatRepo.markConversationRead(
          'conv-1',
          lastReadMessageId: any(named: 'lastReadMessageId'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => chatRepo.sendMessage(
          'conv-1',
          type: ChatMessageType.text,
          content: 'On my way!',
          clientMessageId: any(named: 'clientMessageId'),
          replyToMessageId: any(named: 'replyToMessageId'),
          attachmentIds: any(named: 'attachmentIds'),
          sharedPostId: any(named: 'sharedPostId'),
          currentUserId: me.id,
        ),
      ).thenAnswer(
        (_) async => ChatMessageModel(
          id: 'm-3',
          conversationId: 'conv-1',
          senderId: me.id,
          sender: const ChatUserModel(
            id: 'user-me',
            username: 'maya_lin',
            fullName: 'Maya Lin',
          ),
          type: ChatMessageType.text,
          content: 'On my way!',
          status: ChatMessageStatus.sent,
          isDeleted: false,
          createdAt: DateTime(2026, 6, 1, 11, 10),
          updatedAt: DateTime(2026, 6, 1, 11, 10),
        ),
      );

      final authNotifier = AuthNotifier(authRepo);
      await authNotifier.restoreSession();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStateProvider.overrideWith((_) => authNotifier),
            chatSocketLifecycleProvider.overrideWith((_) {}),
            chatSocketServiceProvider.overrideWithValue(socket),
            chatRepositoryProvider.overrideWithValue(chatRepo),
          ],
          child: const MaterialApp(
            home: ChatScreen(conversationId: 'conv-1'),
          ),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Alex Rivera'), findsOneWidget);
      expect(find.text('Online'), findsOneWidget);
      expect(find.text('Gallery evening'), findsOneWidget);
      expect(find.text('This message was deleted'), findsOneWidget);

      await tester.enterText(
        find.byKey(const ValueKey('chat-message-input')),
        'On my way!',
      );
      await tester.tap(find.byKey(const ValueKey('chat-send-btn')));
      await tester.pumpAndSettle();

      expect(find.text('On my way!'), findsOneWidget);
      verify(
        () => chatRepo.sendMessage(
          'conv-1',
          type: ChatMessageType.text,
          content: 'On my way!',
          clientMessageId: any(named: 'clientMessageId'),
          replyToMessageId: any(named: 'replyToMessageId'),
          attachmentIds: any(named: 'attachmentIds'),
          sharedPostId: any(named: 'sharedPostId'),
          currentUserId: me.id,
        ),
      ).called(1);
    });
  });
}

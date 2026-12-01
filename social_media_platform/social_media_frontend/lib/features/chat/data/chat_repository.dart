import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import '../domain/chat_models.dart';
import 'chat_remote_data_source.dart';

final chatRemoteDataSourceProvider = Provider<ChatRemoteDataSource>((ref) {
  return ChatRemoteDataSource(ref.watch(dioProvider));
});

final chatRepositoryProvider = Provider<ChatRepository>((ref) {
  return ChatRepository(ref.watch(chatRemoteDataSourceProvider));
});

class ChatRepository {
  ChatRepository(this._remote);

  final ChatRemoteDataSource _remote;

  Future<ConversationModel> startDirectConversation(
    String targetUserId, {
    String? currentUserId,
  }) =>
      _guard(
        () => _remote.startDirectConversation(
          targetUserId,
          currentUserId: currentUserId,
        ),
      );

  Future<PaginatedConversationsResult> listConversations({
    int page = 1,
    int limit = 20,
    String? search,
    bool archived = false,
    String? currentUserId,
  }) =>
      _guard(
        () => _remote.listConversations(
          page: page,
          limit: limit,
          search: search,
          archived: archived,
          currentUserId: currentUserId,
        ),
      );

  Future<ConversationModel> getConversation(
    String conversationId, {
    String? currentUserId,
  }) =>
      _guard(
        () => _remote.getConversation(
          conversationId,
          currentUserId: currentUserId,
        ),
      );

  Future<int> getTotalUnreadCount() => _guard(_remote.getTotalUnreadCount);

  Future<void> updatePreferences(
    String conversationId, {
    bool? isMuted,
    bool? isArchived,
    bool? isDeleted,
  }) =>
      _guard(
        () => _remote.updatePreferences(
          conversationId,
          isMuted: isMuted,
          isArchived: isArchived,
          isDeleted: isDeleted,
        ),
      );

  Future<PaginatedMessagesResult> listMessages(
    String conversationId, {
    String? cursor,
    int limit = 30,
    String? search,
    String? currentUserId,
  }) =>
      _guard(
        () => _remote.listMessages(
          conversationId,
          cursor: cursor,
          limit: limit,
          search: search,
          currentUserId: currentUserId,
        ),
      );

  Future<ChatMessageModel> sendMessage(
    String conversationId, {
    required ChatMessageType type,
    String? content,
    String? clientMessageId,
    String? replyToMessageId,
    List<String>? attachmentIds,
    String? sharedPostId,
    String? currentUserId,
  }) =>
      _guard(
        () => _remote.sendMessage(
          conversationId,
          type: type,
          content: content,
          clientMessageId: clientMessageId,
          replyToMessageId: replyToMessageId,
          attachmentIds: attachmentIds,
          sharedPostId: sharedPostId,
          currentUserId: currentUserId,
        ),
      );

  Future<void> markConversationRead(
    String conversationId, {
    String? lastReadMessageId,
  }) =>
      _guard(
        () => _remote.markConversationRead(
          conversationId,
          lastReadMessageId: lastReadMessageId,
        ),
      );

  Future<ChatMessageModel> editMessage(
    String messageId,
    String content, {
    String? currentUserId,
  }) =>
      _guard(
        () => _remote.editMessage(
          messageId,
          content,
          currentUserId: currentUserId,
        ),
      );

  Future<ChatMessageModel> deleteMessage(
    String messageId, {
    String? currentUserId,
  }) =>
      _guard(
        () => _remote.deleteMessage(
          messageId,
          currentUserId: currentUserId,
        ),
      );

  Future<List<MessageReactionModel>> addReaction(
    String messageId,
    String emoji, {
    String? currentUserId,
  }) =>
      _guard(
        () => _remote.addReaction(
          messageId,
          emoji,
          currentUserId: currentUserId,
        ),
      );

  Future<List<MessageReactionModel>> removeReaction(
    String messageId,
    String emoji, {
    String? currentUserId,
  }) =>
      _guard(
        () => _remote.removeReaction(
          messageId,
          emoji,
          currentUserId: currentUserId,
        ),
      );

  Future<MessageAttachmentModel> uploadAttachment({
    required String filePath,
    required String fileName,
    void Function(int sent, int total)? onSendProgress,
  }) =>
      _guard(
        () => _remote.uploadAttachment(
          filePath: filePath,
          fileName: fileName,
          onSendProgress: onSendProgress,
        ),
      );

  Future<T> _guard<T>(Future<T> Function() fn) async {
    try {
      return await fn();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e);
    }
  }
}

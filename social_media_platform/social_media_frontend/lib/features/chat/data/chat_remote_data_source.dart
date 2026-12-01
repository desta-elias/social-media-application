import 'package:dio/dio.dart';
import '../domain/chat_models.dart';

class ChatRemoteDataSource {
  ChatRemoteDataSource(this._dio);

  final Dio _dio;

  Future<ConversationModel> startDirectConversation(
    String targetUserId, {
    String? currentUserId,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/chat/conversations/direct',
      data: {'targetUserId': targetUserId},
    );
    final data = response.data!['data'] as Map<String, dynamic>;
    return ConversationModel.fromJson(data, currentUserId: currentUserId);
  }

  Future<PaginatedConversationsResult> listConversations({
    int page = 1,
    int limit = 20,
    String? search,
    bool archived = false,
    String? currentUserId,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/chat/conversations',
      queryParameters: {
        'page': page,
        'limit': limit,
        'archived': archived,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
    final data = response.data!['data'] as Map<String, dynamic>;
    final rawItems = data['items'] as List<dynamic>? ?? const [];
    final meta = data['meta'] as Map<String, dynamic>? ?? const {};
    return PaginatedConversationsResult(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(
            (e) => ConversationModel.fromJson(
              e,
              currentUserId: currentUserId,
            ),
          )
          .toList(),
      page: (meta['page'] as num?)?.toInt() ?? page,
      totalPages: (meta['totalPages'] as num?)?.toInt() ?? 1,
      total: (meta['total'] as num?)?.toInt() ?? rawItems.length,
    );
  }

  Future<ConversationModel> getConversation(
    String conversationId, {
    String? currentUserId,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/chat/conversations/$conversationId',
    );
    final data = response.data!['data'] as Map<String, dynamic>;
    return ConversationModel.fromJson(data, currentUserId: currentUserId);
  }

  Future<int> getTotalUnreadCount() async {
    final response = await _dio.get<Map<String, dynamic>>('/chat/unread-count');
    final data = response.data!['data'] as Map<String, dynamic>;
    return (data['unreadCount'] as num?)?.toInt() ?? 0;
  }

  Future<void> updatePreferences(
    String conversationId, {
    bool? isMuted,
    bool? isArchived,
    bool? isDeleted,
  }) async {
    await _dio.patch<Map<String, dynamic>>(
      '/chat/conversations/$conversationId/preferences',
      data: {
        if (isMuted != null) 'isMuted': isMuted,
        if (isArchived != null) 'isArchived': isArchived,
        if (isDeleted != null) 'isDeleted': isDeleted,
      },
    );
  }

  Future<PaginatedMessagesResult> listMessages(
    String conversationId, {
    String? cursor,
    int limit = 30,
    String? search,
    String? currentUserId,
  }) async {
    final response = await _dio.get<Map<String, dynamic>>(
      '/chat/conversations/$conversationId/messages',
      queryParameters: {
        'limit': limit,
        if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
      },
    );
    final data = response.data!['data'] as Map<String, dynamic>;
    final rawItems = data['items'] as List<dynamic>? ?? const [];
    return PaginatedMessagesResult(
      items: rawItems
          .whereType<Map<String, dynamic>>()
          .map(
            (e) => ChatMessageModel.fromJson(
              e,
              currentUserId: currentUserId,
            ),
          )
          .toList(),
      nextCursor: data['nextCursor'] as String?,
      hasMore: data['hasMore'] as bool? ?? false,
    );
  }

  Future<ChatMessageModel> sendMessage(
    String conversationId, {
    required ChatMessageType type,
    String? content,
    String? clientMessageId,
    String? replyToMessageId,
    List<String>? attachmentIds,
    String? sharedPostId,
    String? currentUserId,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/chat/conversations/$conversationId/messages',
      data: {
        'type': type.apiValue,
        if (content != null) 'content': content,
        if (clientMessageId != null) 'clientMessageId': clientMessageId,
        if (replyToMessageId != null) 'replyToMessageId': replyToMessageId,
        if (attachmentIds != null && attachmentIds.isNotEmpty)
          'attachmentIds': attachmentIds,
        if (sharedPostId != null) 'sharedPostId': sharedPostId,
      },
    );
    final data = response.data!['data'] as Map<String, dynamic>;
    return ChatMessageModel.fromJson(data, currentUserId: currentUserId);
  }

  Future<void> markConversationRead(
    String conversationId, {
    String? lastReadMessageId,
  }) async {
    await _dio.post<Map<String, dynamic>>(
      '/chat/conversations/$conversationId/read',
      data: {
        if (lastReadMessageId != null) 'lastReadMessageId': lastReadMessageId,
      },
    );
  }

  Future<ChatMessageModel> editMessage(
    String messageId,
    String content, {
    String? currentUserId,
  }) async {
    final response = await _dio.patch<Map<String, dynamic>>(
      '/chat/messages/$messageId',
      data: {'content': content},
    );
    final data = response.data!['data'] as Map<String, dynamic>;
    return ChatMessageModel.fromJson(data, currentUserId: currentUserId);
  }

  Future<ChatMessageModel> deleteMessage(
    String messageId, {
    String? currentUserId,
  }) async {
    final response = await _dio.delete<Map<String, dynamic>>(
      '/chat/messages/$messageId',
    );
    final data = response.data!['data'] as Map<String, dynamic>;
    return ChatMessageModel.fromJson(data, currentUserId: currentUserId);
  }

  Future<List<MessageReactionModel>> addReaction(
    String messageId,
    String emoji, {
    String? currentUserId,
  }) async {
    final response = await _dio.post<Map<String, dynamic>>(
      '/chat/messages/$messageId/reactions',
      data: {'emoji': emoji},
    );
    final data = response.data!['data'] as Map<String, dynamic>;
    final raw = data['reactions'] as List<dynamic>? ?? const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(
          (e) => MessageReactionModel.fromJson(
            e,
            currentUserId: currentUserId,
          ),
        )
        .toList();
  }

  Future<List<MessageReactionModel>> removeReaction(
    String messageId,
    String emoji, {
    String? currentUserId,
  }) async {
    final response = await _dio.delete<Map<String, dynamic>>(
      '/chat/messages/$messageId/reactions',
      data: {'emoji': emoji},
    );
    final data = response.data!['data'] as Map<String, dynamic>;
    final raw = data['reactions'] as List<dynamic>? ?? const [];
    return raw
        .whereType<Map<String, dynamic>>()
        .map(
          (e) => MessageReactionModel.fromJson(
            e,
            currentUserId: currentUserId,
          ),
        )
        .toList();
  }

  Future<MessageAttachmentModel> uploadAttachment({
    required String filePath,
    required String fileName,
    void Function(int sent, int total)? onSendProgress,
  }) async {
    final formData = FormData.fromMap({
      'file': await MultipartFile.fromFile(filePath, filename: fileName),
    });
    final response = await _dio.post<Map<String, dynamic>>(
      '/chat/attachments/upload',
      data: formData,
      onSendProgress: onSendProgress,
      options: Options(contentType: 'multipart/form-data'),
    );
    final data = response.data!['data'] as Map<String, dynamic>;
    return MessageAttachmentModel.fromJson(data);
  }
}

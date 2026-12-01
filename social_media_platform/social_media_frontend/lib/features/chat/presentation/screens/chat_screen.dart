import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../../authentication/presentation/auth_provider.dart';
import '../../data/chat_repository.dart';
import '../../domain/chat_models.dart';
import '../providers/chat_messages_provider.dart';
import '../providers/conversations_provider.dart';
import '../widgets/message_bubble.dart';
import '../widgets/message_input.dart';
import '../widgets/typing_indicator.dart';

class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({
    super.key,
    required this.conversationId,
  });

  final String conversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _scrollController = ScrollController();
  final _searchController = TextEditingController();
  Timer? _searchDebounce;
  bool _showSearch = false;
  double? _uploadProgress;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _searchController.dispose();
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    // ListView is reversed: maxScrollExtent corresponds to older messages at the top.
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent - 200) {
      ref.read(chatMessagesProvider(widget.conversationId).notifier).loadOlder();
    }
  }

  void _onSearchChanged(String value) {
    _searchDebounce?.cancel();
    _searchDebounce = Timer(const Duration(milliseconds: 300), () {
      ref
          .read(chatMessagesProvider(widget.conversationId).notifier)
          .loadInitial(search: value);
    });
  }

  Future<void> _uploadAndSendFile({
    required String filePath,
    required String fileName,
    required ChatMessageType type,
  }) async {
    setState(() => _uploadProgress = 0.05);
    try {
      final attachment =
          await ref.read(chatRepositoryProvider).uploadAttachment(
                filePath: filePath,
                fileName: fileName,
                onSendProgress: (sent, total) {
                  if (mounted && total > 0) {
                    setState(() => _uploadProgress = sent / total);
                  }
                },
              );
      if (mounted) {
        setState(() => _uploadProgress = null);
      }
      final resolvedType = switch (attachment.mediaType) {
        ChatAttachmentMediaType.image => ChatMessageType.image,
        ChatAttachmentMediaType.video => ChatMessageType.video,
        ChatAttachmentMediaType.file => ChatMessageType.file,
      };
      await ref
          .read(chatMessagesProvider(widget.conversationId).notifier)
          .sendMessage(
            type: resolvedType,
            uploadedAttachments: [attachment],
          );
    } catch (e) {
      if (mounted) {
        setState(() => _uploadProgress = null);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(chatMessagesProvider(widget.conversationId));
    final currentUserId = ref.watch(authStateProvider).user?.id ?? '';
    final notifier =
        ref.read(chatMessagesProvider(widget.conversationId).notifier);
    final peer = state.conversation?.otherParticipant;
    final isTyping = state.typingUserIds.isNotEmpty;

    ref.listen<ChatMessagesState>(
      chatMessagesProvider(widget.conversationId),
      (prev, next) {
        if (next.errorMessage != null &&
            next.errorMessage != prev?.errorMessage) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(next.errorMessage!)),
          );
        }
      },
    );

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: GestureDetector(
          onTap: peer != null
              ? () => context.push(AppRoutes.profileByUsername(peer.username))
              : null,
          child: Row(
            children: [
              AppAvatar(
                name: state.conversation?.displayTitle ?? 'Chat',
                imageUrl: state.conversation?.displayAvatarUrl != null
                    ? AppConfig.resolveMediaUrl(
                        state.conversation!.displayAvatarUrl!,
                      )
                    : null,
                radius: 18,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      state.conversation?.displayTitle ?? 'Conversation',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      isTyping
                          ? 'typing...'
                          : (peer?.isOnline ?? false)
                              ? 'Online'
                              : peer != null
                                  ? '@${peer.username}'
                                  : '',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: isTyping || (peer?.isOnline ?? false)
                                ? AppColors.accent
                                : null,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Search messages',
            icon: Icon(_showSearch ? Icons.close_rounded : Icons.search_rounded),
            onPressed: () {
              setState(() => _showSearch = !_showSearch);
              if (!_showSearch && _searchController.text.isNotEmpty) {
                _searchController.clear();
                notifier.loadInitial(search: '');
              }
            },
          ),
          if (state.conversation != null)
            PopupMenuButton<String>(
              onSelected: (value) async {
                final convNotifier = ref.read(conversationsProvider.notifier);
                if (value == 'mute') {
                  await convNotifier.toggleMute(widget.conversationId);
                  await notifier.loadInitial();
                } else if (value == 'archive') {
                  await convNotifier.toggleArchive(widget.conversationId);
                  if (context.mounted && context.canPop()) context.pop();
                }
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'mute',
                  child: Text(
                    state.conversation!.isMuted ? 'Unmute chat' : 'Mute chat',
                  ),
                ),
                const PopupMenuItem(
                  value: 'archive',
                  child: Text('Archive chat'),
                ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          if (_showSearch)
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                AppSpacing.xs,
              ),
              child: TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                decoration: const InputDecoration(
                  hintText: 'Search in conversation...',
                  prefixIcon: Icon(Icons.search_rounded),
                  isDense: true,
                ),
              ),
            ),
          Expanded(
            child: _buildMessagesList(state, currentUserId, notifier),
          ),
          if (isTyping)
            Align(
              alignment: Alignment.centerLeft,
              child: TypingIndicator(
                label: peer != null ? '@${peer.username} is typing' : 'typing',
              ),
            ),
          MessageInput(
            replyingTo: state.replyingTo,
            editingMessage: state.editingMessage,
            uploadProgress: _uploadProgress,
            onCancelReplyOrEdit: () {
              notifier.setReplyingTo(null);
              notifier.setEditingMessage(null);
            },
            onTypingChanged: notifier.notifyTyping,
            onSendText: (text) => notifier.sendMessage(
              type: ChatMessageType.text,
              content: text,
            ),
            onUploadAndSendFile: _uploadAndSendFile,
          ),
        ],
      ),
    );
  }

  Widget _buildMessagesList(
    ChatMessagesState state,
    String currentUserId,
    ChatMessagesNotifier notifier,
  ) {
    if (state.isLoading && state.messages.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.messages.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Text(
            state.searchQuery.isNotEmpty
                ? 'No messages match "${state.searchQuery}".'
                : 'Say hello! Messages appear here in real time.',
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ),
      );
    }

    return ListView.builder(
      controller: _scrollController,
      reverse: true,
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
      itemCount: state.messages.length + (state.isLoadingMore ? 1 : 0),
      itemBuilder: (context, index) {
        if (index >= state.messages.length) {
          return const Padding(
            padding: EdgeInsets.all(AppSpacing.md),
            child: Center(child: CircularProgressIndicator()),
          );
        }

        final message = state.messages[index];
        final isMine = message.senderId == currentUserId;

        return MessageBubble(
          key: ValueKey('msg-${message.id}'),
          message: message,
          isMine: isMine,
          onReply: () => notifier.setReplyingTo(message),
          onEdit: isMine && message.type == ChatMessageType.text
              ? () => notifier.setEditingMessage(message)
              : null,
          onDelete: isMine ? () => notifier.deleteMessage(message.id) : null,
          onToggleReaction: (emoji) =>
              notifier.toggleReaction(message.id, emoji),
          onTapSharedPost: (postId) =>
              context.push(AppRoutes.postDetail(postId)),
        );
      },
    );
  }
}

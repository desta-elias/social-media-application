import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../authentication/presentation/auth_provider.dart';
import '../providers/conversations_provider.dart';
import '../widgets/conversation_tile.dart';

class ConversationsScreen extends ConsumerStatefulWidget {
  const ConversationsScreen({super.key});

  @override
  ConsumerState<ConversationsScreen> createState() =>
      _ConversationsScreenState();
}

class _ConversationsScreenState extends ConsumerState<ConversationsScreen> {
  final _searchController = TextEditingController();
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _onSearchChanged(String value) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 300), () {
      ref.read(conversationsProvider.notifier).loadInitial(search: value);
    });
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(conversationsProvider);
    final currentUserId = ref.watch(authStateProvider).user?.id ?? '';
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: Text(state.showArchived ? 'Archived Chats' : 'Messages'),
        actions: [
          IconButton(
            tooltip: state.showArchived ? 'Active chats' : 'Archived chats',
            icon: Icon(
              state.showArchived
                  ? Icons.inbox_outlined
                  : Icons.archive_outlined,
            ),
            onPressed: () {
              ref
                  .read(conversationsProvider.notifier)
                  .loadInitial(showArchived: !state.showArchived);
            },
          ),
          IconButton(
            key: const ValueKey('new-chat-btn'),
            tooltip: 'New message',
            icon: const Icon(Icons.edit_note_rounded),
            onPressed: () => context.push(AppRoutes.newChat),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: TextField(
              key: const ValueKey('chat-conversations-search'),
              controller: _searchController,
              onChanged: _onSearchChanged,
              decoration: InputDecoration(
                hintText: 'Search conversations or messages...',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchController.text.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear_rounded),
                        onPressed: () {
                          _searchController.clear();
                          _onSearchChanged('');
                        },
                      )
                    : null,
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                ),
              ),
            ),
          ),
          Expanded(
            child: _buildBody(state, currentUserId, theme),
          ),
        ],
      ),
    );
  }

  Widget _buildBody(
    ConversationsState state,
    String currentUserId,
    ThemeData theme,
  ) {
    if (state.isLoading && state.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.errorMessage != null && state.items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(state.errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: () =>
                    ref.read(conversationsProvider.notifier).refresh(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (state.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => ref.read(conversationsProvider.notifier).refresh(),
        child: ListView(
          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.55,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.chat_bubble_outline_rounded,
                        size: 52,
                        color: AppColors.accent,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        state.showArchived
                            ? 'No archived conversations'
                            : 'No conversations yet',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Message people directly from their profile or start a new chat.',
                        style: theme.textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FilledButton.icon(
                        onPressed: () => context.push(AppRoutes.newChat),
                        icon: const Icon(Icons.add_comment_outlined),
                        label: const Text('Start a Chat'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return RefreshIndicator(
      onRefresh: () => ref.read(conversationsProvider.notifier).refresh(),
      child: ListView.separated(
        itemCount: state.items.length + (state.hasMore ? 1 : 0),
        separatorBuilder: (_, __) => const Divider(height: 1),
        itemBuilder: (context, index) {
          if (index >= state.items.length) {
            return Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Center(
                child: OutlinedButton(
                  onPressed: () =>
                      ref.read(conversationsProvider.notifier).loadMore(),
                  child: state.isLoadingMore
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('Load more'),
                ),
              ),
            );
          }

          final conv = state.items[index];
          final typingUsers = state.typingUsersByConversation[conv.id];
          final isTyping = typingUsers != null && typingUsers.isNotEmpty;

          return ConversationTile(
            conversation: conv,
            currentUserId: currentUserId,
            isPeerTyping: isTyping,
            onTap: () => context.push(AppRoutes.chatConversation(conv.id)),
            onToggleMute: () =>
                ref.read(conversationsProvider.notifier).toggleMute(conv.id),
            onToggleArchive: () =>
                ref.read(conversationsProvider.notifier).toggleArchive(conv.id),
            onDelete: () => ref
                .read(conversationsProvider.notifier)
                .deleteConversation(conv.id),
          );
        },
      ),
    );
  }
}

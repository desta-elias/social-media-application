import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../../authentication/presentation/auth_provider.dart';
import '../../domain/comment_model.dart';
import '../comments_provider.dart';

class CommentsSection extends ConsumerStatefulWidget {
  const CommentsSection({
    super.key,
    required this.postId,
    required this.commentsEnabled,
  });

  final String postId;
  final bool commentsEnabled;

  @override
  ConsumerState<CommentsSection> createState() => _CommentsSectionState();
}

class _CommentsSectionState extends ConsumerState<CommentsSection> {
  final _inputController = TextEditingController();
  CommentModel? _replyTarget;

  @override
  void dispose() {
    _inputController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final text = _inputController.text.trim();
    if (text.isEmpty) return;

    final notifier = ref.read(commentsProvider(widget.postId).notifier);
    final success = _replyTarget == null
        ? await notifier.addComment(text)
        : await notifier.addReply(_replyTarget!.id, text);

    if (success && mounted) {
      _inputController.clear();
      setState(() => _replyTarget = null);
    }
  }

  Future<void> _showEditDialog(CommentModel comment) async {
    final editController = TextEditingController(text: comment.content);
    final updatedText = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Edit Comment'),
        content: TextField(
          controller: editController,
          maxLines: 3,
          maxLength: 1000,
          decoration: const InputDecoration(hintText: 'Update your comment...'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(editController.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    editController.dispose();

    if (updatedText != null && updatedText.isNotEmpty) {
      await ref
          .read(commentsProvider(widget.postId).notifier)
          .editComment(comment.id, updatedText);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(commentsProvider(widget.postId));
    final currentUserId = ref.watch(authStateProvider).user?.id;
    final theme = Theme.of(context);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.md,
            vertical: AppSpacing.sm,
          ),
          child: Text(
            'Comments',
            style: theme.textTheme.titleMedium,
          ),
        ),
        if (!widget.commentsEnabled)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.sm,
            ),
            child: Text(
              'Comments are turned off for this post.',
              style: theme.textTheme.bodyMedium,
            ),
          )
        else ...[
          if (_replyTarget != null)
            Container(
              margin: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              decoration: BoxDecoration(
                color: AppColors.accentSoft,
                borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Replying to @${_replyTarget!.author.username}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: AppColors.accent,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    onPressed: () => setState(() => _replyTarget = null),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('comment-input'),
                    controller: _inputController,
                    maxLines: 3,
                    minLines: 1,
                    enabled: !state.isSubmitting,
                    decoration: InputDecoration(
                      hintText: _replyTarget == null
                          ? 'Add a comment...'
                          : 'Write a reply...',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                IconButton.filled(
                  key: const ValueKey('send-comment-btn'),
                  onPressed: state.isSubmitting ? null : _submit,
                  icon: state.isSubmitting
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
        ],
        if (state.errorMessage != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Text(
              state.errorMessage!,
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.error),
            ),
          ),
        if (state.isLoading && state.items.isEmpty)
          const Padding(
            padding: EdgeInsets.all(AppSpacing.lg),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (state.items.isEmpty)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Center(
              child: Text(
                'No comments yet. Start the conversation!',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          )
        else
          ...state.items.map(
            (comment) => _CommentTile(
              comment: comment,
              currentUserId: currentUserId,
              onReply: widget.commentsEnabled
                  ? () => setState(() => _replyTarget = comment)
                  : null,
              onEdit: (target) => _showEditDialog(target),
              onDelete: (target) => ref
                  .read(commentsProvider(widget.postId).notifier)
                  .deleteComment(target.id),
            ),
          ),
        if (state.hasMore)
          Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: TextButton(
              onPressed: state.isLoading
                  ? null
                  : () => ref
                      .read(commentsProvider(widget.postId).notifier)
                      .load(page: state.page + 1),
              child: const Text('Load more comments'),
            ),
          ),
      ],
    );
  }
}

class _CommentTile extends StatelessWidget {
  const _CommentTile({
    required this.comment,
    required this.currentUserId,
    this.onReply,
    required this.onEdit,
    required this.onDelete,
  });

  final CommentModel comment;
  final String? currentUserId;
  final VoidCallback? onReply;
  final void Function(CommentModel) onEdit;
  final void Function(CommentModel) onDelete;

  @override
  Widget build(BuildContext context) {
    final isOwner = currentUserId != null && comment.userId == currentUserId;
    final theme = Theme.of(context);

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              GestureDetector(
                onTap: () => context.push(
                  AppRoutes.profileByUsername(comment.author.username),
                ),
                child: AppAvatar(
                  name: comment.author.fullName,
                  imageUrl: comment.author.avatarUrl != null
                      ? AppConfig.resolveMediaUrl(comment.author.avatarUrl!)
                      : null,
                  radius: 16,
                ),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          '@${comment.author.username}',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const Spacer(),
                        if (isOwner)
                          PopupMenuButton<String>(
                            padding: EdgeInsets.zero,
                            iconSize: 18,
                            onSelected: (v) {
                              if (v == 'edit') onEdit(comment);
                              if (v == 'delete') onDelete(comment);
                            },
                            itemBuilder: (_) => const [
                              PopupMenuItem(value: 'edit', child: Text('Edit')),
                              PopupMenuItem(
                                value: 'delete',
                                child: Text(
                                  'Delete',
                                  style: TextStyle(color: AppColors.error),
                                ),
                              ),
                            ],
                          ),
                      ],
                    ),
                    Text(comment.content, style: theme.textTheme.bodyMedium),
                    if (onReply != null)
                      TextButton(
                        style: TextButton.styleFrom(
                          padding: EdgeInsets.zero,
                          minimumSize: const Size(48, 28),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        onPressed: onReply,
                        child: const Text('Reply'),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (comment.replies.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(left: 36, top: AppSpacing.xs),
              child: Column(
                children: comment.replies.map((reply) {
                  final isReplyOwner =
                      currentUserId != null && reply.userId == currentUserId;
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        AppAvatar(
                          name: reply.author.fullName,
                          imageUrl: reply.author.avatarUrl != null
                              ? AppConfig.resolveMediaUrl(
                                  reply.author.avatarUrl!,
                                )
                              : null,
                          radius: 13,
                        ),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '@${reply.author.username}',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(reply.content, style: theme.textTheme.bodySmall),
                            ],
                          ),
                        ),
                        if (isReplyOwner)
                          IconButton(
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 16,
                              color: AppColors.error,
                            ),
                            onPressed: () => onDelete(reply),
                          ),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ),
        ],
      ),
    );
  }
}

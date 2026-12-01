import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../domain/chat_models.dart';

class MessageBubble extends StatelessWidget {
  const MessageBubble({
    super.key,
    required this.message,
    required this.isMine,
    this.onReply,
    this.onEdit,
    this.onDelete,
    this.onToggleReaction,
    this.onTapSharedPost,
  });

  final ChatMessageModel message;
  final bool isMine;
  final VoidCallback? onReply;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final void Function(String emoji)? onToggleReaction;
  final void Function(String postId)? onTapSharedPost;

  static const List<String> _quickEmojis = ['❤️', '👍', '😂', '😮', '😢', '🔥'];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final bubbleColor = isMine
        ? AppColors.accent
        : theme.colorScheme.surfaceContainerHighest;
    final foregroundColor = isMine
        ? Colors.white
        : theme.colorScheme.onSurface;

    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 4,
      ),
      child: Row(
        mainAxisAlignment:
            isMine ? MainAxisAlignment.end : MainAxisAlignment.start,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          if (!isMine) ...[
            AppAvatar(
              name: message.sender.fullName,
              imageUrl: message.sender.avatarUrl != null
                  ? AppConfig.resolveMediaUrl(message.sender.avatarUrl!)
                  : null,
              radius: 14,
            ),
            const SizedBox(width: AppSpacing.xs),
          ],
          Flexible(
            child: Column(
              crossAxisAlignment:
                  isMine ? CrossAxisAlignment.end : CrossAxisAlignment.start,
              children: [
                GestureDetector(
                  onLongPress: message.isDeleted
                      ? null
                      : () => _showMessageActions(context),
                  child: Container(
                    constraints: const BoxConstraints(maxWidth: 300),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm,
                    ),
                    decoration: BoxDecoration(
                      color: message.isDeleted
                          ? theme.colorScheme.surfaceContainerLow
                          : bubbleColor,
                      borderRadius: BorderRadius.only(
                        topLeft: const Radius.circular(16),
                        topRight: const Radius.circular(16),
                        bottomLeft: Radius.circular(isMine ? 16 : 4),
                        bottomRight: Radius.circular(isMine ? 4 : 16),
                      ),
                      border: message.isDeleted
                          ? Border.all(
                              color: theme.dividerColor,
                            )
                          : null,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (message.replyTo != null && !message.isDeleted)
                          _ReplyPreviewBox(
                            reply: message.replyTo!,
                            isMine: isMine,
                          ),
                        if (message.isDeleted)
                          Text(
                            'This message was deleted',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontStyle: FontStyle.italic,
                              color: theme.textTheme.bodySmall?.color,
                            ),
                          )
                        else ...[
                          if (message.attachments.isNotEmpty)
                            ...message.attachments.map(
                              (att) => _AttachmentView(
                                attachment: att,
                                isMine: isMine,
                              ),
                            ),
                          if (message.sharedPost != null)
                            _SharedPostCard(
                              post: message.sharedPost!,
                              isMine: isMine,
                              onTap: message.sharedPost!.available
                                  ? () => onTapSharedPost?.call(
                                        message.sharedPost!.id,
                                      )
                                  : null,
                            ),
                          if (message.content != null &&
                              message.content!.trim().isNotEmpty)
                            Text(
                              message.content!,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: foregroundColor,
                              ),
                            ),
                        ],
                        const SizedBox(height: 4),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (message.isEdited)
                              Padding(
                                padding: const EdgeInsets.only(right: 4),
                                child: Text(
                                  'edited',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: isMine
                                        ? Colors.white70
                                        : theme.textTheme.bodySmall?.color,
                                    fontSize: 10,
                                  ),
                                ),
                              ),
                            Text(
                              _formatTime(message.createdAt),
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isMine && !message.isDeleted
                                    ? Colors.white70
                                    : theme.textTheme.bodySmall?.color,
                                fontSize: 10,
                              ),
                            ),
                            if (isMine && !message.isDeleted) ...[
                              const SizedBox(width: 4),
                              _StatusIcon(status: message.status),
                            ],
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                if (message.reactions.isNotEmpty && !message.isDeleted)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Wrap(
                      spacing: 4,
                      children: message.reactions.map((reaction) {
                        return InkWell(
                          onTap: () => onToggleReaction?.call(reaction.emoji),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: reaction.reactedByMe
                                  ? AppColors.accent.withValues(alpha: 0.16)
                                  : theme.colorScheme.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(12),
                              border: reaction.reactedByMe
                                  ? Border.all(color: AppColors.accent)
                                  : null,
                            ),
                            child: Text(
                              '${reaction.emoji} ${reaction.count}',
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                        );
                      }).toList(),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showMessageActions(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: _quickEmojis.map((emoji) {
                  return InkWell(
                    onTap: () {
                      Navigator.of(ctx).pop();
                      onToggleReaction?.call(emoji);
                    },
                    borderRadius: BorderRadius.circular(20),
                    child: Padding(
                      padding: const EdgeInsets.all(6),
                      child: Text(emoji, style: const TextStyle(fontSize: 24)),
                    ),
                  );
                }).toList(),
              ),
            ),
            const Divider(height: 1),
            if (onReply != null)
              ListTile(
                leading: const Icon(Icons.reply_rounded),
                title: const Text('Reply'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onReply?.call();
                },
              ),
            if (isMine && onEdit != null)
              ListTile(
                leading: const Icon(Icons.edit_outlined),
                title: const Text('Edit'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onEdit?.call();
                },
              ),
            if (isMine && onDelete != null)
              ListTile(
                leading: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppColors.error,
                ),
                title: const Text(
                  'Delete',
                  style: TextStyle(color: AppColors.error),
                ),
                onTap: () {
                  Navigator.of(ctx).pop();
                  onDelete?.call();
                },
              ),
          ],
        ),
      ),
    );
  }

  static String _formatTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({required this.status});

  final ChatMessageStatus status;

  @override
  Widget build(BuildContext context) {
    switch (status) {
      case ChatMessageStatus.sending:
        return const Icon(Icons.schedule_rounded, size: 13, color: Colors.white70);
      case ChatMessageStatus.failed:
        return const Icon(Icons.error_outline_rounded, size: 13, color: AppColors.error);
      case ChatMessageStatus.sent:
        return const Icon(Icons.check_rounded, size: 14, color: Colors.white70);
      case ChatMessageStatus.delivered:
        return const Icon(Icons.done_all_rounded, size: 14, color: Colors.white70);
      case ChatMessageStatus.read:
        return const Icon(Icons.done_all_rounded, size: 14, color: Color(0xFF93C5FD));
    }
  }
}

class _ReplyPreviewBox extends StatelessWidget {
  const _ReplyPreviewBox({
    required this.reply,
    required this.isMine,
  });

  final ReplyMessagePreviewModel reply;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: isMine
            ? Colors.black.withValues(alpha: 0.18)
            : theme.colorScheme.surface.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
        border: Border(
          left: BorderSide(
            color: isMine ? Colors.white : AppColors.accent,
            width: 3,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '@${reply.senderUsername}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: isMine ? Colors.white : AppColors.accent,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            reply.isDeleted
                ? 'Deleted message'
                : (reply.content ?? reply.type.apiValue),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: isMine ? Colors.white70 : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _AttachmentView extends StatelessWidget {
  const _AttachmentView({
    required this.attachment,
    required this.isMine,
  });

  final MessageAttachmentModel attachment;
  final bool isMine;

  @override
  Widget build(BuildContext context) {
    final resolvedUrl = AppConfig.resolveMediaUrl(attachment.mediaUrl);

    if (attachment.mediaType == ChatAttachmentMediaType.image) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: GestureDetector(
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => Dialog(
              child: InteractiveViewer(
                child: CachedNetworkImage(imageUrl: resolvedUrl),
              ),
            ),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(10),
            child: CachedNetworkImage(
              imageUrl: resolvedUrl,
              width: 220,
              height: 180,
              fit: BoxFit.cover,
              errorWidget: (_, __, ___) => const SizedBox(
                width: 220,
                height: 100,
                child: Center(child: Icon(Icons.broken_image_outlined)),
              ),
            ),
          ),
        ),
      );
    }

    if (attachment.mediaType == ChatAttachmentMediaType.video) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: InkWell(
          onTap: () => showDialog<void>(
            context: context,
            builder: (_) => _VideoPlayerDialog(url: resolvedUrl),
          ),
          child: Container(
            width: 220,
            padding: const EdgeInsets.all(AppSpacing.sm),
            decoration: BoxDecoration(
              color: Colors.black26,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                const Icon(Icons.play_circle_fill_rounded, color: Colors.white, size: 32),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    attachment.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Container(
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: isMine
              ? Colors.black.withValues(alpha: 0.16)
              : Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.insert_drive_file_outlined,
              color: isMine ? Colors.white : AppColors.accent,
            ),
            const SizedBox(width: AppSpacing.sm),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    attachment.fileName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      color: isMine ? Colors.white : null,
                    ),
                  ),
                  Text(
                    _formatBytes(attachment.fileSize),
                    style: TextStyle(
                      fontSize: 11,
                      color: isMine ? Colors.white70 : null,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  static String _formatBytes(int bytes) {
    if (bytes < 1024) return '$bytes B';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }
}

class _VideoPlayerDialog extends StatefulWidget {
  const _VideoPlayerDialog({required this.url});

  final String url;

  @override
  State<_VideoPlayerDialog> createState() => _VideoPlayerDialogState();
}

class _VideoPlayerDialogState extends State<_VideoPlayerDialog> {
  late final VideoPlayerController _controller;
  bool _initialized = false;

  @override
  void initState() {
    super.initState();
    _controller = VideoPlayerController.networkUrl(Uri.parse(widget.url))
      ..initialize().then((_) {
        if (mounted) {
          setState(() => _initialized = true);
          _controller.play();
        }
      });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: AspectRatio(
        aspectRatio: _initialized ? _controller.value.aspectRatio : 16 / 9,
        child: _initialized
            ? VideoPlayer(_controller)
            : const Center(child: CircularProgressIndicator()),
      ),
    );
  }
}

class _SharedPostCard extends StatelessWidget {
  const _SharedPostCard({
    required this.post,
    required this.isMine,
    this.onTap,
  });

  final SharedPostPreviewModel post;
  final bool isMine;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        width: 230,
        margin: const EdgeInsets.only(bottom: 6),
        padding: const EdgeInsets.all(AppSpacing.sm),
        decoration: BoxDecoration(
          color: isMine
              ? Colors.black.withValues(alpha: 0.16)
              : theme.colorScheme.surface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: !post.available
            ? Row(
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 18,
                    color: isMine ? Colors.white70 : null,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Expanded(
                    child: Text(
                      'Post unavailable or private',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isMine ? Colors.white70 : null,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(
                    children: [
                      AppAvatar(
                        name: post.authorFullName ?? 'User',
                        imageUrl: post.authorAvatarUrl != null
                            ? AppConfig.resolveMediaUrl(post.authorAvatarUrl!)
                            : null,
                        radius: 12,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '@${post.authorUsername ?? 'user'}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: isMine ? Colors.white : null,
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (post.thumbnailUrl != null) ...[
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: CachedNetworkImage(
                        imageUrl: AppConfig.resolveMediaUrl(post.thumbnailUrl!),
                        height: 110,
                        width: double.infinity,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ],
                  if (post.caption != null && post.caption!.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      post.caption!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isMine ? Colors.white : null,
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }
}

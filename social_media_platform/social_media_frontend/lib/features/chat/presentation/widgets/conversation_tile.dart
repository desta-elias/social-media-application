import 'package:flutter/material.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../domain/chat_models.dart';

class ConversationTile extends StatelessWidget {
  const ConversationTile({
    super.key,
    required this.conversation,
    required this.currentUserId,
    this.isPeerTyping = false,
    required this.onTap,
    this.onToggleMute,
    this.onToggleArchive,
    this.onDelete,
  });

  final ConversationModel conversation;
  final String currentUserId;
  final bool isPeerTyping;
  final VoidCallback onTap;
  final VoidCallback? onToggleMute;
  final VoidCallback? onToggleArchive;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final peer = conversation.otherParticipant;
    final avatarUrl = conversation.displayAvatarUrl != null
        ? AppConfig.resolveMediaUrl(conversation.displayAvatarUrl!)
        : null;
    final hasUnread = conversation.unreadCount > 0;

    return ListTile(
      key: ValueKey('conversation-tile-${conversation.id}'),
      onTap: onTap,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.xs,
      ),
      leading: Stack(
        clipBehavior: Clip.none,
        children: [
          AppAvatar(
            name: conversation.displayTitle,
            imageUrl: avatarUrl,
            radius: 24,
          ),
          if (peer?.isOnline ?? false)
            Positioned(
              right: 0,
              bottom: 0,
              child: Container(
                width: 13,
                height: 13,
                decoration: BoxDecoration(
                  color: const Color(0xFF22C55E),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: theme.scaffoldBackgroundColor,
                    width: 2,
                  ),
                ),
              ),
            ),
        ],
      ),
      title: Row(
        children: [
          Expanded(
            child: Text(
              conversation.displayTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: hasUnread ? FontWeight.w700 : FontWeight.w600,
              ),
            ),
          ),
          if (conversation.isMuted)
            const Padding(
              padding: EdgeInsets.only(left: 4),
              child: Icon(Icons.volume_off_rounded, size: 15),
            ),
          const SizedBox(width: AppSpacing.xs),
          Text(
            _formatTimestamp(
              conversation.lastMessage?.createdAt ?? conversation.updatedAt,
            ),
            style: theme.textTheme.labelSmall?.copyWith(
              color: hasUnread ? AppColors.accent : null,
            ),
          ),
        ],
      ),
      subtitle: Row(
        children: [
          Expanded(
            child: Text(
              isPeerTyping ? 'typing...' : _previewText(conversation.lastMessage),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: isPeerTyping ? AppColors.accent : null,
                fontStyle: isPeerTyping || (conversation.lastMessage?.isDeleted ?? false)
                    ? FontStyle.italic
                    : FontStyle.normal,
                fontWeight: hasUnread ? FontWeight.w600 : FontWeight.normal,
              ),
            ),
          ),
          if (hasUnread)
            Container(
              margin: const EdgeInsets.only(left: AppSpacing.sm),
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: AppColors.accent,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                conversation.unreadCount > 99
                    ? '99+'
                    : conversation.unreadCount.toString(),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
      trailing: PopupMenuButton<String>(
        icon: const Icon(Icons.more_vert_rounded, size: 20),
        onSelected: (value) {
          if (value == 'mute') {
            onToggleMute?.call();
          } else if (value == 'archive') {
            onToggleArchive?.call();
          } else if (value == 'delete') {
            onDelete?.call();
          }
        },
        itemBuilder: (context) => [
          PopupMenuItem(
            value: 'mute',
            child: Text(conversation.isMuted ? 'Unmute' : 'Mute'),
          ),
          PopupMenuItem(
            value: 'archive',
            child: Text(conversation.isArchived ? 'Unarchive' : 'Archive'),
          ),
          const PopupMenuItem(
            value: 'delete',
            child: Text(
              'Delete Chat',
              style: TextStyle(color: AppColors.error),
            ),
          ),
        ],
      ),
    );
  }

  String _previewText(ChatMessageModel? msg) {
    if (msg == null) return 'Start a conversation';
    if (msg.isDeleted) return 'This message was deleted';

    final prefix = msg.senderId == currentUserId ? 'You: ' : '';
    switch (msg.type) {
      case ChatMessageType.image:
        return '$prefix📷 Photo';
      case ChatMessageType.video:
        return '$prefix🎥 Video';
      case ChatMessageType.file:
        final fileName = msg.attachments.firstOrNull?.fileName;
        return '$prefix📎 ${fileName ?? 'File'}';
      case ChatMessageType.postShare:
        return '${prefix}Shared a post';
      case ChatMessageType.system:
        return msg.content ?? 'System update';
      case ChatMessageType.text:
        return '$prefix${msg.content ?? ''}';
    }
  }

  static String _formatTimestamp(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inDays == 0 && now.day == dt.day) {
      final hh = dt.hour.toString().padLeft(2, '0');
      final mm = dt.minute.toString().padLeft(2, '0');
      return '$hh:$mm';
    }
    if (diff.inDays < 7) {
      const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      return days[dt.weekday - 1];
    }
    return '${dt.month}/${dt.day}';
  }
}

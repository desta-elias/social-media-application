import 'package:flutter/material.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../../chat/presentation/widgets/share_post_sheet.dart';
import '../../domain/post_model.dart';
import 'post_media_gallery.dart';

class PostCard extends StatelessWidget {
  const PostCard({
    super.key,
    required this.post,
    required this.isOwner,
    this.onTapPost,
    this.onTapAuthor,
    this.onToggleLike,
    this.onTapLikesCount,
    this.onTapComment,
    this.onToggleBookmark,
    this.onShareToChat,
    this.onEditPost,
    this.onDeletePost,
  });

  final PostModel post;
  final bool isOwner;
  final VoidCallback? onTapPost;
  final VoidCallback? onTapAuthor;
  final VoidCallback? onToggleLike;
  final VoidCallback? onTapLikesCount;
  final VoidCallback? onTapComment;
  final VoidCallback? onToggleBookmark;
  final VoidCallback? onShareToChat;
  final VoidCallback? onEditPost;
  final VoidCallback? onDeletePost;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final avatarUrl = post.author.avatarUrl != null
        ? AppConfig.resolveMediaUrl(post.author.avatarUrl!)
        : null;

    return Card(
      margin: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: AppSpacing.sm,
      ),
      child: InkWell(
        onTap: onTapPost,
        borderRadius: BorderRadius.circular(AppSpacing.radiusMd),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  GestureDetector(
                    onTap: onTapAuthor,
                    child: AppAvatar(
                      name: post.author.fullName,
                      imageUrl: avatarUrl,
                      radius: 20,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: GestureDetector(
                      onTap: onTapAuthor,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            post.author.fullName,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '@${post.author.username} · ${_formatTimeAgo(post.createdAt)}',
                                  style: theme.textTheme.bodySmall,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              if (post.visibility != PostVisibility.public) ...[
                                const SizedBox(width: 6),
                                Icon(
                                  post.visibility == PostVisibility.private
                                      ? Icons.lock_outline_rounded
                                      : Icons.group_outlined,
                                  size: 14,
                                  color: theme.textTheme.bodySmall?.color,
                                ),
                              ],
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  PopupMenuButton<String>(
                    icon: const Icon(Icons.more_horiz_rounded),
                    onSelected: (value) {
                      if (value == 'edit') {
                        onEditPost?.call();
                      } else if (value == 'delete') {
                        onDeletePost?.call();
                      } else if (value == 'profile') {
                        onTapAuthor?.call();
                      }
                    },
                    itemBuilder: (context) => [
                      if (isOwner) ...[
                        const PopupMenuItem(
                          value: 'edit',
                          child: Text('Edit Post'),
                        ),
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text(
                            'Delete Post',
                            style: TextStyle(color: AppColors.error),
                          ),
                        ),
                      ] else
                        const PopupMenuItem(
                          value: 'profile',
                          child: Text('View Profile'),
                        ),
                    ],
                  ),
                ],
              ),
              if (post.caption != null && post.caption!.trim().isNotEmpty) ...[
                const SizedBox(height: AppSpacing.sm),
                Text(
                  post.caption!,
                  style: theme.textTheme.bodyLarge,
                ),
              ],
              if (post.media.isNotEmpty) ...[
                const SizedBox(height: AppSpacing.md),
                PostMediaGallery(media: post.media),
              ],
              const SizedBox(height: AppSpacing.sm),
              Row(
                children: [
                  IconButton(
                    key: ValueKey('like-btn-${post.id}'),
                    onPressed: onToggleLike,
                    icon: Icon(
                      post.isLikedByMe
                          ? Icons.favorite_rounded
                          : Icons.favorite_border_rounded,
                      color: post.isLikedByMe ? AppColors.accent : null,
                    ),
                    tooltip: 'Like',
                  ),
                  GestureDetector(
                    onTap: onTapLikesCount,
                    child: Padding(
                      padding: const EdgeInsets.only(right: AppSpacing.md),
                      child: Text(
                        '${post.likesCount}',
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                  ),
                  IconButton(
                    key: ValueKey('comment-btn-${post.id}'),
                    onPressed: onTapComment ?? onTapPost,
                    icon: const Icon(Icons.chat_bubble_outline_rounded),
                    tooltip: 'Comments',
                  ),
                  Padding(
                    padding: const EdgeInsets.only(right: AppSpacing.md),
                    child: Text(
                      '${post.commentsCount}',
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                  IconButton(
                    key: ValueKey('share-btn-${post.id}'),
                    onPressed: onShareToChat ??
                        () => showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              builder: (_) => SharePostSheet(post: post),
                            ),
                    icon: const Icon(Icons.send_outlined),
                    tooltip: 'Share to chat',
                  ),
                  const Spacer(),
                  IconButton(
                    key: ValueKey('bookmark-btn-${post.id}'),
                    onPressed: onToggleBookmark,
                    icon: Icon(
                      post.isBookmarkedByMe
                          ? Icons.bookmark_rounded
                          : Icons.bookmark_border_rounded,
                      color: post.isBookmarkedByMe ? AppColors.accent : null,
                    ),
                    tooltip: 'Bookmark',
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _formatTimeAgo(DateTime timestamp) {
    final diff = DateTime.now().difference(timestamp);
    if (diff.inSeconds < 60) return 'just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return '${timestamp.month}/${timestamp.day}/${timestamp.year}';
  }
}

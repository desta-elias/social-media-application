import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/config/app_config.dart';
import '../../../../core/router/app_routes.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_spacing.dart';
import '../../../../core/widgets/app_avatar.dart';
import '../../../authentication/presentation/auth_provider.dart';
import '../../../comments/presentation/widgets/comments_section.dart';
import '../data/posts_repository.dart';
import '../domain/post_model.dart';
import 'post_providers.dart';
import 'widgets/post_card.dart';

class PostDetailScreen extends ConsumerStatefulWidget {
  const PostDetailScreen({
    super.key,
    required this.postId,
  });

  final String postId;

  @override
  ConsumerState<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends ConsumerState<PostDetailScreen> {
  PostModel? _localOverride;

  Future<void> _toggleLike(PostModel current) async {
    final optimistic = current.copyWith(
      isLikedByMe: !current.isLikedByMe,
      likesCount:
          (current.likesCount + (current.isLikedByMe ? -1 : 1)).clamp(0, 1 << 30),
    );
    setState(() => _localOverride = optimistic);
    try {
      final updated =
          await ref.read(postActionsControllerProvider).toggleLike(current);
      if (mounted) setState(() => _localOverride = updated);
    } catch (e) {
      if (mounted) {
        setState(() => _localOverride = current);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _toggleBookmark(PostModel current) async {
    final optimistic =
        current.copyWith(isBookmarkedByMe: !current.isBookmarkedByMe);
    setState(() => _localOverride = optimistic);
    try {
      final updated =
          await ref.read(postActionsControllerProvider).toggleBookmark(current);
      if (mounted) setState(() => _localOverride = updated);
    } catch (e) {
      if (mounted) {
        setState(() => _localOverride = current);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _editPost(PostModel post) async {
    final captionController = TextEditingController(text: post.caption ?? '');
    var visibility = post.visibility;
    var commentsEnabled = post.commentsEnabled;

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Edit Post'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: captionController,
                  maxLines: 4,
                  maxLength: 2200,
                  decoration: const InputDecoration(labelText: 'Caption'),
                ),
                const SizedBox(height: AppSpacing.sm),
                DropdownButtonFormField<PostVisibility>(
                  value: visibility,
                  decoration: const InputDecoration(labelText: 'Visibility'),
                  items: PostVisibility.values
                      .map(
                        (v) => DropdownMenuItem(
                          value: v,
                          child: Text(v.displayLabel),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDialogState(() => visibility = v);
                  },
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Allow comments'),
                  value: commentsEnabled,
                  onChanged: (v) => setDialogState(() => commentsEnabled = v),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    final nextCaption = captionController.text;
    captionController.dispose();

    if (saved == true) {
      final updated = await ref.read(postActionsControllerProvider).updatePost(
            post.id,
            UpdatePostRequest(
              caption: nextCaption,
              visibility: visibility,
              commentsEnabled: commentsEnabled,
            ),
          );
      if (mounted) setState(() => _localOverride = updated);
    }
  }

  Future<void> _deletePost(PostModel post) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Post?'),
        content: const Text(
          'This post will be removed from your profile and feed.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );

    if (confirm == true) {
      await ref.read(postActionsControllerProvider).deletePost(post);
      if (mounted && context.canPop()) {
        context.pop();
      }
    }
  }

  Future<void> _openLikesSheet(PostModel post) async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => FutureBuilder<List<PostLikeUserModel>>(
        future: ref.read(postsRepositoryProvider).listLikes(post.id),
        builder: (ctx, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const SizedBox(
              height: 240,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          final users = snapshot.data ?? const [];
          if (users.isEmpty) {
            return const SizedBox(
              height: 180,
              child: Center(child: Text('No likes yet.')),
            );
          }
          return ListView.builder(
            itemCount: users.length,
            itemBuilder: (_, index) {
              final user = users[index];
              return ListTile(
                leading: AppAvatar(
                  name: user.fullName,
                  imageUrl: user.avatarUrl != null
                      ? AppConfig.resolveMediaUrl(user.avatarUrl!)
                      : null,
                ),
                title: Text(user.fullName),
                subtitle: Text('@${user.username}'),
                onTap: () {
                  Navigator.of(ctx).pop();
                  context.push(AppRoutes.profileByUsername(user.username));
                },
              );
            },
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final postAsync = ref.watch(postDetailProvider(widget.postId));
    final currentUserId = ref.watch(authStateProvider).user?.id;

    return Scaffold(
      appBar: AppBar(title: const Text('Post')),
      body: postAsync.when(
        data: (loadedPost) {
          final post = _localOverride ?? loadedPost;
          final isOwner = currentUserId == post.userId;

          return RefreshIndicator(
            onRefresh: () async {
              setState(() => _localOverride = null);
              ref.invalidate(postDetailProvider(widget.postId));
            },
            child: ListView(
              children: [
                PostCard(
                  post: post,
                  isOwner: isOwner,
                  onTapAuthor: () => context.push(
                    AppRoutes.profileByUsername(post.author.username),
                  ),
                  onToggleLike: () => _toggleLike(post),
                  onTapLikesCount: () => _openLikesSheet(post),
                  onToggleBookmark: () => _toggleBookmark(post),
                  onEditPost: isOwner ? () => _editPost(post) : null,
                  onDeletePost: isOwner ? () => _deletePost(post) : null,
                ),
                const Divider(),
                CommentsSection(
                  postId: post.id,
                  commentsEnabled: post.commentsEnabled,
                ),
                const SizedBox(height: AppSpacing.xl),
              ],
            ),
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.lock_outline_rounded,
                  size: 48,
                  color: AppColors.error,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(error.toString(), textAlign: TextAlign.center),
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  onPressed: () =>
                      ref.invalidate(postDetailProvider(widget.postId)),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

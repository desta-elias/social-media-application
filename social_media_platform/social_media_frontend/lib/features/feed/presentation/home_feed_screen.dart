import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../authentication/presentation/auth_provider.dart';
import '../../posts/domain/post_model.dart';
import '../../posts/presentation/post_providers.dart';
import '../../posts/presentation/widgets/post_card.dart';
import 'feed_provider.dart';

class HomeFeedScreen extends ConsumerStatefulWidget {
  const HomeFeedScreen({super.key});

  @override
  ConsumerState<HomeFeedScreen> createState() => _HomeFeedScreenState();
}

class _HomeFeedScreenState extends ConsumerState<HomeFeedScreen> {
  final _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scrollController
      ..removeListener(_onScroll)
      ..dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final threshold = _scrollController.position.maxScrollExtent - 320;
    if (_scrollController.position.pixels >= threshold) {
      ref.read(feedProvider.notifier).loadMore();
    }
  }

  Future<void> _editPost(PostModel post) async {
    final controller = TextEditingController(text: post.caption ?? '');
    var visibility = post.visibility;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Edit Post'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: controller,
                maxLines: 4,
                maxLength: 2200,
                decoration: const InputDecoration(labelText: 'Caption'),
              ),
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
            ],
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

    final nextCaption = controller.text;
    controller.dispose();

    if (confirmed == true) {
      await ref.read(postActionsControllerProvider).updatePost(
            post.id,
            UpdatePostRequest(caption: nextCaption, visibility: visibility),
          );
    }
  }

  Future<void> _deletePost(PostModel post) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Post?'),
        content: const Text('This action removes the post from your profile and feed.'),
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

    if (confirmed == true) {
      await ref.read(postActionsControllerProvider).deletePost(post);
    }
  }

  @override
  Widget build(BuildContext context) {
    final feedState = ref.watch(feedProvider);
    final currentUserId = ref.watch(authStateProvider).user?.id;
    final theme = Theme.of(context);

    ref.listen<FeedState>(feedProvider, (prev, next) {
      if (next.actionErrorMessage != null &&
          next.actionErrorMessage != prev?.actionErrorMessage) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(next.actionErrorMessage!)),
        );
        ref.read(feedProvider.notifier).clearActionError();
      }
    });

    return Scaffold(
      appBar: AppBar(
        title: Text(
          AppConfig.appName,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w800,
            letterSpacing: -0.5,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Follow requests',
            onPressed: () => context.push(AppRoutes.followRequests),
            icon: const Icon(Icons.person_add_alt_1_outlined),
          ),
          IconButton(
            tooltip: 'Saved bookmarks',
            onPressed: () => context.push(AppRoutes.bookmarks),
            icon: const Icon(Icons.bookmarks_outlined),
          ),
        ],
      ),
      body: _buildBody(feedState, currentUserId, theme),
    );
  }

  Widget _buildBody(
    FeedState state,
    String? currentUserId,
    ThemeData theme,
  ) {
    if (state.isLoadingInitial && state.items.isEmpty) {
      return const Center(child: CircularProgressIndicator());
    }

    if (state.errorMessage != null && state.items.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 48, color: AppColors.error),
              const SizedBox(height: AppSpacing.md),
              Text(state.errorMessage!, textAlign: TextAlign.center),
              const SizedBox(height: AppSpacing.md),
              FilledButton(
                onPressed: () => ref.read(feedProvider.notifier).loadInitial(),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    if (state.items.isEmpty) {
      return RefreshIndicator(
        onRefresh: () => ref.read(feedProvider.notifier).refresh(),
        child: ListView(
          children: [
            SizedBox(
              height: MediaQuery.of(context).size.height * 0.6,
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.all(AppSpacing.lg),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.dynamic_feed_outlined,
                        size: 56,
                        color: AppColors.accent,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      Text(
                        'Your feed is quiet',
                        style: theme.textTheme.titleMedium,
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'Follow creators in Explore or share your first post.',
                        style: theme.textTheme.bodyMedium,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: AppSpacing.md),
                      FilledButton.icon(
                        onPressed: () => context.go(AppRoutes.explore),
                        icon: const Icon(Icons.explore_outlined),
                        label: const Text('Discover People'),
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
      onRefresh: () => ref.read(feedProvider.notifier).refresh(),
      child: ListView.builder(
        controller: _scrollController,
        itemCount: state.items.length + (state.isLoadingMore ? 1 : 0),
        itemBuilder: (context, index) {
          if (index >= state.items.length) {
            return const Padding(
              padding: EdgeInsets.all(AppSpacing.md),
              child: Center(child: CircularProgressIndicator()),
            );
          }

          final post = state.items[index];
          final isOwner = currentUserId != null && post.userId == currentUserId;

          return PostCard(
            post: post,
            isOwner: isOwner,
            onTapPost: () => context.push(AppRoutes.postDetail(post.id)),
            onTapAuthor: () => context.push(
              AppRoutes.profileByUsername(post.author.username),
            ),
            onToggleLike: () =>
                ref.read(feedProvider.notifier).toggleLike(post.id),
            onTapComment: () => context.push(AppRoutes.postDetail(post.id)),
            onToggleBookmark: () =>
                ref.read(feedProvider.notifier).toggleBookmark(post.id),
            onEditPost: isOwner ? () => _editPost(post) : null,
            onDeletePost: isOwner ? () => _deletePost(post) : null,
          );
        },
      ),
    );
  }
}

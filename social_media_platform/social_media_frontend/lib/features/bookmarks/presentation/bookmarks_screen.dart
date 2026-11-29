import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../authentication/presentation/auth_provider.dart';
import '../../posts/presentation/post_providers.dart';
import '../../posts/presentation/widgets/post_card.dart';
import 'bookmarks_provider.dart';

class BookmarksScreen extends ConsumerWidget {
  const BookmarksScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(bookmarksProvider);
    final currentUserId = ref.watch(authStateProvider).user?.id;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Saved Posts'),
      ),
      body: Builder(
        builder: (context) {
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
                          ref.read(bookmarksProvider.notifier).load(),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }
          if (state.items.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.bookmarks_outlined,
                      size: 52,
                      color: AppColors.accent,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'No saved posts yet',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Tap the bookmark icon on any post to keep it private here.',
                      style: theme.textTheme.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () => ref.read(bookmarksProvider.notifier).load(),
            child: ListView.builder(
              itemCount: state.items.length + (state.hasMore ? 1 : 0),
              itemBuilder: (context, index) {
                if (index >= state.items.length) {
                  return Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Center(
                      child: OutlinedButton(
                        onPressed: () => ref
                            .read(bookmarksProvider.notifier)
                            .load(page: state.page + 1),
                        child: const Text('Load more'),
                      ),
                    ),
                  );
                }

                final post = state.items[index];
                final isOwner =
                    currentUserId != null && post.userId == currentUserId;

                return PostCard(
                  post: post,
                  isOwner: isOwner,
                  onTapPost: () => context.push(AppRoutes.postDetail(post.id)),
                  onTapAuthor: () => context.push(
                    AppRoutes.profileByUsername(post.author.username),
                  ),
                  onToggleLike: () async {
                    await ref
                        .read(postActionsControllerProvider)
                        .toggleLike(post);
                    await ref.read(bookmarksProvider.notifier).load();
                  },
                  onToggleBookmark: () => ref
                      .read(bookmarksProvider.notifier)
                      .removeBookmark(post),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

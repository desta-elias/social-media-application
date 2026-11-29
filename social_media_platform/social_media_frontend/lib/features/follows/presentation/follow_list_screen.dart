import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_avatar.dart';
import 'follows_provider.dart';

enum FollowListKind { followers, following }

class FollowListScreen extends ConsumerWidget {
  const FollowListScreen({
    super.key,
    required this.userId,
    required this.kind,
  });

  final String userId;
  final FollowListKind kind;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final asyncList = kind == FollowListKind.followers
        ? ref.watch(followersListProvider(userId))
        : ref.watch(followingListProvider(userId));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          kind == FollowListKind.followers ? 'Followers' : 'Following',
        ),
      ),
      body: asyncList.when(
        data: (users) {
          if (users.isEmpty) {
            return Center(
              child: Text(
                kind == FollowListKind.followers
                    ? 'No followers yet.'
                    : 'Not following anyone yet.',
              ),
            );
          }

          return ListView.separated(
            itemCount: users.length,
            separatorBuilder: (_, __) => const Divider(height: 1),
            itemBuilder: (context, index) {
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
                onTap: () => context.push(
                  AppRoutes.profileByUsername(user.username),
                ),
              );
            },
          );
        },
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(err.toString(), textAlign: TextAlign.center),
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  onPressed: () {
                    if (kind == FollowListKind.followers) {
                      ref.invalidate(followersListProvider(userId));
                    } else {
                      ref.invalidate(followingListProvider(userId));
                    }
                  },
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

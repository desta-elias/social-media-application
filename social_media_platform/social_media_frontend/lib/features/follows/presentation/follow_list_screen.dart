import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../authentication/presentation/auth_provider.dart';
import '../../feed/presentation/feed_provider.dart';
import '../../profiles/domain/profile_model.dart';
import '../../profiles/presentation/profile_provider.dart';
import '../data/follows_repository.dart';
import '../domain/follow_model.dart';
import 'follows_provider.dart';

enum FollowListKind { followers, following }

class FollowListScreen extends ConsumerStatefulWidget {
  const FollowListScreen({
    super.key,
    required this.userId,
    required this.kind,
  });

  final String userId;
  final FollowListKind kind;

  @override
  ConsumerState<FollowListScreen> createState() => _FollowListScreenState();
}

class _FollowListScreenState extends ConsumerState<FollowListScreen> {
  final Map<String, ProfileFollowStatus> _statusOverrides = {};
  final Set<String> _inFlightUserIds = {};

  Future<void> _refreshList() async {
    setState(() => _statusOverrides.clear());
    if (widget.kind == FollowListKind.followers) {
      ref.invalidate(followersListProvider(widget.userId));
    } else {
      ref.invalidate(followingListProvider(widget.userId));
    }
  }

  Future<void> _toggleFollow(FollowUserListItem user) async {
    if (_inFlightUserIds.contains(user.userId)) return;
    final currentStatus = _statusOverrides[user.userId] ?? user.followStatus;

    setState(() => _inFlightUserIds.add(user.userId));
    try {
      final repo = ref.read(followsRepositoryProvider);
      final result = currentStatus == ProfileFollowStatus.none
          ? await repo.followUser(user.userId)
          : await repo.unfollowUser(user.userId);

      if (!mounted) return;
      setState(() {
        _statusOverrides[user.userId] = result.status;
        _inFlightUserIds.remove(user.userId);
      });

      ref.invalidate(myProfileProvider);
      ref.invalidate(feedProvider);
      ref.invalidate(profileByUsernameProvider(user.username));
    } catch (e) {
      if (!mounted) return;
      setState(() => _inFlightUserIds.remove(user.userId));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  String _buttonLabel(ProfileFollowStatus status, {required bool followsYou}) {
    switch (status) {
      case ProfileFollowStatus.accepted:
        return 'Following';
      case ProfileFollowStatus.pending:
        return 'Requested';
      case ProfileFollowStatus.none:
        return followsYou ? 'Follow Back' : 'Follow';
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUserId = ref.watch(authStateProvider).user?.id;
    final asyncList = widget.kind == FollowListKind.followers
        ? ref.watch(followersListProvider(widget.userId))
        : ref.watch(followingListProvider(widget.userId));

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.kind == FollowListKind.followers ? 'Followers' : 'Following',
        ),
      ),
      body: asyncList.when(
        data: (users) {
          if (users.isEmpty) {
            return RefreshIndicator(
              onRefresh: _refreshList,
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: SizedBox(
                    height: constraints.maxHeight,
                    child: Center(
                      child: Text(
                        widget.kind == FollowListKind.followers
                            ? 'No followers yet.'
                            : 'Not following anyone yet.',
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: _refreshList,
            child: ListView.separated(
              itemCount: users.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final user = users[index];
                final isSelf =
                    currentUserId != null && user.userId == currentUserId;
                final effectiveStatus =
                    _statusOverrides[user.userId] ?? user.followStatus;
                final isBusy = _inFlightUserIds.contains(user.userId);
                final label = _buttonLabel(
                  effectiveStatus,
                  followsYou: user.followsYou,
                );

                return ListTile(
                  leading: AppAvatar(
                    name: user.fullName,
                    imageUrl: user.avatarUrl != null
                        ? AppConfig.resolveMediaUrl(user.avatarUrl!)
                        : null,
                  ),
                  title: Text(
                    user.fullName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: Text(
                    !isSelf && user.followsYou
                        ? '@${user.username} · Follows you'
                        : '@${user.username}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: isSelf
                      ? null
                      : effectiveStatus == ProfileFollowStatus.none
                          ? FilledButton(
                              key: ValueKey('list-follow-btn-${user.userId}'),
                              style: FilledButton.styleFrom(
                                minimumSize: const Size(0, 34),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.md,
                                ),
                              ),
                              onPressed:
                                  isBusy ? null : () => _toggleFollow(user),
                              child: isBusy
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(label),
                            )
                          : OutlinedButton(
                              key: ValueKey('list-follow-btn-${user.userId}'),
                              style: OutlinedButton.styleFrom(
                                minimumSize: const Size(0, 34),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: AppSpacing.md,
                                ),
                              ),
                              onPressed:
                                  isBusy ? null : () => _toggleFollow(user),
                              child: isBusy
                                  ? const SizedBox(
                                      width: 14,
                                      height: 14,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : Text(label),
                            ),
                  onTap: () => context.push(
                    AppRoutes.profileByUsername(user.username),
                  ),
                );
              },
            ),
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
                  onPressed: _refreshList,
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

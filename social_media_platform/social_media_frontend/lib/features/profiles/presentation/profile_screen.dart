import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/theme/theme_provider.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../../core/widgets/app_button.dart';
import '../../authentication/presentation/auth_provider.dart';
import '../../chat/presentation/providers/conversations_provider.dart';
import '../../feed/presentation/feed_provider.dart';
import '../../follows/data/follows_repository.dart';
import '../../follows/presentation/follows_provider.dart';
import '../../posts/presentation/post_providers.dart';
import '../../posts/presentation/widgets/post_card.dart';
import '../../users/data/users_repository.dart';
import '../../users/domain/user_model.dart';
import '../domain/profile_model.dart';
import 'profile_provider.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({
    super.key,
    this.username,
  });

  final String? username;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authUser = ref.watch(authStateProvider).user;
    final isOwnProfile = username == null ||
        username!.isEmpty ||
        username!.toLowerCase() == authUser?.username.toLowerCase();

    final profileAsync = isOwnProfile
        ? ref.watch(myProfileProvider)
        : ref.watch(profileByUsernameProvider(username!));

    final themeMode = isOwnProfile ? ref.watch(themeModeProvider) : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          isOwnProfile ? '@${authUser?.username ?? 'profile'}' : '@$username',
        ),
        actions: [
          IconButton(
            tooltip: 'Search users',
            onPressed: () => _openUserSearch(context, ref),
            icon: const Icon(Icons.search_rounded),
          ),
          if (isOwnProfile) ...[
            IconButton(
              key: const ValueKey('profile-theme-button'),
              tooltip: 'Appearance: ${themeModeLabel(themeMode!)}',
              onPressed: () => showThemePickerSheet(context, ref),
              icon: Icon(themeModeIcon(themeMode)),
            ),
            PopupMenuButton<String>(
              onSelected: (value) async {
                if (value == 'bookmarks') {
                  if (context.mounted) context.push(AppRoutes.bookmarks);
                } else if (value == 'follow_requests') {
                  if (context.mounted) context.push(AppRoutes.followRequests);
                } else if (value == 'theme') {
                  if (context.mounted) await showThemePickerSheet(context, ref);
                } else if (value == 'logout') {
                  await ref.read(authStateProvider.notifier).logout();
                } else if (value == 'logout_all') {
                  await ref.read(authStateProvider.notifier).logoutAll();
                } else if (value == 'health') {
                  if (context.mounted) {
                    context.push(AppRoutes.bootstrap);
                  }
                }
              },
              itemBuilder: (context) => [
                const PopupMenuItem(
                  value: 'bookmarks',
                  child: Text('Saved Posts'),
                ),
                const PopupMenuItem(
                  value: 'follow_requests',
                  child: Text('Follow Requests'),
                ),
                PopupMenuItem(
                  value: 'theme',
                  child: Text('Appearance (${themeModeLabel(themeMode)})'),
                ),
                const PopupMenuItem(
                  value: 'health',
                  child: Text('Server Health'),
                ),
                const PopupMenuItem(
                  value: 'logout',
                  child: Text('Sign Out'),
                ),
                const PopupMenuItem(
                  value: 'logout_all',
                  child: Text('Sign Out All Devices'),
                ),
              ],
            ),
          ],
        ],
      ),
      body: profileAsync.when(
        data: (data) => _ProfileBody(
          data: data,
          isOwnProfile: isOwnProfile || data.userId == authUser?.id,
          onRefresh: () async {
            if (isOwnProfile) {
              ref.invalidate(myProfileProvider);
            } else {
              ref.invalidate(profileByUsernameProvider(username!));
            }
            ref.invalidate(userPostsProvider(data.userId));
          },
        ),
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.person_off_outlined,
                  size: 48,
                  color: AppColors.error,
                ),
                const SizedBox(height: AppSpacing.md),
                Text(
                  error.toString(),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: AppSpacing.md),
                FilledButton(
                  onPressed: () {
                    if (isOwnProfile) {
                      ref.invalidate(myProfileProvider);
                    } else {
                      ref.invalidate(profileByUsernameProvider(username!));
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

  Future<void> _openUserSearch(BuildContext context, WidgetRef ref) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _UserSearchSheet(
        onSelectUser: (selectedUsername) {
          Navigator.of(context).pop();
          context.push(AppRoutes.profileByUsername(selectedUsername));
        },
        usersRepository: ref.read(usersRepositoryProvider),
      ),
    );
  }
}

class _ProfileBody extends ConsumerStatefulWidget {
  const _ProfileBody({
    required this.data,
    required this.isOwnProfile,
    required this.onRefresh,
  });

  final ProfileViewModel data;
  final bool isOwnProfile;
  final Future<void> Function() onRefresh;

  @override
  ConsumerState<_ProfileBody> createState() => _ProfileBodyState();
}

class _ProfileBodyState extends ConsumerState<_ProfileBody> {
  bool _followInFlight = false;
  bool _messageInFlight = false;
  ProfileFollowStatus? _followStatusOverride;
  int? _followersCountOverride;

  @override
  void didUpdateWidget(covariant _ProfileBody oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.data.userId != widget.data.userId ||
        oldWidget.data.relationship.followStatus !=
            widget.data.relationship.followStatus ||
        oldWidget.data.stats.followersCount !=
            widget.data.stats.followersCount) {
      _followStatusOverride = null;
      _followersCountOverride = null;
    }
  }

  Future<void> _onMessagePressed(BuildContext context) async {
    if (_messageInFlight) return;
    setState(() => _messageInFlight = true);
    try {
      final conversation = await ref
          .read(conversationsProvider.notifier)
          .startDirectConversation(widget.data.userId);
      if (mounted) {
        setState(() => _messageInFlight = false);
        if (context.mounted) {
          context.push(AppRoutes.chatConversation(conversation.id));
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _messageInFlight = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _toggleFollow() async {
    if (_followInFlight) return;
    final currentStatus =
        _followStatusOverride ?? widget.data.relationship.followStatus;
    setState(() => _followInFlight = true);

    try {
      final repo = ref.read(followsRepositoryProvider);
      final result = currentStatus == ProfileFollowStatus.none
          ? await repo.followUser(widget.data.userId)
          : await repo.unfollowUser(widget.data.userId);

      if (mounted) {
        setState(() {
          _followStatusOverride = result.status;
          _followersCountOverride = result.followersCount;
          _followInFlight = false;
        });
        ref.invalidate(userPostsProvider(widget.data.userId));
        ref.invalidate(profileByUsernameProvider(widget.data.username));
        ref.invalidate(myProfileProvider);
        ref.invalidate(feedProvider);
        ref.invalidate(followersListProvider);
        ref.invalidate(followingListProvider);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _followInFlight = false);
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final data = widget.data;
    final profile = data.profile;
    final coverUrl = profile.coverImageUrl?.trim();
    final avatarUrl = profile.avatarUrl != null
        ? AppConfig.resolveMediaUrl(profile.avatarUrl!)
        : null;
    final followStatus =
        _followStatusOverride ?? data.relationship.followStatus;
    final followersCount =
        _followersCountOverride ?? data.stats.followersCount;
    final userPostsAsync = ref.watch(userPostsProvider(data.userId));
    final currentUserId = ref.watch(authStateProvider).user?.id;

    return RefreshIndicator(
      onRefresh: widget.onRefresh,
      child: ListView(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              SizedBox(
                height: 168,
                width: double.infinity,
                child: coverUrl != null && coverUrl.isNotEmpty
                    ? CachedNetworkImage(
                        imageUrl: AppConfig.resolveMediaUrl(coverUrl),
                        fit: BoxFit.cover,
                        errorWidget: (_, __, ___) => _CoverFallback(),
                      )
                    : _CoverFallback(),
              ),
              Positioned(
                left: AppSpacing.md,
                bottom: -38,
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: theme.scaffoldBackgroundColor,
                    shape: BoxShape.circle,
                  ),
                  child: AppAvatar(
                    name: profile.fullName,
                    imageUrl: avatarUrl,
                    radius: 40,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 46),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        profile.fullName,
                        style: theme.textTheme.headlineSmall,
                      ),
                    ),
                    if (profile.isPrivate)
                      const Padding(
                        padding: EdgeInsets.only(left: AppSpacing.xs),
                        child: Icon(Icons.lock_outline_rounded, size: 18),
                      ),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Text(
                      '@${data.username}',
                      style: theme.textTheme.bodyMedium,
                    ),
                    if (!widget.isOwnProfile &&
                        data.relationship.followsYou) ...[
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        '· Follows you',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: AppColors.accent,
                        ),
                      ),
                    ],
                  ],
                ),
                if (profile.bio != null && profile.bio!.trim().isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    profile.bio!,
                    style: theme.textTheme.bodyLarge,
                  ),
                ],
                const SizedBox(height: AppSpacing.sm),
                Wrap(
                  spacing: AppSpacing.md,
                  runSpacing: AppSpacing.xs,
                  children: [
                    if (profile.location != null &&
                        profile.location!.trim().isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.location_on_outlined, size: 16),
                          const SizedBox(width: 4),
                          Text(
                            profile.location!,
                            style: theme.textTheme.bodyMedium,
                          ),
                        ],
                      ),
                    if (profile.website != null &&
                        profile.website!.trim().isNotEmpty)
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.link_rounded, size: 16),
                          const SizedBox(width: 4),
                          Text(
                            profile.website!,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: AppColors.accent,
                            ),
                          ),
                        ],
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.md),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      vertical: AppSpacing.md,
                      horizontal: AppSpacing.sm,
                    ),
                    child: Row(
                      children: [
                        _StatItem(
                          label: 'Posts',
                          count: data.stats.postsCount,
                        ),
                        _StatItem(
                          label: 'Followers',
                          count: followersCount,
                          onTap: () => context.push(
                            AppRoutes.followers(data.userId),
                          ),
                        ),
                        _StatItem(
                          label: 'Following',
                          count: data.stats.followingCount,
                          onTap: () => context.push(
                            AppRoutes.following(data.userId),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: AppSpacing.md),
                if (widget.isOwnProfile)
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          label: 'Edit Profile',
                          icon: Icons.edit_outlined,
                          isOutlined: true,
                          onPressed: () => context.push(AppRoutes.editProfile),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      IconButton.outlined(
                        tooltip: 'Saved posts',
                        onPressed: () => context.push(AppRoutes.bookmarks),
                        icon: const Icon(Icons.bookmarks_outlined),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      IconButton.outlined(
                        tooltip: 'Follow requests',
                        onPressed: () => context.push(AppRoutes.followRequests),
                        icon: const Icon(Icons.person_add_alt_1_outlined),
                      ),
                    ],
                  )
                else
                  Row(
                    children: [
                      Expanded(
                        child: AppButton(
                          key: ValueKey('follow-btn-${data.userId}'),
                          label: _followLabel(
                            followStatus,
                            followsYou: data.relationship.followsYou,
                          ),
                          isOutlined:
                              followStatus != ProfileFollowStatus.none,
                          isLoading: _followInFlight,
                          icon: followStatus == ProfileFollowStatus.accepted
                              ? Icons.check_rounded
                              : followStatus == ProfileFollowStatus.pending
                                  ? Icons.schedule_rounded
                                  : Icons.person_add_outlined,
                          onPressed: _toggleFollow,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: AppButton(
                          key: ValueKey('message-user-${data.userId}'),
                          label: 'Message',
                          isOutlined: true,
                          isLoading: _messageInFlight,
                          icon: Icons.chat_bubble_outline_rounded,
                          onPressed: () => _onMessagePressed(context),
                        ),
                      ),
                    ],
                  ),
                const SizedBox(height: AppSpacing.lg),
                Text('Posts', style: theme.textTheme.titleMedium),
                const SizedBox(height: AppSpacing.sm),
              ],
            ),
          ),
          userPostsAsync.when(
            data: (result) {
              if (result.items.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.all(AppSpacing.xl),
                  child: Center(
                    child: Text(
                      widget.isOwnProfile
                          ? 'You have not shared any posts yet.'
                          : 'No posts yet.',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                );
              }
              return Column(
                children: result.items.map((post) {
                  final isOwner =
                      currentUserId != null && post.userId == currentUserId;
                  return PostCard(
                    post: post,
                    isOwner: isOwner,
                    onTapPost: () => context.push(AppRoutes.postDetail(post.id)),
                    onToggleLike: () async {
                      await ref
                          .read(postActionsControllerProvider)
                          .toggleLike(post);
                      ref.invalidate(userPostsProvider(data.userId));
                    },
                    onTapComment: () =>
                        context.push(AppRoutes.postDetail(post.id)),
                    onToggleBookmark: () async {
                      await ref
                          .read(postActionsControllerProvider)
                          .toggleBookmark(post);
                      ref.invalidate(userPostsProvider(data.userId));
                    },
                    onDeletePost: isOwner
                        ? () async {
                            await ref
                                .read(postActionsControllerProvider)
                                .deletePost(post);
                            ref.invalidate(userPostsProvider(data.userId));
                          }
                        : null,
                  );
                }).toList(),
              );
            },
            loading: () => const Padding(
              padding: EdgeInsets.all(AppSpacing.lg),
              child: Center(child: CircularProgressIndicator()),
            ),
            error: (err, _) {
              final isPrivateLock =
                  err is ApiException && err.statusCode == 403;
              return Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Column(
                  children: [
                    Icon(
                      isPrivateLock
                          ? Icons.lock_outline_rounded
                          : Icons.error_outline_rounded,
                      size: 40,
                      color: isPrivateLock ? null : AppColors.error,
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    Text(
                      isPrivateLock
                          ? 'This account is private. Follow to see their posts.'
                          : err.toString(),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: AppSpacing.xl),
        ],
      ),
    );
  }

  String _followLabel(
    ProfileFollowStatus status, {
    required bool followsYou,
  }) {
    switch (status) {
      case ProfileFollowStatus.accepted:
        return 'Following';
      case ProfileFollowStatus.pending:
        return 'Requested';
      case ProfileFollowStatus.none:
        return followsYou ? 'Follow Back' : 'Follow';
    }
  }
}

class _CoverFallback extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.primary, AppColors.accent],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
    );
  }
}

class _StatItem extends StatelessWidget {
  const _StatItem({
    required this.label,
    required this.count,
    this.onTap,
  });

  final String label;
  final int count;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppSpacing.radiusSm),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
          child: Column(
            children: [
              Text(
                count.toString(),
                style: theme.textTheme.titleMedium,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                style: theme.textTheme.labelMedium,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _UserSearchSheet extends StatefulWidget {
  const _UserSearchSheet({
    required this.onSelectUser,
    required this.usersRepository,
  });

  final void Function(String username) onSelectUser;
  final UsersRepository usersRepository;

  @override
  State<_UserSearchSheet> createState() => _UserSearchSheetState();
}

class _UserSearchSheetState extends State<_UserSearchSheet> {
  final _searchController = TextEditingController();
  List<UserModel> _results = const [];
  bool _loading = false;
  String? _error;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _search() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final users =
          await widget.usersRepository.searchUsers(_searchController.text.trim());
      if (mounted) {
        setState(() {
          _results = users;
          _loading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.md,
          right: AppSpacing.md,
          top: AppSpacing.md,
          bottom: MediaQuery.of(context).viewInsets.bottom + AppSpacing.md,
        ),
        child: SizedBox(
          height: 360,
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      decoration: const InputDecoration(
                        hintText: 'Search users by name or username...',
                        prefixIcon: Icon(Icons.search_rounded),
                      ),
                      onSubmitted: (_) => _search(),
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  FilledButton(
                    onPressed: _search,
                    child: const Text('Find'),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              if (_loading)
                const Expanded(child: Center(child: CircularProgressIndicator()))
              else if (_error != null)
                Expanded(child: Center(child: Text(_error!)))
              else if (_results.isEmpty)
                const Expanded(
                  child: Center(child: Text('Search to discover user profiles.')),
                )
              else
                Expanded(
                  child: ListView.builder(
                    itemCount: _results.length,
                    itemBuilder: (context, index) {
                      final user = _results[index];
                      return ListTile(
                        leading: AppAvatar(
                          name: user.displayName,
                          imageUrl: user.profile?.avatarUrl,
                        ),
                        title: Text(user.displayName),
                        subtitle: Text('@${user.username}'),
                        onTap: () => widget.onSelectUser(user.username),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

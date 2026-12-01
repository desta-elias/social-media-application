import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../feed/presentation/feed_provider.dart';
import '../../profiles/domain/profile_model.dart';
import '../../profiles/presentation/profile_provider.dart';
import '../data/follows_repository.dart';
import '../domain/follow_model.dart';
import 'follows_provider.dart';

class FollowRequestsScreen extends ConsumerStatefulWidget {
  const FollowRequestsScreen({super.key});

  @override
  ConsumerState<FollowRequestsScreen> createState() =>
      _FollowRequestsScreenState();
}

class _FollowRequestsScreenState extends ConsumerState<FollowRequestsScreen> {
  final Set<String> _processingIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(followRequestsProvider.notifier).refreshIfLoaded();
      }
    });
  }

  Future<void> _handleAccept(FollowRequestItem req) async {
    if (_processingIds.contains(req.id)) return;
    setState(() => _processingIds.add(req.id));
    try {
      await ref.read(followRequestsProvider.notifier).accept(req.id);
      if (!mounted) return;
      setState(() => _processingIds.remove(req.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Accepted @${req.follower.username}'),
          action: req.followStatus == ProfileFollowStatus.none
              ? SnackBarAction(
                  label: 'Follow Back',
                  onPressed: () {
                    _followBack(req);
                  },
                )
              : null,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _processingIds.remove(req.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _handleReject(FollowRequestItem req) async {
    if (_processingIds.contains(req.id)) return;
    setState(() => _processingIds.add(req.id));
    try {
      await ref.read(followRequestsProvider.notifier).reject(req.id);
      if (!mounted) return;
      setState(() => _processingIds.remove(req.id));
    } catch (e) {
      if (!mounted) return;
      setState(() => _processingIds.remove(req.id));
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _followBack(FollowRequestItem req) async {
    try {
      await ref.read(followsRepositoryProvider).followUser(req.followerId);
      ref.invalidate(myProfileProvider);
      ref.invalidate(followersListProvider);
      ref.invalidate(followingListProvider);
      ref.invalidate(feedProvider);
      ref.invalidate(profileByUsernameProvider(req.follower.username));
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString())),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final requestsAsync = ref.watch(followRequestsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Follow Requests'),
      ),
      body: requestsAsync.when(
        data: (requests) {
          if (requests.isEmpty) {
            return RefreshIndicator(
              onRefresh: () => ref.read(followRequestsProvider.notifier).load(),
              child: LayoutBuilder(
                builder: (context, constraints) => SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  child: SizedBox(
                    height: constraints.maxHeight,
                    child: const Center(
                      child: Padding(
                        padding: EdgeInsets.all(AppSpacing.lg),
                        child: Text('No pending follow requests.'),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () => ref.read(followRequestsProvider.notifier).load(),
            child: ListView.separated(
              itemCount: requests.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                final req = requests[index];
                final isBusy = _processingIds.contains(req.id);

                return InkWell(
                  onTap: () => context.push(
                    AppRoutes.profileByUsername(req.follower.username),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.md,
                      vertical: AppSpacing.sm + 4,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            AppAvatar(
                              name: req.follower.fullName,
                              imageUrl: req.follower.avatarUrl != null
                                  ? AppConfig.resolveMediaUrl(
                                      req.follower.avatarUrl!,
                                    )
                                  : null,
                            ),
                            const SizedBox(width: AppSpacing.sm + 4),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    req.follower.fullName,
                                    style: theme.textTheme.titleSmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    '@${req.follower.username}',
                                    style: theme.textTheme.bodySmall,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                            if (req.followStatus != ProfileFollowStatus.none)
                              Text(
                                req.followStatus == ProfileFollowStatus.accepted
                                    ? 'Following'
                                    : 'Requested',
                                style: theme.textTheme.labelSmall,
                              ),
                          ],
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed:
                                    isBusy ? null : () => _handleReject(req),
                                child: const Text('Reject'),
                              ),
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: FilledButton(
                                onPressed:
                                    isBusy ? null : () => _handleAccept(req),
                                child: isBusy
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Text('Accept'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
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
                  onPressed: () =>
                      ref.read(followRequestsProvider.notifier).load(),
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

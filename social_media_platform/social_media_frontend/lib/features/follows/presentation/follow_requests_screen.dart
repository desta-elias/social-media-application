import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_avatar.dart';
import 'follows_provider.dart';

class FollowRequestsScreen extends ConsumerWidget {
  const FollowRequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requestsAsync = ref.watch(followRequestsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Follow Requests'),
      ),
      body: requestsAsync.when(
        data: (requests) {
          if (requests.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.all(AppSpacing.lg),
                child: Text('No pending follow requests.'),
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
                return ListTile(
                  leading: AppAvatar(
                    name: req.follower.fullName,
                    imageUrl: req.follower.avatarUrl != null
                        ? AppConfig.resolveMediaUrl(req.follower.avatarUrl!)
                        : null,
                  ),
                  title: Text(req.follower.fullName),
                  subtitle: Text('@${req.follower.username}'),
                  onTap: () => context.push(
                    AppRoutes.profileByUsername(req.follower.username),
                  ),
                  trailing: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      OutlinedButton(
                        onPressed: () => ref
                            .read(followRequestsProvider.notifier)
                            .reject(req.id),
                        child: const Text('Reject'),
                      ),
                      const SizedBox(width: AppSpacing.xs),
                      FilledButton(
                        onPressed: () => ref
                            .read(followRequestsProvider.notifier)
                            .accept(req.id),
                        child: const Text('Accept'),
                      ),
                    ],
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

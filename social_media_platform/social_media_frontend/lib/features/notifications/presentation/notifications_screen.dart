import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../../core/config/app_config.dart';
import '../../../core/router/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/widgets/app_avatar.dart';
import '../../follows/presentation/follows_provider.dart';
import '../../profiles/presentation/profile_provider.dart';
import '../domain/notification_model.dart';
import 'notifications_provider.dart';

class NotificationsScreen extends ConsumerStatefulWidget {
  const NotificationsScreen({super.key});

  @override
  ConsumerState<NotificationsScreen> createState() =>
      _NotificationsScreenState();
}

class _NotificationsScreenState extends ConsumerState<NotificationsScreen> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        ref.read(notificationsProvider.notifier).refreshIfLoaded();
      }
    });
  }

  void _handleTap(
    BuildContext context,
    WidgetRef ref,
    NotificationModel item,
  ) {
    if (!item.isRead) {
      ref.read(notificationsProvider.notifier).markAsRead(item.id);
    }

    switch (item.type) {
      case NotificationType.postLike:
      case NotificationType.postComment:
      case NotificationType.commentReply:
        if (item.entityId != null) {
          context.push(AppRoutes.postDetail(item.entityId!));
        }
        break;
      case NotificationType.followRequest:
        ref.invalidate(followRequestsProvider);
        context.push(AppRoutes.followRequests);
        break;
      case NotificationType.newFollow:
      case NotificationType.followRequestAccepted:
        if (item.actor != null) {
          ref.invalidate(profileByUsernameProvider(item.actor!.username));
          ref.invalidate(myProfileProvider);
          context.push(AppRoutes.profileByUsername(item.actor!.username));
        }
        break;
      case NotificationType.newMessage:
        if (item.entityId != null) {
          context.push(AppRoutes.chatConversation(item.entityId!));
        } else {
          context.go(AppRoutes.chat);
        }
        break;
      case NotificationType.unknown:
        break;
    }
  }

  IconData _iconForType(NotificationType type) {
    switch (type) {
      case NotificationType.postLike:
        return Icons.favorite_rounded;
      case NotificationType.postComment:
      case NotificationType.commentReply:
        return Icons.chat_bubble_rounded;
      case NotificationType.followRequest:
        return Icons.person_add_rounded;
      case NotificationType.newFollow:
      case NotificationType.followRequestAccepted:
        return Icons.how_to_reg_rounded;
      case NotificationType.newMessage:
        return Icons.mark_chat_unread_rounded;
      case NotificationType.unknown:
        return Icons.notifications_rounded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(notificationsProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Activity'),
        actions: [
          if (state.unreadCount > 0)
            TextButton(
              onPressed: () =>
                  ref.read(notificationsProvider.notifier).markAllAsRead(),
              child: const Text('Mark all read'),
            ),
        ],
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
                          ref.read(notificationsProvider.notifier).load(),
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
                      Icons.notifications_none_rounded,
                      size: 52,
                      color: AppColors.accent,
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'No notifications yet',
                      style: theme.textTheme.titleMedium,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      'Likes, comments, and follow updates will appear here.',
                      style: theme.textTheme.bodyMedium,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }

          return RefreshIndicator(
            onRefresh: () => ref.read(notificationsProvider.notifier).load(),
            child: ListView.separated(
              itemCount: state.items.length + (state.hasMore ? 1 : 0),
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, index) {
                if (index >= state.items.length) {
                  return Padding(
                    padding: const EdgeInsets.all(AppSpacing.md),
                    child: Center(
                      child: OutlinedButton(
                        onPressed: () => ref
                            .read(notificationsProvider.notifier)
                            .load(page: state.page + 1),
                        child: const Text('Load more'),
                      ),
                    ),
                  );
                }

                final item = state.items[index];
                final actorName = item.actor?.fullName ?? 'Someone';
                final subtitle = item.message ?? 'interacted with you';

                return ListTile(
                  tileColor: item.isRead
                      ? null
                      : AppColors.accent.withValues(alpha: 0.06),
                  leading: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      AppAvatar(
                        name: actorName,
                        imageUrl: item.actor?.avatarUrl != null
                            ? AppConfig.resolveMediaUrl(item.actor!.avatarUrl!)
                            : null,
                      ),
                      Positioned(
                        right: -2,
                        bottom: -2,
                        child: CircleAvatar(
                          radius: 10,
                          backgroundColor: theme.scaffoldBackgroundColor,
                          child: Icon(
                            _iconForType(item.type),
                            size: 12,
                            color: AppColors.accent,
                          ),
                        ),
                      ),
                    ],
                  ),
                  title: Text(
                    '$actorName $subtitle',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight:
                          item.isRead ? FontWeight.normal : FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '@${item.actor?.username ?? 'user'}',
                    style: theme.textTheme.bodySmall,
                  ),
                  trailing: item.isRead
                      ? null
                      : Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: AppColors.accent,
                            shape: BoxShape.circle,
                          ),
                        ),
                  onTap: () => _handleTap(context, ref, item),
                );
              },
            ),
          );
        },
      ),
    );
  }
}

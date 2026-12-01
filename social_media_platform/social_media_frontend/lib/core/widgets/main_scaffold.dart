import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/chat/presentation/providers/conversations_provider.dart';
import '../../features/notifications/presentation/notifications_provider.dart';
import '../router/app_routes.dart';

class MainScaffold extends ConsumerWidget {
  const MainScaffold({
    super.key,
    required this.navigationShell,
  });

  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final unreadCount = ref.watch(unreadNotificationsCountProvider);
    final unreadChatCount = ref.watch(totalUnreadMessagesProvider);
    final activeDestinations =
        primaryNavDestinations.where((d) => d.enabled).toList();

    return Scaffold(
      body: navigationShell,
      bottomNavigationBar: NavigationBar(
        selectedIndex: navigationShell.currentIndex,
        onDestinationSelected: (index) {
          navigationShell.goBranch(
            index,
            initialLocation: index == navigationShell.currentIndex,
          );
        },
        destinations: activeDestinations.map((dest) {
          Widget icon = Icon(dest.icon);
          Widget selectedIcon = Icon(dest.activeIcon);

          if (dest.id == 'notifications' && unreadCount > 0) {
            final label = unreadCount > 99 ? '99+' : unreadCount.toString();
            icon = Badge(label: Text(label), child: icon);
            selectedIcon = Badge(label: Text(label), child: selectedIcon);
          } else if (dest.id == 'chat' && unreadChatCount > 0) {
            final label =
                unreadChatCount > 99 ? '99+' : unreadChatCount.toString();
            icon = Badge(label: Text(label), child: icon);
            selectedIcon = Badge(label: Text(label), child: selectedIcon);
          }

          return NavigationDestination(
            icon: icon,
            selectedIcon: selectedIcon,
            label: dest.label,
          );
        }).toList(),
      ),
    );
  }
}

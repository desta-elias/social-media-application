import 'package:flutter/material.dart';

/// Centralized route definitions.
/// Designed so future modules (e.g., Chat) can be registered independently
/// without rewriting navigation architecture.
class AppRoutes {
  const AppRoutes._();

  static const String bootstrap = '/bootstrap';
  static const String login = '/login';
  static const String register = '/register';

  static const String home = '/home';
  static const String explore = '/explore';
  static const String create = '/create';
  static const String notifications = '/notifications';
  static const String profile = '/profile';
  static const String editProfile = '/profile/edit';
  static const String bookmarks = '/bookmarks';
  static const String followRequests = '/follow-requests';

  static String profileByUsername(String username) => '/profile/$username';
  static String postDetail(String postId) => '/posts/$postId';
  static String followers(String userId) => '/users/$userId/followers';
  static String following(String userId) => '/users/$userId/following';

  // Chat module routes:
  static const String chat = '/chat';
  static const String newChat = '/chat/new';
  static String chatConversation(String conversationId) =>
      '/chat/$conversationId';
}

class NavDestinationConfig {
  const NavDestinationConfig({
    required this.id,
    required this.label,
    required this.route,
    required this.icon,
    required this.activeIcon,
    this.enabled = true,
  });

  final String id;
  final String label;
  final String route;
  final IconData icon;
  final IconData activeIcon;
  final bool enabled;
}

/// Configurable navigation destinations (5 core Social sections;
/// Chat section can be enabled/appended later in one place).
const List<NavDestinationConfig> primaryNavDestinations = [
  NavDestinationConfig(
    id: 'home',
    label: 'Home',
    route: AppRoutes.home,
    icon: Icons.home_outlined,
    activeIcon: Icons.home_rounded,
  ),
  NavDestinationConfig(
    id: 'explore',
    label: 'Explore',
    route: AppRoutes.explore,
    icon: Icons.explore_outlined,
    activeIcon: Icons.explore_rounded,
  ),
  NavDestinationConfig(
    id: 'create',
    label: 'Create',
    route: AppRoutes.create,
    icon: Icons.add_box_outlined,
    activeIcon: Icons.add_box_rounded,
  ),
  NavDestinationConfig(
    id: 'chat',
    label: 'Chat',
    route: AppRoutes.chat,
    icon: Icons.chat_bubble_outline_rounded,
    activeIcon: Icons.chat_bubble_rounded,
  ),
  NavDestinationConfig(
    id: 'notifications',
    label: 'Activity',
    route: AppRoutes.notifications,
    icon: Icons.notifications_outlined,
    activeIcon: Icons.notifications_rounded,
  ),
  NavDestinationConfig(
    id: 'profile',
    label: 'Profile',
    route: AppRoutes.profile,
    icon: Icons.person_outline_rounded,
    activeIcon: Icons.person_rounded,
  ),
];

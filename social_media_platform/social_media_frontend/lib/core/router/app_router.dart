import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../features/authentication/domain/auth_models.dart';
import '../../features/authentication/presentation/auth_provider.dart';
import '../../features/authentication/presentation/login_screen.dart';
import '../../features/authentication/presentation/register_screen.dart';
import '../../features/bookmarks/presentation/bookmarks_screen.dart';
import '../../features/chat/presentation/screens/chat_screen.dart';
import '../../features/chat/presentation/screens/conversations_screen.dart';
import '../../features/chat/presentation/screens/new_chat_screen.dart';
import '../../features/feed/presentation/explore_screen.dart';
import '../../features/feed/presentation/home_feed_screen.dart';
import '../../features/follows/presentation/follow_list_screen.dart';
import '../../features/follows/presentation/follow_requests_screen.dart';
import '../../features/health/presentation/phase1_bootstrap_screen.dart';
import '../../features/notifications/presentation/notifications_screen.dart';
import '../../features/posts/presentation/create_post_screen.dart';
import '../../features/posts/presentation/post_detail_screen.dart';
import '../../features/profiles/presentation/edit_profile_screen.dart';
import '../../features/profiles/presentation/profile_screen.dart';
import '../widgets/main_scaffold.dart';
import 'app_routes.dart';

String? resolveAuthRedirect(AuthState authState, String location) {
  if (location == AppRoutes.bootstrap) {
    return null;
  }

  final isAuthRoute =
      location == AppRoutes.login || location == AppRoutes.register;

  if (authState.status == AuthStatus.initial) {
    return null;
  }

  if (!authState.isAuthenticated) {
    return isAuthRoute ? null : AppRoutes.login;
  }

  if (isAuthRoute || location == '/') {
    return AppRoutes.home;
  }

  return null;
}

class _RouterRefreshNotifier extends ChangeNotifier {
  _RouterRefreshNotifier(Ref ref) {
    ref.listen<AuthState>(
      authStateProvider,
      (_, __) => notifyListeners(),
    );
  }
}

final appRouterProvider = Provider<GoRouter>((ref) {
  final refreshNotifier = _RouterRefreshNotifier(ref);

  return GoRouter(
    initialLocation: AppRoutes.login,
    refreshListenable: refreshNotifier,
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);
      return resolveAuthRedirect(authState, state.matchedLocation);
    },
    routes: [
      GoRoute(
        path: AppRoutes.bootstrap,
        name: 'bootstrap',
        builder: (context, state) => const Phase1BootstrapScreen(),
      ),
      GoRoute(
        path: AppRoutes.login,
        name: 'login',
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoutes.register,
        name: 'register',
        builder: (context, state) => const RegisterScreen(),
      ),
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return MainScaffold(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.home,
                name: 'home',
                builder: (context, state) => const HomeFeedScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.explore,
                name: 'explore',
                builder: (context, state) => const ExploreScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.create,
                name: 'create_post',
                builder: (context, state) => const CreatePostScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.chat,
                name: 'chat_conversations',
                builder: (context, state) => const ConversationsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.notifications,
                name: 'notifications',
                builder: (context, state) => const NotificationsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoutes.profile,
                name: 'my_profile',
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
      GoRoute(
        path: AppRoutes.editProfile,
        name: 'edit_profile',
        builder: (context, state) => const EditProfileScreen(),
      ),
      GoRoute(
        path: '/profile/:username',
        name: 'user_profile',
        builder: (context, state) => ProfileScreen(
          username: state.pathParameters['username'],
        ),
      ),
      GoRoute(
        path: '/posts/:id',
        name: 'post_detail',
        builder: (context, state) => PostDetailScreen(
          postId: state.pathParameters['id']!,
        ),
      ),
      GoRoute(
        path: AppRoutes.bookmarks,
        name: 'bookmarks',
        builder: (context, state) => const BookmarksScreen(),
      ),
      GoRoute(
        path: AppRoutes.followRequests,
        name: 'follow_requests',
        builder: (context, state) => const FollowRequestsScreen(),
      ),
      GoRoute(
        path: '/users/:id/followers',
        name: 'user_followers',
        builder: (context, state) => FollowListScreen(
          userId: state.pathParameters['id']!,
          kind: FollowListKind.followers,
        ),
      ),
      GoRoute(
        path: '/users/:id/following',
        name: 'user_following',
        builder: (context, state) => FollowListScreen(
          userId: state.pathParameters['id']!,
          kind: FollowListKind.following,
        ),
      ),
      GoRoute(
        path: AppRoutes.newChat,
        name: 'new_chat',
        builder: (context, state) => const NewChatScreen(),
      ),
      GoRoute(
        path: '/chat/:id',
        name: 'chat_conversation',
        builder: (context, state) => ChatScreen(
          conversationId: state.pathParameters['id']!,
        ),
      ),
    ],
  );
});

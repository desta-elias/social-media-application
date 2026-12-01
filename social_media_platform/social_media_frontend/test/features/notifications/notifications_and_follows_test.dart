import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:social_media_frontend/core/network/api_exception.dart';
import 'package:social_media_frontend/features/authentication/data/auth_repository.dart';
import 'package:social_media_frontend/features/authentication/presentation/auth_provider.dart';
import 'package:social_media_frontend/features/follows/data/follows_repository.dart';
import 'package:social_media_frontend/features/follows/domain/follow_model.dart';
import 'package:social_media_frontend/features/follows/presentation/follow_list_screen.dart';
import 'package:social_media_frontend/features/follows/presentation/follow_requests_screen.dart';
import 'package:social_media_frontend/features/notifications/data/notifications_repository.dart';
import 'package:social_media_frontend/features/notifications/domain/notification_model.dart';
import 'package:social_media_frontend/features/notifications/presentation/notifications_provider.dart';
import 'package:social_media_frontend/features/notifications/presentation/notifications_screen.dart';
import 'package:social_media_frontend/features/posts/presentation/post_providers.dart';
import 'package:social_media_frontend/features/profiles/domain/profile_model.dart';
import 'package:social_media_frontend/features/profiles/presentation/profile_provider.dart';
import 'package:social_media_frontend/features/profiles/presentation/profile_screen.dart';
import 'package:social_media_frontend/features/users/data/users_repository.dart';
import 'package:social_media_frontend/features/users/domain/user_model.dart';

class MockNotificationsRepository extends Mock
    implements NotificationsRepository {}

class MockFollowsRepository extends Mock implements FollowsRepository {}

class MockAuthRepository extends Mock implements AuthRepository {}

class MockUsersRepository extends Mock implements UsersRepository {}

void main() {
  test('NotificationsNotifier updates unread count on markAsRead & markAllAsRead',
      () async {
    final repo = MockNotificationsRepository();
    final n1 = NotificationModel(
      id: 'n-1',
      type: NotificationType.postLike,
      entityId: 'p-1',
      message: 'liked your post',
      isRead: false,
      createdAt: DateTime(2026, 5, 1),
      actor: const NotificationActorModel(
        id: 'u-2',
        username: 'alex_r',
        fullName: 'Alex Rivera',
      ),
    );
    final n2 = NotificationModel(
      id: 'n-2',
      type: NotificationType.newFollow,
      message: 'started following you',
      isRead: false,
      createdAt: DateTime(2026, 5, 1),
    );

    when(() => repo.listNotifications(page: 1)).thenAnswer(
      (_) async => PaginatedNotificationsResult(
        items: [n1, n2],
        page: 1,
        totalPages: 1,
        total: 2,
      ),
    );
    when(() => repo.getUnreadCount()).thenAnswer((_) async => 2);
    when(() => repo.markAsRead('n-1')).thenAnswer((_) async {});
    when(() => repo.markAllAsRead()).thenAnswer((_) async {});

    final notifier = NotificationsNotifier(repo);
    await notifier.load();
    expect(notifier.state.unreadCount, 2);

    await notifier.markAsRead('n-1');
    expect(notifier.state.unreadCount, 1);
    expect(notifier.state.items.first.isRead, isTrue);

    await notifier.markAllAsRead();
    expect(notifier.state.unreadCount, 0);
    expect(notifier.state.items.every((n) => n.isRead), isTrue);
  });

  testWidgets('NotificationsScreen displays items and marks all as read',
      (tester) async {
    final repo = MockNotificationsRepository();
    when(() => repo.listNotifications(page: 1)).thenAnswer(
      (_) async => PaginatedNotificationsResult(
        items: [
          NotificationModel(
            id: 'n-1',
            type: NotificationType.postLike,
            message: 'liked your post',
            isRead: false,
            createdAt: DateTime(2026, 5, 1),
            actor: const NotificationActorModel(
              id: 'u-2',
              username: 'alex_r',
              fullName: 'Alex Rivera',
            ),
          ),
        ],
        page: 1,
        totalPages: 1,
        total: 1,
      ),
    );
    when(() => repo.getUnreadCount()).thenAnswer((_) async => 1);
    when(() => repo.markAllAsRead()).thenAnswer((_) async {});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          notificationsRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: NotificationsScreen()),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Alex Rivera liked your post'), findsOneWidget);
    expect(find.text('Mark all read'), findsOneWidget);

    await tester.tap(find.text('Mark all read'));
    await tester.pumpAndSettle();

    verify(() => repo.markAllAsRead()).called(1);
  });

  testWidgets('FollowRequestsScreen accepts incoming follow request',
      (tester) async {
    final repo = MockFollowsRepository();
    when(() => repo.listIncomingRequests()).thenAnswer(
      (_) async => [
        FollowRequestItem(
          id: 'req-1',
          followerId: 'u-2',
          createdAt: DateTime(2026, 5, 1),
          follower: const FollowRequestUser(
            id: 'u-2',
            username: 'alex_r',
            fullName: 'Alex Rivera',
          ),
        ),
      ],
    );
    when(() => repo.acceptFollowRequest('req-1')).thenAnswer((_) async {});

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          followsRepositoryProvider.overrideWithValue(repo),
        ],
        child: const MaterialApp(home: FollowRequestsScreen()),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Alex Rivera'), findsOneWidget);
    await tester.tap(find.text('Accept'));
    await tester.pumpAndSettle();

    verify(() => repo.acceptFollowRequest('req-1')).called(1);
    expect(find.text('No pending follow requests.'), findsOneWidget);
  });

  testWidgets('ProfileScreen shows private lock message when user posts return 403',
      (tester) async {
    final authRepo = MockAuthRepository();
    final followsRepo = MockFollowsRepository();

    when(() => authRepo.restoreSession()).thenAnswer(
      (_) async => const UserModel(
        id: 'u-1',
        username: 'maya_lin',
        email: 'maya@example.com',
      ),
    );
    when(() => followsRepo.followUser('u-private')).thenAnswer(
      (_) async => const FollowActionResult(
        followingUserId: 'u-private',
        status: ProfileFollowStatus.pending,
        followersCount: 1,
        followingCount: 0,
      ),
    );

    final authNotifier = AuthNotifier(authRepo);
    await authNotifier.restoreSession();

    const privateProfile = ProfileViewModel(
      userId: 'u-private',
      username: 'secret_creator',
      profile: ProfileSummaryModel(
        id: 'prof-p',
        userId: 'u-private',
        fullName: 'Secret Creator',
        isPrivate: true,
      ),
      stats: ProfileStats(followersCount: 1),
      relationship: ProfileRelationship(followStatus: ProfileFollowStatus.none),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => authNotifier),
          followsRepositoryProvider.overrideWithValue(followsRepo),
          usersRepositoryProvider.overrideWithValue(MockUsersRepository()),
          profileByUsernameProvider('secret_creator')
              .overrideWith((_) async => privateProfile),
          userPostsProvider('u-private').overrideWith(
            (_) async => throw const ApiException(
              message: 'This account is private',
              statusCode: 403,
            ),
          ),
        ],
        child: const MaterialApp(
          home: ProfileScreen(username: 'secret_creator'),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(
      find.text('This account is private. Follow to see their posts.'),
      findsOneWidget,
    );

    await tester.tap(find.byKey(const ValueKey('follow-btn-u-private')));
    await tester.pumpAndSettle();

    expect(find.text('Requested'), findsOneWidget);
    verify(() => followsRepo.followUser('u-private')).called(1);
  });

  testWidgets('ProfileScreen shows Follow Back when followsYou is true and toggles on tap',
      (tester) async {
    final authRepo = MockAuthRepository();
    final followsRepo = MockFollowsRepository();

    when(() => authRepo.restoreSession()).thenAnswer(
      (_) async => const UserModel(
        id: 'u-1',
        username: 'maya_lin',
        email: 'maya@example.com',
      ),
    );
    when(() => followsRepo.followUser('u-follower')).thenAnswer(
      (_) async => const FollowActionResult(
        followingUserId: 'u-follower',
        status: ProfileFollowStatus.accepted,
        followersCount: 1,
        followingCount: 1,
      ),
    );

    final authNotifier = AuthNotifier(authRepo);
    await authNotifier.restoreSession();

    const followerProfile = ProfileViewModel(
      userId: 'u-follower',
      username: 'alex_r',
      profile: ProfileSummaryModel(
        id: 'prof-f',
        userId: 'u-follower',
        fullName: 'Alex Rivera',
      ),
      stats: ProfileStats(),
      relationship: ProfileRelationship(
        followStatus: ProfileFollowStatus.none,
        followsYou: true,
      ),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => authNotifier),
          followsRepositoryProvider.overrideWithValue(followsRepo),
          usersRepositoryProvider.overrideWithValue(MockUsersRepository()),
          profileByUsernameProvider('alex_r')
              .overrideWith((_) async => followerProfile),
          userPostsProvider('u-follower').overrideWith(
            (_) async => const PaginatedPostsResult(items: [], page: 1, totalPages: 1, total: 0),
          ),
        ],
        child: const MaterialApp(
          home: ProfileScreen(username: 'alex_r'),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Follow Back'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('follow-btn-u-follower')));
    await tester.pumpAndSettle();

    expect(find.text('Following'), findsOneWidget);
    verify(() => followsRepo.followUser('u-follower')).called(1);
  });

  testWidgets('FollowListScreen displays Follow Back and triggers followUser',
      (tester) async {
    final authRepo = MockAuthRepository();
    final followsRepo = MockFollowsRepository();

    when(() => authRepo.restoreSession()).thenAnswer(
      (_) async => const UserModel(
        id: 'u-1',
        username: 'maya_lin',
        email: 'maya@example.com',
      ),
    );
    when(() => followsRepo.listFollowers('u-1')).thenAnswer(
      (_) async => const [
        FollowUserListItem(
          userId: 'u-2',
          username: 'alex_r',
          fullName: 'Alex Rivera',
          followStatus: ProfileFollowStatus.none,
          followsYou: true,
        ),
      ],
    );
    when(() => followsRepo.followUser('u-2')).thenAnswer(
      (_) async => const FollowActionResult(
        followingUserId: 'u-2',
        status: ProfileFollowStatus.accepted,
        followersCount: 1,
        followingCount: 1,
      ),
    );

    final authNotifier = AuthNotifier(authRepo);
    await authNotifier.restoreSession();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => authNotifier),
          followsRepositoryProvider.overrideWithValue(followsRepo),
        ],
        child: const MaterialApp(
          home: FollowListScreen(
            userId: 'u-1',
            kind: FollowListKind.followers,
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Follow Back'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('list-follow-btn-u-2')));
    await tester.pumpAndSettle();

    expect(find.text('Following'), findsOneWidget);
    verify(() => followsRepo.followUser('u-2')).called(1);
  });
}

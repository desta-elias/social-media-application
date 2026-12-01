import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:social_media_frontend/core/router/app_routes.dart';
import 'package:social_media_frontend/core/theme/theme_provider.dart';
import 'package:social_media_frontend/features/authentication/data/auth_repository.dart';
import 'package:social_media_frontend/features/authentication/presentation/auth_provider.dart';
import 'package:social_media_frontend/features/chat/data/chat_repository.dart';
import 'package:social_media_frontend/features/chat/data/chat_socket_service.dart';
import 'package:social_media_frontend/features/chat/domain/chat_models.dart';
import 'package:social_media_frontend/features/chat/presentation/providers/chat_socket_provider.dart';
import 'package:social_media_frontend/features/posts/domain/post_model.dart';
import 'package:social_media_frontend/features/posts/presentation/post_providers.dart';
import 'package:social_media_frontend/features/profiles/data/profiles_repository.dart';
import 'package:social_media_frontend/features/profiles/domain/profile_model.dart';
import 'package:social_media_frontend/features/profiles/presentation/edit_profile_screen.dart';
import 'package:social_media_frontend/features/profiles/presentation/profile_provider.dart';
import 'package:social_media_frontend/features/profiles/presentation/profile_screen.dart';
import 'package:social_media_frontend/features/users/data/users_repository.dart';
import 'package:social_media_frontend/features/users/domain/user_model.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockProfilesRepository extends Mock implements ProfilesRepository {}

class MockUsersRepository extends Mock implements UsersRepository {}

class MockChatRepository extends Mock implements ChatRepository {}

class MockChatSocketService extends Mock implements ChatSocketService {}

void main() {
  const currentUser = UserModel(
    id: '11111111-1111-1111-1111-111111111111',
    username: 'maya_lin',
    email: 'maya@example.com',
    profile: ProfileSummaryModel(
      id: '22222222-2222-2222-2222-222222222222',
      userId: '11111111-1111-1111-1111-111111111111',
      fullName: 'Maya Lin',
      bio: 'Visual designer',
      location: 'Tokyo',
      website: 'https://maya.design',
    ),
  );

  final ownProfileView = ProfileViewModel(
    userId: currentUser.id,
    username: currentUser.username,
    profile: currentUser.profile!,
    stats: const ProfileStats(postsCount: 0, followersCount: 0, followingCount: 0),
  );

  const otherProfileView = ProfileViewModel(
    userId: '33333333-3333-3333-3333-333333333333',
    username: 'alex_rivera',
    profile: ProfileSummaryModel(
      id: '44444444-4444-4444-4444-444444444444',
      userId: '33333333-3333-3333-3333-333333333333',
      fullName: 'Alex Rivera',
      bio: 'Street photographer',
    ),
    stats: ProfileStats(),
  );

  ChatSocketService createStubSocketService() {
    final socket = MockChatSocketService();
    when(() => socket.connectionStream).thenAnswer((_) => const Stream.empty());
    when(() => socket.onReconnected).thenAnswer((_) => const Stream.empty());
    when(() => socket.onMessageNew).thenAnswer((_) => const Stream.empty());
    when(() => socket.onMessageUpdated).thenAnswer((_) => const Stream.empty());
    when(() => socket.onMessageDeleted).thenAnswer((_) => const Stream.empty());
    when(() => socket.onMessageDelivered).thenAnswer((_) => const Stream.empty());
    when(() => socket.onMessageRead).thenAnswer((_) => const Stream.empty());
    when(() => socket.onReactionUpdated).thenAnswer((_) => const Stream.empty());
    when(() => socket.onTypingStart).thenAnswer((_) => const Stream.empty());
    when(() => socket.onTypingStop).thenAnswer((_) => const Stream.empty());
    when(() => socket.onPresenceChanged).thenAnswer((_) => const Stream.empty());
    when(() => socket.isConnected).thenReturn(false);
    return socket;
  }

  setUpAll(() {
    registerFallbackValue(const UpdateProfileRequest());
  });

  testWidgets('ProfileScreen renders own profile with Edit Profile button',
      (tester) async {
    final authRepo = MockAuthRepository();
    when(() => authRepo.restoreSession()).thenAnswer((_) async => currentUser);

    final notifier = AuthNotifier(authRepo);
    await notifier.restoreSession();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => notifier),
          myProfileProvider.overrideWith((_) async => ownProfileView),
          userPostsProvider(currentUser.id).overrideWith(
            (_) async => const PaginatedPostsResult(
              items: [],
              page: 1,
              totalPages: 1,
              total: 0,
            ),
          ),
          usersRepositoryProvider.overrideWithValue(MockUsersRepository()),
        ],
        child: const MaterialApp(home: ProfileScreen()),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Maya Lin'), findsOneWidget);
    expect(find.text('Visual designer'), findsOneWidget);
    expect(find.text('Tokyo'), findsOneWidget);
    expect(find.text('Edit Profile'), findsOneWidget);
    expect(find.text('Message'), findsNothing);
  });

  testWidgets(
      'ProfileScreen renders other profile and starts direct chat on Message tap',
      (tester) async {
    final authRepo = MockAuthRepository();
    final chatRepo = MockChatRepository();
    final socketService = createStubSocketService();

    when(() => authRepo.restoreSession()).thenAnswer((_) async => currentUser);
    when(
      () => chatRepo.listConversations(
        page: any(named: 'page'),
        limit: any(named: 'limit'),
        search: any(named: 'search'),
        archived: any(named: 'archived'),
        currentUserId: any(named: 'currentUserId'),
      ),
    ).thenAnswer(
      (_) async => const PaginatedConversationsResult(
        items: [],
        page: 1,
        totalPages: 1,
        total: 0,
      ),
    );
    when(
      () => chatRepo.startDirectConversation(
        otherProfileView.userId,
        currentUserId: currentUser.id,
      ),
    ).thenAnswer(
      (_) async => ConversationModel(
        id: 'conv-direct-1',
        type: ConversationType.direct,
        otherParticipant: const ChatUserModel(
          id: '33333333-3333-3333-3333-333333333333',
          username: 'alex_rivera',
          fullName: 'Alex Rivera',
        ),
        createdAt: DateTime(2026, 6, 1),
        updatedAt: DateTime(2026, 6, 1),
      ),
    );

    final notifier = AuthNotifier(authRepo);
    await notifier.restoreSession();

    final router = GoRouter(
      initialLocation: AppRoutes.profileByUsername('alex_rivera'),
      routes: [
        GoRoute(
          path: '/profile/:username',
          builder: (_, state) => ProfileScreen(
            username: state.pathParameters['username'],
          ),
        ),
        GoRoute(
          path: '/chat/:id',
          builder: (_, state) => Scaffold(
            body: Text('Chat Thread ${state.pathParameters['id']}'),
          ),
        ),
      ],
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => notifier),
          chatSocketLifecycleProvider.overrideWith((_) {}),
          chatSocketServiceProvider.overrideWithValue(socketService),
          chatRepositoryProvider.overrideWithValue(chatRepo),
          profileByUsernameProvider('alex_rivera')
              .overrideWith((_) async => otherProfileView),
          userPostsProvider(otherProfileView.userId).overrideWith(
            (_) async => const PaginatedPostsResult(
              items: [],
              page: 1,
              totalPages: 1,
              total: 0,
            ),
          ),
          usersRepositoryProvider.overrideWithValue(MockUsersRepository()),
        ],
        child: MaterialApp.router(routerConfig: router),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Alex Rivera'), findsOneWidget);
    expect(find.text('Follow'), findsOneWidget);
    expect(
      find.byKey(const ValueKey('message-user-33333333-3333-3333-3333-333333333333')),
      findsOneWidget,
    );

    await tester.tap(find.text('Message'));
    await tester.pumpAndSettle();

    verify(
      () => chatRepo.startDirectConversation(
        otherProfileView.userId,
        currentUserId: currentUser.id,
      ),
    ).called(1);
    expect(find.text('Chat Thread conv-direct-1'), findsOneWidget);
  });

  testWidgets('EditProfileScreen validates URL and submits update to API repository',
      (tester) async {
    final authRepo = MockAuthRepository();
    final profilesRepo = MockProfilesRepository();
    when(() => authRepo.restoreSession()).thenAnswer((_) async => currentUser);
    when(() => profilesRepo.updateMyProfile(any())).thenAnswer(
      (_) async => ownProfileView,
    );

    final notifier = AuthNotifier(authRepo);
    await notifier.restoreSession();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => notifier),
          profilesRepositoryProvider.overrideWithValue(profilesRepo),
        ],
        child: const MaterialApp(home: EditProfileScreen()),
      ),
    );

    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Full Name'),
      'Maya Lin Updated',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Website'),
      'not-a-url',
    );

    await tester.ensureVisible(find.text('Save Changes'));
    await tester.tap(find.text('Save Changes'));
    await tester.pump();

    expect(find.text('Enter a valid http:// or https:// URL'), findsOneWidget);
    verifyNever(() => profilesRepo.updateMyProfile(any()));

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Website'),
      'https://maya.studio',
    );
    await tester.tap(find.text('Save Changes'));
    await tester.pump();

    verify(() => profilesRepo.updateMyProfile(any())).called(1);
  });

  testWidgets('ProfileScreen theme button switches between Dark and Light mode',
      (tester) async {
    final authRepo = MockAuthRepository();
    when(() => authRepo.restoreSession()).thenAnswer((_) async => currentUser);

    final notifier = AuthNotifier(authRepo);
    await notifier.restoreSession();

    late WidgetRef capturedRef;

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => notifier),
          myProfileProvider.overrideWith((_) async => ownProfileView),
          userPostsProvider(currentUser.id).overrideWith(
            (_) async => const PaginatedPostsResult(
              items: [],
              page: 1,
              totalPages: 1,
              total: 0,
            ),
          ),
          usersRepositoryProvider.overrideWithValue(MockUsersRepository()),
        ],
        child: Consumer(
          builder: (context, ref, _) {
            capturedRef = ref;
            final mode = ref.watch(themeModeProvider);
            return MaterialApp(
              themeMode: mode,
              home: const ProfileScreen(),
            );
          },
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(capturedRef.read(themeModeProvider), ThemeMode.system);

    await tester.tap(find.byKey(const ValueKey('profile-theme-button')));
    await tester.pumpAndSettle();

    expect(find.text('Appearance'), findsOneWidget);
    await tester.tap(find.text('Dark mode'));
    await tester.pumpAndSettle();
    expect(capturedRef.read(themeModeProvider), ThemeMode.dark);

    await tester.tap(find.byKey(const ValueKey('profile-theme-button')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Light mode'));
    await tester.pumpAndSettle();
    expect(capturedRef.read(themeModeProvider), ThemeMode.light);
  });
}

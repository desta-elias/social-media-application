import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:social_media_frontend/core/network/api_exception.dart';
import 'package:social_media_frontend/features/authentication/data/auth_repository.dart';
import 'package:social_media_frontend/features/authentication/presentation/auth_provider.dart';
import 'package:social_media_frontend/features/feed/data/feed_repository.dart';
import 'package:social_media_frontend/features/feed/domain/feed_response.dart';
import 'package:social_media_frontend/features/feed/presentation/feed_provider.dart';
import 'package:social_media_frontend/features/feed/presentation/home_feed_screen.dart';
import 'package:social_media_frontend/features/posts/data/posts_repository.dart';
import 'package:social_media_frontend/features/posts/domain/post_model.dart';
import 'package:social_media_frontend/features/users/domain/user_model.dart';

class MockFeedRepository extends Mock implements FeedRepository {}

class MockPostsRepository extends Mock implements PostsRepository {}

class MockAuthRepository extends Mock implements AuthRepository {}

void main() {
  final samplePost1 = PostModel(
    id: 'post-1',
    userId: 'user-1',
    caption: 'Golden hour walk in Lisbon',
    visibility: PostVisibility.public,
    createdAt: DateTime(2026, 5, 1, 10),
    updatedAt: DateTime(2026, 5, 1, 10),
    author: const PostAuthorModel(
      id: 'user-1',
      username: 'maya_lin',
      fullName: 'Maya Lin',
    ),
    likesCount: 3,
    commentsCount: 1,
    isLikedByMe: false,
    isBookmarkedByMe: false,
  );

  final samplePost2 = PostModel(
    id: 'post-2',
    userId: 'user-2',
    caption: 'Minimal architecture studies',
    visibility: PostVisibility.public,
    createdAt: DateTime(2026, 5, 1, 9),
    updatedAt: DateTime(2026, 5, 1, 9),
    author: const PostAuthorModel(
      id: 'user-2',
      username: 'alex_r',
      fullName: 'Alex Rivera',
    ),
    likesCount: 10,
    commentsCount: 2,
  );

  group('FeedNotifier cursor pagination & optimistic interactions', () {
    late MockFeedRepository feedRepo;
    late MockPostsRepository postsRepo;

    setUp(() {
      feedRepo = MockFeedRepository();
      postsRepo = MockPostsRepository();
    });

    test('loads initial page and cursor-paginates without duplicates',
        () async {
      when(() => feedRepo.getFeed(cursor: null, limit: any(named: 'limit')))
          .thenAnswer(
        (_) async => FeedResponse(
          items: [samplePost1],
          nextCursor: 'cursor-page-2',
          hasMore: true,
        ),
      );
      when(
        () => feedRepo.getFeed(
          cursor: 'cursor-page-2',
          limit: any(named: 'limit'),
        ),
      ).thenAnswer(
        (_) async => FeedResponse(
          items: [samplePost2],
          nextCursor: null,
          hasMore: false,
        ),
      );

      final notifier = FeedNotifier(
        feedRepository: feedRepo,
        postsRepository: postsRepo,
      );

      await notifier.loadInitial();
      expect(notifier.state.items.length, 1);
      expect(notifier.state.hasMore, isTrue);

      await notifier.loadMore();
      expect(notifier.state.items.length, 2);
      expect(notifier.state.hasMore, isFalse);

      // Subsequent loadMore when hasMore == false should do nothing
      await notifier.loadMore();
      verify(
        () => feedRepo.getFeed(
          cursor: any(named: 'cursor'),
          limit: any(named: 'limit'),
        ),
      ).called(2);
    });

    test('rolls back optimistic like and bookmark when API request fails',
        () async {
      when(() => feedRepo.getFeed(cursor: null, limit: any(named: 'limit')))
          .thenAnswer(
        (_) async => FeedResponse(
          items: [samplePost1],
          nextCursor: null,
          hasMore: false,
        ),
      );
      when(() => postsRepo.likePost('post-1')).thenThrow(
        const ApiException(message: 'Network failure', statusCode: 500),
      );
      when(() => postsRepo.bookmarkPost('post-1')).thenThrow(
        const ApiException(message: 'Bookmark error', statusCode: 500),
      );

      final notifier = FeedNotifier(
        feedRepository: feedRepo,
        postsRepository: postsRepo,
      );
      await notifier.loadInitial();

      final liked = await notifier.toggleLike('post-1');
      expect(liked, isFalse);
      expect(notifier.state.items.first.isLikedByMe, isFalse);
      expect(notifier.state.items.first.likesCount, 3);
      expect(notifier.state.actionErrorMessage, 'Network failure');

      final bookmarked = await notifier.toggleBookmark('post-1');
      expect(bookmarked, isFalse);
      expect(notifier.state.items.first.isBookmarkedByMe, isFalse);
      expect(notifier.state.actionErrorMessage, 'Bookmark error');
    });
  });

  group('HomeFeedScreen widget', () {
    testWidgets('renders loaded posts and triggers optimistic like',
        (tester) async {
      final feedRepo = MockFeedRepository();
      final postsRepo = MockPostsRepository();
      final authRepo = MockAuthRepository();

      when(() => authRepo.restoreSession()).thenAnswer(
        (_) async => const UserModel(
          id: 'user-1',
          username: 'maya_lin',
          email: 'maya@example.com',
        ),
      );
      when(() => feedRepo.getFeed(cursor: null, limit: any(named: 'limit')))
          .thenAnswer(
        (_) async => FeedResponse(
          items: [samplePost1],
          nextCursor: null,
          hasMore: false,
        ),
      );
      when(() => postsRepo.likePost('post-1')).thenAnswer(
        (_) async => const LikeToggleResult(
          postId: 'post-1',
          likesCount: 4,
          isLikedByMe: true,
        ),
      );

      final authNotifier = AuthNotifier(authRepo);
      await authNotifier.restoreSession();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authStateProvider.overrideWith((_) => authNotifier),
            feedRepositoryProvider.overrideWithValue(feedRepo),
            postsRepositoryProvider.overrideWithValue(postsRepo),
          ],
          child: const MaterialApp(home: HomeFeedScreen()),
        ),
      );

      await tester.pumpAndSettle();

      expect(find.text('Golden hour walk in Lisbon'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);

      await tester.tap(find.byKey(const ValueKey('like-btn-post-1')));
      await tester.pumpAndSettle();

      expect(find.text('4'), findsOneWidget);
      verify(() => postsRepo.likePost('post-1')).called(1);
    });
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:social_media_frontend/features/authentication/data/auth_repository.dart';
import 'package:social_media_frontend/features/authentication/presentation/auth_provider.dart';
import 'package:social_media_frontend/features/comments/data/comments_repository.dart';
import 'package:social_media_frontend/features/comments/domain/comment_model.dart';
import 'package:social_media_frontend/features/comments/presentation/widgets/comments_section.dart';
import 'package:social_media_frontend/features/posts/data/posts_repository.dart';
import 'package:social_media_frontend/features/posts/domain/post_model.dart';
import 'package:social_media_frontend/features/posts/presentation/create_post_screen.dart';
import 'package:social_media_frontend/features/posts/presentation/widgets/post_card.dart';
import 'package:social_media_frontend/features/users/domain/user_model.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockPostsRepository extends Mock implements PostsRepository {}

class MockCommentsRepository extends Mock implements CommentsRepository {}

void main() {
  setUpAll(() {
    registerFallbackValue(const CreatePostRequest());
  });

  testWidgets('CreatePostScreen validates empty caption and no media',
      (tester) async {
    final postsRepo = MockPostsRepository();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          postsRepositoryProvider.overrideWithValue(postsRepo),
        ],
        child: const MaterialApp(home: CreatePostScreen()),
      ),
    );

    await tester.pumpAndSettle();

    await tester.ensureVisible(
      find.byKey(const ValueKey('publish-post-btn')),
    );
    await tester.tap(find.byKey(const ValueKey('publish-post-btn')));
    await tester.pumpAndSettle();

    expect(
      find.text('Add a caption or attach at least one photo or video.'),
      findsOneWidget,
    );
    verifyNever(() => postsRepo.createPost(any()));
  });

  testWidgets('PostCard renders post info and dispatches interaction callbacks',
      (tester) async {
    var liked = false;
    var bookmarked = false;

    final post = PostModel(
      id: 'p-1',
      userId: 'u-1',
      caption: 'Morning espresso',
      visibility: PostVisibility.followers,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
      author: const PostAuthorModel(
        id: 'u-1',
        username: 'maya_lin',
        fullName: 'Maya Lin',
      ),
      likesCount: 5,
      commentsCount: 2,
    );

    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: PostCard(
            post: post,
            isOwner: true,
            onToggleLike: () => liked = true,
            onToggleBookmark: () => bookmarked = true,
          ),
        ),
      ),
    );

    expect(find.text('Maya Lin'), findsOneWidget);
    expect(find.text('Morning espresso'), findsOneWidget);
    expect(find.text('5'), findsOneWidget);
    expect(find.text('2'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('like-btn-p-1')));
    await tester.tap(find.byKey(const ValueKey('bookmark-btn-p-1')));
    expect(liked, isTrue);
    expect(bookmarked, isTrue);
  });

  testWidgets('CommentsSection renders comments/replies and posts new comment',
      (tester) async {
    final authRepo = MockAuthRepository();
    final commentsRepo = MockCommentsRepository();

    when(() => authRepo.restoreSession()).thenAnswer(
      (_) async => const UserModel(
        id: 'u-1',
        username: 'maya_lin',
        email: 'maya@example.com',
      ),
    );

    final existingComment = CommentModel(
      id: 'c-1',
      postId: 'p-1',
      userId: 'u-2',
      content: 'Amazing shot!',
      createdAt: DateTime(2026, 5, 1),
      updatedAt: DateTime(2026, 5, 1),
      author: const CommentAuthorModel(
        id: 'u-2',
        username: 'alex_r',
        fullName: 'Alex Rivera',
      ),
      repliesCount: 1,
      replies: [
        CommentModel(
          id: 'c-2',
          postId: 'p-1',
          userId: 'u-1',
          parentCommentId: 'c-1',
          content: 'Thank you!',
          createdAt: DateTime(2026, 5, 1),
          updatedAt: DateTime(2026, 5, 1),
          author: const CommentAuthorModel(
            id: 'u-1',
            username: 'maya_lin',
            fullName: 'Maya Lin',
          ),
        ),
      ],
    );

    when(() => commentsRepo.listComments('p-1', page: 1)).thenAnswer(
      (_) async => PaginatedCommentsResult(
        items: [existingComment],
        page: 1,
        totalPages: 1,
        total: 1,
      ),
    );
    when(() => commentsRepo.createComment('p-1', 'Love the lighting'))
        .thenAnswer(
      (_) async => CommentModel(
        id: 'c-3',
        postId: 'p-1',
        userId: 'u-1',
        content: 'Love the lighting',
        createdAt: DateTime(2026, 5, 1),
        updatedAt: DateTime(2026, 5, 1),
        author: const CommentAuthorModel(
          id: 'u-1',
          username: 'maya_lin',
          fullName: 'Maya Lin',
        ),
      ),
    );

    final authNotifier = AuthNotifier(authRepo);
    await authNotifier.restoreSession();

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          authStateProvider.overrideWith((_) => authNotifier),
          commentsRepositoryProvider.overrideWithValue(commentsRepo),
        ],
        child: const MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: CommentsSection(postId: 'p-1', commentsEnabled: true),
            ),
          ),
        ),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Amazing shot!'), findsOneWidget);
    expect(find.text('Thank you!'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('comment-input')),
      'Love the lighting',
    );
    await tester.tap(find.byKey(const ValueKey('send-comment-btn')));
    await tester.pumpAndSettle();

    expect(find.text('Love the lighting'), findsOneWidget);
    verify(() => commentsRepo.createComment('p-1', 'Love the lighting'))
        .called(1);
  });
}

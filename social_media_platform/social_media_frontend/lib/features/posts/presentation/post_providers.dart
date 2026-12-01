import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../authentication/presentation/auth_provider.dart';
import '../../feed/presentation/feed_provider.dart';
import '../../media/data/media_remote_data_source.dart';
import '../../media/domain/media_model.dart';
import '../data/posts_repository.dart';
import '../domain/post_model.dart';

final postDetailProvider =
    FutureProvider.family<PostModel, String>((ref, postId) async {
  ref.watch(authStateProvider.select((s) => s.user?.id));
  return ref.watch(postsRepositoryProvider).getPostById(postId);
});

final userPostsProvider =
    FutureProvider.family<PaginatedPostsResult, String>((ref, userId) async {
  ref.watch(authStateProvider.select((s) => s.user?.id));
  return ref.watch(postsRepositoryProvider).listUserPosts(userId);
});

class CreatePostState {
  const CreatePostState({
    this.isSubmitting = false,
    this.uploadProgress = 0,
    this.uploadingLabel,
    this.errorMessage,
  });

  final bool isSubmitting;
  final double uploadProgress;
  final String? uploadingLabel;
  final String? errorMessage;

  CreatePostState copyWith({
    bool? isSubmitting,
    double? uploadProgress,
    String? uploadingLabel,
    bool clearLabel = false,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CreatePostState(
      isSubmitting: isSubmitting ?? this.isSubmitting,
      uploadProgress: uploadProgress ?? this.uploadProgress,
      uploadingLabel:
          clearLabel ? null : (uploadingLabel ?? this.uploadingLabel),
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final createPostProvider =
    StateNotifierProvider<CreatePostNotifier, CreatePostState>((ref) {
  return CreatePostNotifier(ref);
});

class CreatePostNotifier extends StateNotifier<CreatePostState> {
  CreatePostNotifier(this._ref) : super(const CreatePostState());

  final Ref _ref;
  CancelToken? _cancelToken;

  Future<PostModel?> submitPost({
    required String caption,
    required List<PendingLocalMedia> mediaFiles,
    required PostVisibility visibility,
    required bool commentsEnabled,
  }) async {
    final trimmedCaption = caption.trim();
    if (trimmedCaption.isEmpty && mediaFiles.isEmpty) {
      state = state.copyWith(
        errorMessage: 'Add a caption or attach at least one photo or video.',
      );
      return null;
    }

    _cancelToken = CancelToken();
    state = const CreatePostState(
      isSubmitting: true,
      uploadProgress: 0,
      uploadingLabel: 'Preparing upload...',
    );

    final mediaDataSource = _ref.read(mediaRemoteDataSourceProvider);
    final uploadedIds = <String>[];

    try {
      for (var i = 0; i < mediaFiles.length; i++) {
        final item = mediaFiles[i];
        state = state.copyWith(
          uploadingLabel: 'Uploading ${i + 1} of ${mediaFiles.length}...',
        );

        final uploaded = await mediaDataSource.uploadFile(
          filePath: item.filePath,
          fileName: item.fileName,
          cancelToken: _cancelToken,
          onProgress: (fileProgress) {
            final overall = (i + fileProgress) / mediaFiles.length;
            state = state.copyWith(uploadProgress: overall.clamp(0.0, 1.0));
          },
        );
        uploadedIds.add(uploaded.id);
      }

      state = state.copyWith(
        uploadProgress: 1.0,
        uploadingLabel: 'Publishing post...',
      );

      final created = await _ref.read(postsRepositoryProvider).createPost(
            CreatePostRequest(
              caption: trimmedCaption.isEmpty ? null : trimmedCaption,
              visibility: visibility,
              commentsEnabled: commentsEnabled,
              mediaIds: uploadedIds,
            ),
          );

      _ref.read(feedProvider.notifier).prependPost(created);
      _ref.invalidate(userPostsProvider(created.userId));
      state = const CreatePostState();
      _cancelToken = null;
      return created;
    } on ApiException catch (e) {
      state = CreatePostState(errorMessage: e.message);
      _cancelToken = null;
      return null;
    } catch (_) {
      state = const CreatePostState(
        errorMessage: 'Could not publish your post. Please try again.',
      );
      _cancelToken = null;
      return null;
    }
  }

  void cancelUpload() {
    _cancelToken?.cancel('Cancelled by user');
    _cancelToken = null;
    state = const CreatePostState(errorMessage: 'Upload cancelled');
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }
}

final postActionsControllerProvider = Provider<PostActionsController>((ref) {
  return PostActionsController(ref);
});

class PostActionsController {
  PostActionsController(this._ref);

  final Ref _ref;

  Future<PostModel> toggleLike(PostModel post) async {
    final repo = _ref.read(postsRepositoryProvider);
    final result = post.isLikedByMe
        ? await repo.unlikePost(post.id)
        : await repo.likePost(post.id);
    final updated = post.copyWith(
      isLikedByMe: result.isLikedByMe,
      likesCount: result.likesCount,
    );
    _ref.read(feedProvider.notifier).syncPost(updated);
    return updated;
  }

  Future<PostModel> toggleBookmark(PostModel post) async {
    final repo = _ref.read(postsRepositoryProvider);
    final bookmarked = post.isBookmarkedByMe
        ? await repo.removeBookmark(post.id)
        : await repo.bookmarkPost(post.id);
    final updated = post.copyWith(isBookmarkedByMe: bookmarked);
    _ref.read(feedProvider.notifier).syncPost(updated);
    return updated;
  }

  Future<PostModel> updatePost(String postId, UpdatePostRequest request) async {
    final updated =
        await _ref.read(postsRepositoryProvider).updatePost(postId, request);
    _ref.read(feedProvider.notifier).syncPost(updated);
    _ref.invalidate(postDetailProvider(postId));
    _ref.invalidate(userPostsProvider(updated.userId));
    return updated;
  }

  Future<void> deletePost(PostModel post) async {
    await _ref.read(postsRepositoryProvider).deletePost(post.id);
    _ref.read(feedProvider.notifier).removePost(post.id);
    _ref.invalidate(userPostsProvider(post.userId));
  }
}

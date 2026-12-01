import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../authentication/presentation/auth_provider.dart';
import '../../posts/data/posts_repository.dart';
import '../../posts/domain/post_model.dart';
import '../data/feed_repository.dart';

class FeedState {
  const FeedState({
    this.items = const [],
    this.nextCursor,
    this.hasMore = false,
    this.isLoadingInitial = false,
    this.isRefreshing = false,
    this.isLoadingMore = false,
    this.errorMessage,
    this.actionErrorMessage,
  });

  final List<PostModel> items;
  final String? nextCursor;
  final bool hasMore;
  final bool isLoadingInitial;
  final bool isRefreshing;
  final bool isLoadingMore;
  final String? errorMessage;
  final String? actionErrorMessage;

  FeedState copyWith({
    List<PostModel>? items,
    String? nextCursor,
    bool clearNextCursor = false,
    bool? hasMore,
    bool? isLoadingInitial,
    bool? isRefreshing,
    bool? isLoadingMore,
    String? errorMessage,
    bool clearError = false,
    String? actionErrorMessage,
    bool clearActionError = false,
  }) {
    return FeedState(
      items: items ?? this.items,
      nextCursor: clearNextCursor ? null : (nextCursor ?? this.nextCursor),
      hasMore: hasMore ?? this.hasMore,
      isLoadingInitial: isLoadingInitial ?? this.isLoadingInitial,
      isRefreshing: isRefreshing ?? this.isRefreshing,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
      actionErrorMessage: clearActionError
          ? null
          : (actionErrorMessage ?? this.actionErrorMessage),
    );
  }
}

final feedProvider = StateNotifierProvider<FeedNotifier, FeedState>((ref) {
  ref.watch(authStateProvider.select((s) => s.user?.id));
  return FeedNotifier(
    feedRepository: ref.watch(feedRepositoryProvider),
    postsRepository: ref.watch(postsRepositoryProvider),
  )..loadInitial();
});

class FeedNotifier extends StateNotifier<FeedState> {
  FeedNotifier({
    required FeedRepository feedRepository,
    required PostsRepository postsRepository,
  })  : _feedRepository = feedRepository,
        _postsRepository = postsRepository,
        super(const FeedState());

  final FeedRepository _feedRepository;
  final PostsRepository _postsRepository;

  Future<void> loadInitial() async {
    if (state.isLoadingInitial) return;
    state = state.copyWith(
      isLoadingInitial: true,
      clearError: true,
      clearActionError: true,
    );
    try {
      final response = await _feedRepository.getFeed();
      state = state.copyWith(
        items: response.items,
        nextCursor: response.nextCursor,
        clearNextCursor: response.nextCursor == null,
        hasMore: response.hasMore,
        isLoadingInitial: false,
      );
    } on ApiException catch (e) {
      state = state.copyWith(
        isLoadingInitial: false,
        errorMessage: e.message,
      );
    } catch (_) {
      state = state.copyWith(
        isLoadingInitial: false,
        errorMessage: 'Unable to load feed right now.',
      );
    }
  }

  Future<void> refresh() async {
    if (state.isRefreshing) return;
    state = state.copyWith(
      isRefreshing: true,
      clearError: true,
      clearActionError: true,
    );
    try {
      final response = await _feedRepository.getFeed();
      state = state.copyWith(
        items: response.items,
        nextCursor: response.nextCursor,
        clearNextCursor: response.nextCursor == null,
        hasMore: response.hasMore,
        isRefreshing: false,
      );
    } on ApiException catch (e) {
      state = state.copyWith(
        isRefreshing: false,
        actionErrorMessage: e.message,
      );
    } catch (_) {
      state = state.copyWith(
        isRefreshing: false,
        actionErrorMessage: 'Failed to refresh feed.',
      );
    }
  }

  Future<void> loadMore() async {
    if (state.isLoadingInitial ||
        state.isRefreshing ||
        state.isLoadingMore ||
        !state.hasMore ||
        state.nextCursor == null) {
      return;
    }

    state = state.copyWith(isLoadingMore: true, clearActionError: true);
    try {
      final response = await _feedRepository.getFeed(cursor: state.nextCursor);
      final existingIds = state.items.map((e) => e.id).toSet();
      final appended =
          response.items.where((item) => !existingIds.contains(item.id));
      state = state.copyWith(
        items: [...state.items, ...appended],
        nextCursor: response.nextCursor,
        clearNextCursor: response.nextCursor == null,
        hasMore: response.hasMore,
        isLoadingMore: false,
      );
    } on ApiException catch (e) {
      state = state.copyWith(
        isLoadingMore: false,
        actionErrorMessage: e.message,
      );
    } catch (_) {
      state = state.copyWith(
        isLoadingMore: false,
        actionErrorMessage: 'Could not load more posts.',
      );
    }
  }

  Future<bool> toggleLike(String postId) async {
    final index = state.items.indexWhere((p) => p.id == postId);
    if (index == -1) return false;

    final previous = state.items[index];
    final nextLiked = !previous.isLikedByMe;
    final nextCount =
        (previous.likesCount + (nextLiked ? 1 : -1)).clamp(0, 1 << 30);

    final optimistic = previous.copyWith(
      isLikedByMe: nextLiked,
      likesCount: nextCount,
    );
    _replaceAt(index, optimistic);

    try {
      final result = nextLiked
          ? await _postsRepository.likePost(postId)
          : await _postsRepository.unlikePost(postId);
      final currentIdx = state.items.indexWhere((p) => p.id == postId);
      if (currentIdx != -1) {
        _replaceAt(
          currentIdx,
          state.items[currentIdx].copyWith(
            isLikedByMe: result.isLikedByMe,
            likesCount: result.likesCount,
          ),
        );
      }
      return true;
    } on ApiException catch (e) {
      final currentIdx = state.items.indexWhere((p) => p.id == postId);
      if (currentIdx != -1) {
        _replaceAt(currentIdx, previous);
      }
      state = state.copyWith(actionErrorMessage: e.message);
      return false;
    } catch (_) {
      final currentIdx = state.items.indexWhere((p) => p.id == postId);
      if (currentIdx != -1) {
        _replaceAt(currentIdx, previous);
      }
      state = state.copyWith(actionErrorMessage: 'Failed to update like');
      return false;
    }
  }

  Future<bool> toggleBookmark(String postId) async {
    final index = state.items.indexWhere((p) => p.id == postId);
    if (index == -1) return false;

    final previous = state.items[index];
    final nextBookmarked = !previous.isBookmarkedByMe;
    _replaceAt(index, previous.copyWith(isBookmarkedByMe: nextBookmarked));

    try {
      final serverBookmarked = nextBookmarked
          ? await _postsRepository.bookmarkPost(postId)
          : await _postsRepository.removeBookmark(postId);
      final currentIdx = state.items.indexWhere((p) => p.id == postId);
      if (currentIdx != -1) {
        _replaceAt(
          currentIdx,
          state.items[currentIdx].copyWith(isBookmarkedByMe: serverBookmarked),
        );
      }
      return true;
    } on ApiException catch (e) {
      final currentIdx = state.items.indexWhere((p) => p.id == postId);
      if (currentIdx != -1) {
        _replaceAt(currentIdx, previous);
      }
      state = state.copyWith(actionErrorMessage: e.message);
      return false;
    } catch (_) {
      final currentIdx = state.items.indexWhere((p) => p.id == postId);
      if (currentIdx != -1) {
        _replaceAt(currentIdx, previous);
      }
      state = state.copyWith(actionErrorMessage: 'Failed to update bookmark');
      return false;
    }
  }

  void prependPost(PostModel post) {
    final withoutDup = state.items.where((p) => p.id != post.id).toList();
    state = state.copyWith(items: [post, ...withoutDup]);
  }

  void syncPost(PostModel post) {
    final index = state.items.indexWhere((p) => p.id == post.id);
    if (index != -1) {
      _replaceAt(index, post);
    }
  }

  void removePost(String postId) {
    state = state.copyWith(
      items: state.items.where((p) => p.id != postId).toList(),
    );
  }

  void incrementCommentsCount(String postId, {int delta = 1}) {
    final index = state.items.indexWhere((p) => p.id == postId);
    if (index != -1) {
      final item = state.items[index];
      _replaceAt(
        index,
        item.copyWith(
          commentsCount: (item.commentsCount + delta).clamp(0, 1 << 30),
        ),
      );
    }
  }

  void clearActionError() {
    state = state.copyWith(clearActionError: true);
  }

  void _replaceAt(int index, PostModel updated) {
    final updatedList = [...state.items];
    updatedList[index] = updated;
    state = state.copyWith(items: updatedList);
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../authentication/presentation/auth_provider.dart';
import '../../feed/presentation/feed_provider.dart';
import '../../posts/data/posts_repository.dart';
import '../../posts/domain/post_model.dart';
import '../data/bookmarks_repository.dart';

class BookmarksState {
  const BookmarksState({
    this.items = const [],
    this.page = 1,
    this.totalPages = 1,
    this.isLoading = false,
    this.errorMessage,
  });

  final List<PostModel> items;
  final int page;
  final int totalPages;
  final bool isLoading;
  final String? errorMessage;

  bool get hasMore => page < totalPages;

  BookmarksState copyWith({
    List<PostModel>? items,
    int? page,
    int? totalPages,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return BookmarksState(
      items: items ?? this.items,
      page: page ?? this.page,
      totalPages: totalPages ?? this.totalPages,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final bookmarksProvider =
    StateNotifierProvider<BookmarksNotifier, BookmarksState>((ref) {
  ref.watch(authStateProvider.select((s) => s.user?.id));
  return BookmarksNotifier(ref)..load();
});

class BookmarksNotifier extends StateNotifier<BookmarksState> {
  BookmarksNotifier(this._ref) : super(const BookmarksState());

  final Ref _ref;

  Future<void> load({int page = 1}) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final result =
          await _ref.read(bookmarksRepositoryProvider).listMyBookmarks(page: page);
      state = state.copyWith(
        items: page == 1 ? result.items : [...state.items, ...result.items],
        page: result.page,
        totalPages: result.totalPages,
        isLoading: false,
      );
    } on ApiException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Failed to load bookmarks',
      );
    }
  }

  Future<void> removeBookmark(PostModel post) async {
    final prev = state.items;
    state = state.copyWith(
      items: state.items.where((p) => p.id != post.id).toList(),
    );
    try {
      await _ref.read(postsRepositoryProvider).removeBookmark(post.id);
      _ref
          .read(feedProvider.notifier)
          .syncPost(post.copyWith(isBookmarkedByMe: false));
    } catch (_) {
      state = state.copyWith(items: prev);
    }
  }
}

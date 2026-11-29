import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../feed/presentation/feed_provider.dart';
import '../data/comments_repository.dart';
import '../domain/comment_model.dart';

class CommentsState {
  const CommentsState({
    this.items = const [],
    this.page = 1,
    this.totalPages = 1,
    this.isLoading = false,
    this.isSubmitting = false,
    this.errorMessage,
  });

  final List<CommentModel> items;
  final int page;
  final int totalPages;
  final bool isLoading;
  final bool isSubmitting;
  final String? errorMessage;

  bool get hasMore => page < totalPages;

  CommentsState copyWith({
    List<CommentModel>? items,
    int? page,
    int? totalPages,
    bool? isLoading,
    bool? isSubmitting,
    String? errorMessage,
    bool clearError = false,
  }) {
    return CommentsState(
      items: items ?? this.items,
      page: page ?? this.page,
      totalPages: totalPages ?? this.totalPages,
      isLoading: isLoading ?? this.isLoading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final commentsProvider =
    StateNotifierProvider.family<CommentsNotifier, CommentsState, String>(
  (ref, postId) => CommentsNotifier(ref, postId)..load(),
);

class CommentsNotifier extends StateNotifier<CommentsState> {
  CommentsNotifier(this._ref, this._postId) : super(const CommentsState());

  final Ref _ref;
  final String _postId;

  Future<void> load({int page = 1}) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final result = await _ref
          .read(commentsRepositoryProvider)
          .listComments(_postId, page: page);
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
        errorMessage: 'Failed to load comments',
      );
    }
  }

  Future<bool> addComment(String content) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return false;
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final created = await _ref
          .read(commentsRepositoryProvider)
          .createComment(_postId, trimmed);
      state = state.copyWith(
        items: [created, ...state.items],
        isSubmitting: false,
      );
      _ref.read(feedProvider.notifier).incrementCommentsCount(_postId);
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Failed to post comment',
      );
      return false;
    }
  }

  Future<bool> addReply(String parentCommentId, String content) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return false;
    state = state.copyWith(isSubmitting: true, clearError: true);
    try {
      final reply = await _ref
          .read(commentsRepositoryProvider)
          .replyToComment(parentCommentId, trimmed);
      final updated = state.items.map((c) {
        if (c.id == parentCommentId) {
          return c.copyWith(
            repliesCount: c.repliesCount + 1,
            replies: [...c.replies, reply],
          );
        }
        return c;
      }).toList();
      state = state.copyWith(items: updated, isSubmitting: false);
      _ref.read(feedProvider.notifier).incrementCommentsCount(_postId);
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'Failed to post reply',
      );
      return false;
    }
  }

  Future<bool> editComment(String commentId, String content) async {
    final trimmed = content.trim();
    if (trimmed.isEmpty) return false;
    try {
      final updatedComment = await _ref
          .read(commentsRepositoryProvider)
          .updateComment(commentId, trimmed);
      final updated = state.items.map((c) {
        if (c.id == commentId) {
          return c.copyWith(
            content: updatedComment.content,
            updatedAt: updatedComment.updatedAt,
          );
        }
        final updatedReplies = c.replies
            .map(
              (r) => r.id == commentId
                  ? r.copyWith(
                      content: updatedComment.content,
                      updatedAt: updatedComment.updatedAt,
                    )
                  : r,
            )
            .toList();
        return c.copyWith(replies: updatedReplies);
      }).toList();
      state = state.copyWith(items: updated);
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(errorMessage: e.message);
      return false;
    }
  }

  Future<bool> deleteComment(String commentId) async {
    try {
      await _ref.read(commentsRepositoryProvider).deleteComment(commentId);
      final remaining = <CommentModel>[];
      for (final c in state.items) {
        if (c.id == commentId) {
          _ref.read(feedProvider.notifier).incrementCommentsCount(
                _postId,
                delta: -(1 + c.replies.length),
              );
          continue;
        }
        final beforeLen = c.replies.length;
        final filteredReplies =
            c.replies.where((r) => r.id != commentId).toList();
        if (filteredReplies.length != beforeLen) {
          _ref.read(feedProvider.notifier).incrementCommentsCount(
                _postId,
                delta: -1,
              );
        }
        remaining.add(
          c.copyWith(
            repliesCount: filteredReplies.length,
            replies: filteredReplies,
          ),
        );
      }
      state = state.copyWith(items: remaining);
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(errorMessage: e.message);
      return false;
    }
  }
}

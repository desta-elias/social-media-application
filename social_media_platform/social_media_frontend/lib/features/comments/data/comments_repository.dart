import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/comment_model.dart';
import 'comments_remote_data_source.dart';

final commentsRepositoryProvider = Provider<CommentsRepository>((ref) {
  return CommentsRepository(ref.watch(commentsRemoteDataSourceProvider));
});

class CommentsRepository {
  CommentsRepository(this._remote);

  final CommentsRemoteDataSource _remote;

  Future<PaginatedCommentsResult> listComments(
    String postId, {
    int page = 1,
    int limit = 20,
  }) =>
      _remote.listComments(postId, page: page, limit: limit);

  Future<CommentModel> createComment(String postId, String content) =>
      _remote.createComment(postId, content);

  Future<CommentModel> replyToComment(String commentId, String content) =>
      _remote.replyToComment(commentId, content);

  Future<CommentModel> updateComment(String commentId, String content) =>
      _remote.updateComment(commentId, content);

  Future<void> deleteComment(String commentId) =>
      _remote.deleteComment(commentId);
}

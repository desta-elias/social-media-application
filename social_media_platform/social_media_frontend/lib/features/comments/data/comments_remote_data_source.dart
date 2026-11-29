import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import '../domain/comment_model.dart';

final commentsRemoteDataSourceProvider =
    Provider<CommentsRemoteDataSource>((ref) {
  return CommentsRemoteDataSource(ref.watch(dioProvider));
});

class CommentsRemoteDataSource {
  CommentsRemoteDataSource(this._dio);

  final Dio _dio;

  Future<PaginatedCommentsResult> listComments(
    String postId, {
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/posts/$postId/comments',
        queryParameters: {'page': page, 'limit': limit},
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      final items = (data?['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(CommentModel.fromJson)
          .toList();
      final meta = (data?['meta'] as Map<String, dynamic>?) ?? const {};
      return PaginatedCommentsResult(
        items: items,
        page: (meta['page'] as num?)?.toInt() ?? page,
        totalPages: (meta['totalPages'] as num?)?.toInt() ?? 1,
        total: (meta['total'] as num?)?.toInt() ?? items.length,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to load comments',
      );
    }
  }

  Future<CommentModel> createComment(String postId, String content) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/posts/$postId/comments',
        data: {'content': content.trim()},
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid comment response');
      }
      return CommentModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to create comment',
      );
    }
  }

  Future<CommentModel> replyToComment(String commentId, String content) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/comments/$commentId/replies',
        data: {'content': content.trim()},
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid reply response');
      }
      return CommentModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e, fallback: 'Failed to post reply');
    }
  }

  Future<CommentModel> updateComment(String commentId, String content) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/comments/$commentId',
        data: {'content': content.trim()},
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid comment update response');
      }
      return CommentModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to update comment',
      );
    }
  }

  Future<void> deleteComment(String commentId) async {
    try {
      await _dio.delete<Map<String, dynamic>>('/comments/$commentId');
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to delete comment',
      );
    }
  }
}

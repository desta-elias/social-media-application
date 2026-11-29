import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import '../domain/post_model.dart';

final postsRemoteDataSourceProvider = Provider<PostsRemoteDataSource>((ref) {
  return PostsRemoteDataSource(ref.watch(dioProvider));
});

class PostsRemoteDataSource {
  PostsRemoteDataSource(this._dio);

  final Dio _dio;

  Future<PostModel> createPost(CreatePostRequest request) async {
    try {
      final response = await _dio.post<Map<String, dynamic>>(
        '/posts',
        data: request.toJson(),
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid post response');
      }
      return PostModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e, fallback: 'Failed to create post');
    }
  }

  Future<PostModel> getPostById(String postId) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/posts/$postId');
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid post response');
      }
      return PostModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e, fallback: 'Failed to load post');
    }
  }

  Future<PostModel> updatePost(String postId, UpdatePostRequest request) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/posts/$postId',
        data: request.toJson(),
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid post update response');
      }
      return PostModel.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e, fallback: 'Failed to update post');
    }
  }

  Future<void> deletePost(String postId) async {
    try {
      await _dio.delete<Map<String, dynamic>>('/posts/$postId');
    } on DioException catch (e) {
      throw ApiException.fromDioException(e, fallback: 'Failed to delete post');
    }
  }

  Future<PaginatedPostsResult> listUserPosts(
    String userId, {
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/users/$userId/posts',
        queryParameters: {'page': page, 'limit': limit},
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      final items = (data?['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(PostModel.fromJson)
          .toList();
      final meta = (data?['meta'] as Map<String, dynamic>?) ?? const {};
      return PaginatedPostsResult(
        items: items,
        page: (meta['page'] as num?)?.toInt() ?? page,
        totalPages: (meta['totalPages'] as num?)?.toInt() ?? 1,
        total: (meta['total'] as num?)?.toInt() ?? items.length,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to load user posts',
      );
    }
  }

  Future<LikeToggleResult> likePost(String postId) async {
    try {
      final response =
          await _dio.post<Map<String, dynamic>>('/posts/$postId/like');
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid like response');
      }
      return LikeToggleResult.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e, fallback: 'Failed to like post');
    }
  }

  Future<LikeToggleResult> unlikePost(String postId) async {
    try {
      final response =
          await _dio.delete<Map<String, dynamic>>('/posts/$postId/like');
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid unlike response');
      }
      return LikeToggleResult.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e, fallback: 'Failed to unlike post');
    }
  }

  Future<List<PostLikeUserModel>> listLikes(
    String postId, {
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/posts/$postId/likes',
        queryParameters: {'page': page, 'limit': limit},
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      final items = data?['items'] as List<dynamic>? ?? const [];
      return items
          .whereType<Map<String, dynamic>>()
          .map(PostLikeUserModel.fromJson)
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(e, fallback: 'Failed to load likes');
    }
  }

  Future<bool> bookmarkPost(String postId) async {
    try {
      final response =
          await _dio.post<Map<String, dynamic>>('/posts/$postId/bookmark');
      final data = response.data?['data'] as Map<String, dynamic>?;
      return data?['isBookmarkedByMe'] as bool? ?? true;
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to bookmark post',
      );
    }
  }

  Future<bool> removeBookmark(String postId) async {
    try {
      final response =
          await _dio.delete<Map<String, dynamic>>('/posts/$postId/bookmark');
      final data = response.data?['data'] as Map<String, dynamic>?;
      return data?['isBookmarkedByMe'] as bool? ?? false;
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to remove bookmark',
      );
    }
  }
}

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import '../domain/follow_model.dart';

final followsRemoteDataSourceProvider =
    Provider<FollowsRemoteDataSource>((ref) {
  return FollowsRemoteDataSource(ref.watch(dioProvider));
});

class FollowsRemoteDataSource {
  FollowsRemoteDataSource(this._dio);

  final Dio _dio;

  Future<FollowActionResult> followUser(String userId) async {
    try {
      final response =
          await _dio.post<Map<String, dynamic>>('/users/$userId/follow');
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid follow response');
      }
      return FollowActionResult.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e, fallback: 'Failed to follow user');
    }
  }

  Future<FollowActionResult> unfollowUser(String userId) async {
    try {
      final response =
          await _dio.delete<Map<String, dynamic>>('/users/$userId/follow');
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid unfollow response');
      }
      return FollowActionResult.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to unfollow user',
      );
    }
  }

  Future<List<FollowRequestItem>> listIncomingRequests({
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/users/me/follow-requests',
        queryParameters: {'page': page, 'limit': limit},
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      final items = data?['items'] as List<dynamic>? ?? const [];
      return items
          .whereType<Map<String, dynamic>>()
          .map(FollowRequestItem.fromJson)
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to load follow requests',
      );
    }
  }

  Future<void> acceptFollowRequest(String requestId) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/users/me/follow-requests/$requestId/accept',
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to accept follow request',
      );
    }
  }

  Future<void> rejectFollowRequest(String requestId) async {
    try {
      await _dio.post<Map<String, dynamic>>(
        '/users/me/follow-requests/$requestId/reject',
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to reject follow request',
      );
    }
  }

  Future<List<FollowUserListItem>> listFollowers(
    String userId, {
    int page = 1,
    int limit = 30,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/users/$userId/followers',
        queryParameters: {'page': page, 'limit': limit},
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      final items = data?['items'] as List<dynamic>? ?? const [];
      return items
          .whereType<Map<String, dynamic>>()
          .map(FollowUserListItem.fromJson)
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to load followers',
      );
    }
  }

  Future<List<FollowUserListItem>> listFollowing(
    String userId, {
    int page = 1,
    int limit = 30,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/users/$userId/following',
        queryParameters: {'page': page, 'limit': limit},
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      final items = data?['items'] as List<dynamic>? ?? const [];
      return items
          .whereType<Map<String, dynamic>>()
          .map(FollowUserListItem.fromJson)
          .toList();
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to load following list',
      );
    }
  }
}

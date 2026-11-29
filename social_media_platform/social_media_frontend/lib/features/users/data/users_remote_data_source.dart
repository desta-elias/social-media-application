import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import '../domain/user_model.dart';

final usersRemoteDataSourceProvider = Provider<UsersRemoteDataSource>((ref) {
  return UsersRemoteDataSource(ref.watch(dioProvider));
});

class UsersRemoteDataSource {
  UsersRemoteDataSource(this._dio);

  final Dio _dio;

  Future<UserModel> getMe() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/users/me');
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid user response');
      }
      return UserModel.fromJson(data);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<UserModel> getUserById(String id) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/users/$id');
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid user response');
      }
      return UserModel.fromJson(data);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<List<UserModel>> searchUsers(String query, {int page = 1, int limit = 20}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/users/search',
        queryParameters: {'q': query, 'page': page, 'limit': limit},
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      final items = data?['items'] as List<dynamic>? ?? const [];
      return items
          .whereType<Map<String, dynamic>>()
          .map(UserModel.fromJson)
          .toList();
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  ApiException _toApiException(DioException e) {
    final payload = e.response?.data;
    final message = payload is Map<String, dynamic>
        ? (payload['message'] is List
            ? (payload['message'] as List).join(', ')
            : payload['message']?.toString())
        : null;
    return ApiException(
      message: message ?? e.message ?? 'User request failed',
      statusCode: e.response?.statusCode,
    );
  }
}

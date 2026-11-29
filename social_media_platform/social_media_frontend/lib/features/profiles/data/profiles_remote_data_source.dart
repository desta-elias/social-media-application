import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import '../domain/profile_model.dart';

final profilesRemoteDataSourceProvider =
    Provider<ProfilesRemoteDataSource>((ref) {
  return ProfilesRemoteDataSource(ref.watch(dioProvider));
});

class ProfilesRemoteDataSource {
  ProfilesRemoteDataSource(this._dio);

  final Dio _dio;

  Future<ProfileViewModel> getMyProfile() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/profiles/me');
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid profile response');
      }
      return ProfileViewModel.fromJson(data);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<ProfileViewModel> getProfileByUsername(String username) async {
    try {
      final response =
          await _dio.get<Map<String, dynamic>>('/profiles/$username');
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid profile response');
      }
      return ProfileViewModel.fromJson(data);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<ProfileViewModel> updateMyProfile(
      UpdateProfileRequest request) async {
    try {
      final response = await _dio.patch<Map<String, dynamic>>(
        '/profiles/me',
        data: request.toJson(),
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid profile update response');
      }
      return ProfileViewModel.fromJson(data);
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
      message: message ?? e.message ?? 'Profile request failed',
      statusCode: e.response?.statusCode,
    );
  }
}

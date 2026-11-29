import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../users/domain/user_model.dart';
import '../domain/auth_models.dart';

final authRemoteDataSourceProvider = Provider<AuthRemoteDataSource>((ref) {
  return AuthRemoteDataSource(
    publicDio: ref.watch(rawDioProvider),
    authenticatedDioProvider: () => ref.read(dioProvider),
  );
});

class AuthRemoteDataSource {
  AuthRemoteDataSource({
    required Dio publicDio,
    required Dio Function() authenticatedDioProvider,
  })  : _publicDio = publicDio,
        _authenticatedDioProvider = authenticatedDioProvider;

  final Dio _publicDio;
  final Dio Function() _authenticatedDioProvider;

  Future<AuthSession> register(RegisterRequest request) async {
    try {
      final response = await _publicDio.post<Map<String, dynamic>>(
        '/auth/register',
        data: request.toJson(),
      );
      return _parseSession(response.data);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<AuthSession> login(LoginRequest request) async {
    try {
      final response = await _publicDio.post<Map<String, dynamic>>(
        '/auth/login',
        data: request.toJson(),
      );
      return _parseSession(response.data);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<AuthSession> refresh(String refreshToken) async {
    try {
      final response = await _publicDio.post<Map<String, dynamic>>(
        '/auth/refresh',
        data: {'refreshToken': refreshToken},
      );
      return _parseSession(response.data);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<UserModel> getMe() async {
    try {
      final response = await _authenticatedDioProvider()
          .get<Map<String, dynamic>>('/auth/me');
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid auth user response');
      }
      return UserModel.fromJson(data);
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<void> logout({String? refreshToken}) async {
    try {
      await _authenticatedDioProvider().post<Map<String, dynamic>>(
        '/auth/logout',
        data: {
          if (refreshToken != null) 'refreshToken': refreshToken,
        },
      );
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  Future<void> logoutAll() async {
    try {
      await _authenticatedDioProvider()
          .post<Map<String, dynamic>>('/auth/logout-all');
    } on DioException catch (e) {
      throw _toApiException(e);
    }
  }

  AuthSession _parseSession(Map<String, dynamic>? body) {
    final data = body?['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw const ApiException(message: 'Invalid authentication response');
    }
    return AuthSession.fromJson(data);
  }

  ApiException _toApiException(DioException e) {
    final payload = e.response?.data;
    final message = payload is Map<String, dynamic>
        ? (payload['message'] is List
            ? (payload['message'] as List).join(', ')
            : payload['message']?.toString())
        : null;
    return ApiException(
      message: message ?? e.message ?? 'Authentication request failed',
      statusCode: e.response?.statusCode,
    );
  }
}

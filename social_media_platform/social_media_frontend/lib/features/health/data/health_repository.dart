import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import '../domain/health_status.dart';

final healthRepositoryProvider = Provider<HealthRepository>((ref) {
  return HealthRepository(ref.watch(dioProvider));
});

class HealthRepository {
  HealthRepository(this._dio);

  final Dio _dio;

  Future<HealthStatus> checkHealth() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>('/health');
      final data = response.data;
      if (data == null) {
        throw const ApiException(message: 'Empty response from health endpoint');
      }
      return HealthStatus.fromJson(data);
    } on DioException catch (e) {
      throw ApiException(
        message: e.message ?? 'Unable to connect to backend server',
        statusCode: e.response?.statusCode,
      );
    }
  }
}

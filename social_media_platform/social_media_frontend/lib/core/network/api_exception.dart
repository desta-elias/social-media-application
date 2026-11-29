import 'package:dio/dio.dart';

class ApiException implements Exception {
  const ApiException({
    required this.message,
    this.statusCode,
  });

  final String message;
  final int? statusCode;

  factory ApiException.fromDioException(
    DioException e, {
    String fallback = 'Request failed',
  }) {
    final payload = e.response?.data;
    String? message;
    if (payload is Map<String, dynamic>) {
      final raw = payload['message'];
      if (raw is List) {
        message = raw.map((item) => item.toString()).join(', ');
      } else if (raw != null) {
        message = raw.toString();
      }
    }
    return ApiException(
      message: (message != null && message.trim().isNotEmpty)
          ? message
          : (e.message ?? fallback),
      statusCode: e.response?.statusCode,
    );
  }

  @override
  String toString() => 'ApiException($statusCode): $message';
}

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import '../domain/feed_response.dart';

final feedRemoteDataSourceProvider = Provider<FeedRemoteDataSource>((ref) {
  return FeedRemoteDataSource(ref.watch(dioProvider));
});

class FeedRemoteDataSource {
  FeedRemoteDataSource(this._dio);

  final Dio _dio;

  Future<FeedResponse> getFeed({String? cursor, int limit = 15}) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/feed',
        queryParameters: {
          'limit': limit,
          if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
        },
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      if (data == null) {
        throw const ApiException(message: 'Invalid feed response');
      }
      return FeedResponse.fromJson(data);
    } on DioException catch (e) {
      throw ApiException.fromDioException(e, fallback: 'Failed to load feed');
    }
  }
}

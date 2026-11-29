import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import '../../posts/domain/post_model.dart';

final bookmarksRemoteDataSourceProvider =
    Provider<BookmarksRemoteDataSource>((ref) {
  return BookmarksRemoteDataSource(ref.watch(dioProvider));
});

class BookmarksRemoteDataSource {
  BookmarksRemoteDataSource(this._dio);

  final Dio _dio;

  Future<PaginatedPostsResult> listMyBookmarks({
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/users/me/bookmarks',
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
        fallback: 'Failed to load saved bookmarks',
      );
    }
  }
}

final bookmarksRepositoryProvider = Provider<BookmarksRepository>((ref) {
  return BookmarksRepository(ref.watch(bookmarksRemoteDataSourceProvider));
});

class BookmarksRepository {
  BookmarksRepository(this._remote);

  final BookmarksRemoteDataSource _remote;

  Future<PaginatedPostsResult> listMyBookmarks({
    int page = 1,
    int limit = 20,
  }) =>
      _remote.listMyBookmarks(page: page, limit: limit);
}

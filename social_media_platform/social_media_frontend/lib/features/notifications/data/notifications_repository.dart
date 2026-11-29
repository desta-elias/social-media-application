import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../../core/network/dio_client.dart';
import '../domain/notification_model.dart';

final notificationsRemoteDataSourceProvider =
    Provider<NotificationsRemoteDataSource>((ref) {
  return NotificationsRemoteDataSource(ref.watch(dioProvider));
});

class NotificationsRemoteDataSource {
  NotificationsRemoteDataSource(this._dio);

  final Dio _dio;

  Future<PaginatedNotificationsResult> listNotifications({
    int page = 1,
    int limit = 20,
  }) async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/notifications',
        queryParameters: {'page': page, 'limit': limit},
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      final items = (data?['items'] as List<dynamic>? ?? const [])
          .whereType<Map<String, dynamic>>()
          .map(NotificationModel.fromJson)
          .toList();
      final meta = (data?['meta'] as Map<String, dynamic>?) ?? const {};
      return PaginatedNotificationsResult(
        items: items,
        page: (meta['page'] as num?)?.toInt() ?? page,
        totalPages: (meta['totalPages'] as num?)?.toInt() ?? 1,
        total: (meta['total'] as num?)?.toInt() ?? items.length,
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to load notifications',
      );
    }
  }

  Future<int> getUnreadCount() async {
    try {
      final response = await _dio.get<Map<String, dynamic>>(
        '/notifications/unread-count',
      );
      final data = response.data?['data'] as Map<String, dynamic>?;
      return (data?['unreadCount'] as num?)?.toInt() ?? 0;
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to fetch unread count',
      );
    }
  }

  Future<void> markAsRead(String notificationId) async {
    try {
      await _dio.patch<Map<String, dynamic>>(
        '/notifications/$notificationId/read',
      );
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to mark notification as read',
      );
    }
  }

  Future<void> markAllAsRead() async {
    try {
      await _dio.patch<Map<String, dynamic>>('/notifications/read-all');
    } on DioException catch (e) {
      throw ApiException.fromDioException(
        e,
        fallback: 'Failed to mark all notifications as read',
      );
    }
  }
}

final notificationsRepositoryProvider = Provider<NotificationsRepository>((ref) {
  return NotificationsRepository(
    ref.watch(notificationsRemoteDataSourceProvider),
  );
});

class NotificationsRepository {
  NotificationsRepository(this._remote);

  final NotificationsRemoteDataSource _remote;

  Future<PaginatedNotificationsResult> listNotifications({
    int page = 1,
    int limit = 20,
  }) =>
      _remote.listNotifications(page: page, limit: limit);

  Future<int> getUnreadCount() => _remote.getUnreadCount();

  Future<void> markAsRead(String notificationId) =>
      _remote.markAsRead(notificationId);

  Future<void> markAllAsRead() => _remote.markAllAsRead();
}

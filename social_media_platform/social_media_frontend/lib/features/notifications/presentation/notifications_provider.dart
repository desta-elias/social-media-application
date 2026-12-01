import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../authentication/presentation/auth_provider.dart';
import '../data/notifications_repository.dart';
import '../domain/notification_model.dart';

class NotificationsState {
  const NotificationsState({
    this.items = const [],
    this.unreadCount = 0,
    this.page = 1,
    this.totalPages = 1,
    this.isLoading = false,
    this.errorMessage,
  });

  final List<NotificationModel> items;
  final int unreadCount;
  final int page;
  final int totalPages;
  final bool isLoading;
  final String? errorMessage;

  bool get hasMore => page < totalPages;

  NotificationsState copyWith({
    List<NotificationModel>? items,
    int? unreadCount,
    int? page,
    int? totalPages,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) {
    return NotificationsState(
      items: items ?? this.items,
      unreadCount: unreadCount ?? this.unreadCount,
      page: page ?? this.page,
      totalPages: totalPages ?? this.totalPages,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
    );
  }
}

final notificationsProvider =
    StateNotifierProvider<NotificationsNotifier, NotificationsState>((ref) {
  ref.watch(authStateProvider.select((s) => s.user?.id));
  return NotificationsNotifier(ref.watch(notificationsRepositoryProvider))
    ..load();
});

final unreadNotificationsCountProvider = Provider<int>((ref) {
  return ref.watch(notificationsProvider).unreadCount;
});

class NotificationsNotifier extends StateNotifier<NotificationsState> {
  NotificationsNotifier(this._repo) : super(const NotificationsState());

  final NotificationsRepository _repo;
  bool _hasCompletedInitialLoad = false;

  Future<void> load({int page = 1}) async {
    state = state.copyWith(isLoading: true, clearError: true);
    try {
      final results = await Future.wait([
        _repo.listNotifications(page: page),
        _repo.getUnreadCount(),
      ]);
      final list = results[0] as PaginatedNotificationsResult;
      final unread = results[1] as int;
      _hasCompletedInitialLoad = true;
      state = state.copyWith(
        items: page == 1 ? list.items : [...state.items, ...list.items],
        unreadCount: unread,
        page: list.page,
        totalPages: list.totalPages,
        isLoading: false,
      );
    } on ApiException catch (e) {
      _hasCompletedInitialLoad = true;
      state = state.copyWith(isLoading: false, errorMessage: e.message);
    } catch (_) {
      _hasCompletedInitialLoad = true;
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Failed to load notifications',
      );
    }
  }

  Future<void> refreshIfLoaded() async {
    if (!_hasCompletedInitialLoad || state.isLoading) return;
    await load();
  }

  Future<void> refreshUnreadCount() async {
    try {
      final unread = await _repo.getUnreadCount();
      state = state.copyWith(unreadCount: unread);
    } catch (_) {
      // Non-critical background refresh
    }
  }

  Future<void> markAsRead(String notificationId) async {
    final idx = state.items.indexWhere((n) => n.id == notificationId);
    if (idx == -1) return;
    final target = state.items[idx];
    if (target.isRead) return;

    final updated = [...state.items];
    updated[idx] = target.copyWith(isRead: true);
    state = state.copyWith(
      items: updated,
      unreadCount: (state.unreadCount - 1).clamp(0, 1 << 30),
    );

    try {
      await _repo.markAsRead(notificationId);
    } catch (_) {
      // Revert if server call failed
      final revert = [...state.items];
      revert[idx] = target;
      state = state.copyWith(
        items: revert,
        unreadCount: state.unreadCount + 1,
      );
    }
  }

  Future<void> markAllAsRead() async {
    final prevItems = state.items;
    final prevUnread = state.unreadCount;
    state = state.copyWith(
      items: state.items.map((n) => n.copyWith(isRead: true)).toList(),
      unreadCount: 0,
    );

    try {
      await _repo.markAllAsRead();
    } catch (_) {
      state = state.copyWith(items: prevItems, unreadCount: prevUnread);
    }
  }
}

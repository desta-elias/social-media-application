import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../authentication/presentation/auth_provider.dart';
import '../../feed/presentation/feed_provider.dart';
import '../../notifications/presentation/notifications_provider.dart';
import '../../profiles/presentation/profile_provider.dart';
import '../data/follows_repository.dart';
import '../domain/follow_model.dart';

final followRequestsProvider = StateNotifierProvider<FollowRequestsNotifier,
    AsyncValue<List<FollowRequestItem>>>((ref) {
  ref.watch(authStateProvider.select((s) => s.user?.id));
  return FollowRequestsNotifier(
    ref.watch(followsRepositoryProvider),
    ref,
  )..load();
});

class FollowRequestsNotifier
    extends StateNotifier<AsyncValue<List<FollowRequestItem>>> {
  FollowRequestsNotifier(this._repo, [this._ref])
      : super(const AsyncValue.loading());

  final FollowsRepository _repo;
  final Ref? _ref;
  bool _hasCompletedInitialLoad = false;

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final items = await _repo.listIncomingRequests();
      _hasCompletedInitialLoad = true;
      state = AsyncValue.data(items);
    } catch (e, st) {
      _hasCompletedInitialLoad = true;
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> refreshIfLoaded() async {
    if (!_hasCompletedInitialLoad || state.isLoading) return;
    try {
      final items = await _repo.listIncomingRequests();
      state = AsyncValue.data(items);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> accept(String requestId) async {
    final current = state.valueOrNull ?? const [];
    final target = current.where((item) => item.id == requestId).firstOrNull;
    await _repo.acceptFollowRequest(requestId);
    state = AsyncValue.data(
      current.where((item) => item.id != requestId).toList(),
    );
    _invalidateAfterAction(target?.follower.username);
  }

  Future<void> reject(String requestId) async {
    final current = state.valueOrNull ?? const [];
    final target = current.where((item) => item.id == requestId).firstOrNull;
    await _repo.rejectFollowRequest(requestId);
    state = AsyncValue.data(
      current.where((item) => item.id != requestId).toList(),
    );
    _invalidateAfterAction(target?.follower.username);
  }

  void _invalidateAfterAction(String? actorUsername) {
    final ref = _ref;
    if (ref == null) return;
    ref.invalidate(myProfileProvider);
    ref.invalidate(notificationsProvider);
    ref.invalidate(feedProvider);
    ref.invalidate(followersListProvider);
    ref.invalidate(followingListProvider);
    if (actorUsername != null && actorUsername.isNotEmpty) {
      ref.invalidate(profileByUsernameProvider(actorUsername));
    }
  }
}

final followersListProvider =
    FutureProvider.family<List<FollowUserListItem>, String>((ref, userId) {
  ref.watch(authStateProvider.select((s) => s.user?.id));
  return ref.watch(followsRepositoryProvider).listFollowers(userId);
});

final followingListProvider =
    FutureProvider.family<List<FollowUserListItem>, String>((ref, userId) {
  ref.watch(authStateProvider.select((s) => s.user?.id));
  return ref.watch(followsRepositoryProvider).listFollowing(userId);
});

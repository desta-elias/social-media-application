import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/follows_repository.dart';
import '../domain/follow_model.dart';

final followRequestsProvider = StateNotifierProvider<FollowRequestsNotifier,
    AsyncValue<List<FollowRequestItem>>>((ref) {
  return FollowRequestsNotifier(ref.watch(followsRepositoryProvider))..load();
});

class FollowRequestsNotifier
    extends StateNotifier<AsyncValue<List<FollowRequestItem>>> {
  FollowRequestsNotifier(this._repo) : super(const AsyncValue.loading());

  final FollowsRepository _repo;

  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final items = await _repo.listIncomingRequests();
      state = AsyncValue.data(items);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  Future<void> accept(String requestId) async {
    await _repo.acceptFollowRequest(requestId);
    final current = state.valueOrNull ?? const [];
    state = AsyncValue.data(
      current.where((item) => item.id != requestId).toList(),
    );
  }

  Future<void> reject(String requestId) async {
    await _repo.rejectFollowRequest(requestId);
    final current = state.valueOrNull ?? const [];
    state = AsyncValue.data(
      current.where((item) => item.id != requestId).toList(),
    );
  }
}

final followersListProvider =
    FutureProvider.family<List<FollowUserListItem>, String>((ref, userId) {
  return ref.watch(followsRepositoryProvider).listFollowers(userId);
});

final followingListProvider =
    FutureProvider.family<List<FollowUserListItem>, String>((ref, userId) {
  return ref.watch(followsRepositoryProvider).listFollowing(userId);
});

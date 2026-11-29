import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/follow_model.dart';
import 'follows_remote_data_source.dart';

final followsRepositoryProvider = Provider<FollowsRepository>((ref) {
  return FollowsRepository(ref.watch(followsRemoteDataSourceProvider));
});

class FollowsRepository {
  FollowsRepository(this._remote);

  final FollowsRemoteDataSource _remote;

  Future<FollowActionResult> followUser(String userId) =>
      _remote.followUser(userId);

  Future<FollowActionResult> unfollowUser(String userId) =>
      _remote.unfollowUser(userId);

  Future<List<FollowRequestItem>> listIncomingRequests({
    int page = 1,
    int limit = 20,
  }) =>
      _remote.listIncomingRequests(page: page, limit: limit);

  Future<void> acceptFollowRequest(String requestId) =>
      _remote.acceptFollowRequest(requestId);

  Future<void> rejectFollowRequest(String requestId) =>
      _remote.rejectFollowRequest(requestId);

  Future<List<FollowUserListItem>> listFollowers(
    String userId, {
    int page = 1,
    int limit = 30,
  }) =>
      _remote.listFollowers(userId, page: page, limit: limit);

  Future<List<FollowUserListItem>> listFollowing(
    String userId, {
    int page = 1,
    int limit = 30,
  }) =>
      _remote.listFollowing(userId, page: page, limit: limit);
}

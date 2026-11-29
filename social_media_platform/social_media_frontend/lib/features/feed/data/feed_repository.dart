import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/feed_response.dart';
import 'feed_remote_data_source.dart';

final feedRepositoryProvider = Provider<FeedRepository>((ref) {
  return FeedRepository(ref.watch(feedRemoteDataSourceProvider));
});

class FeedRepository {
  FeedRepository(this._remote);

  final FeedRemoteDataSource _remote;

  Future<FeedResponse> getFeed({String? cursor, int limit = 15}) =>
      _remote.getFeed(cursor: cursor, limit: limit);
}

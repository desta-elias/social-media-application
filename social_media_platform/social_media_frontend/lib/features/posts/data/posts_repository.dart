import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/post_model.dart';
import 'posts_remote_data_source.dart';

final postsRepositoryProvider = Provider<PostsRepository>((ref) {
  return PostsRepository(ref.watch(postsRemoteDataSourceProvider));
});

class PostsRepository {
  PostsRepository(this._remote);

  final PostsRemoteDataSource _remote;

  Future<PostModel> createPost(CreatePostRequest request) =>
      _remote.createPost(request);

  Future<PostModel> getPostById(String postId) => _remote.getPostById(postId);

  Future<PostModel> updatePost(String postId, UpdatePostRequest request) =>
      _remote.updatePost(postId, request);

  Future<void> deletePost(String postId) => _remote.deletePost(postId);

  Future<PaginatedPostsResult> listUserPosts(
    String userId, {
    int page = 1,
    int limit = 20,
  }) =>
      _remote.listUserPosts(userId, page: page, limit: limit);

  Future<LikeToggleResult> likePost(String postId) => _remote.likePost(postId);

  Future<LikeToggleResult> unlikePost(String postId) =>
      _remote.unlikePost(postId);

  Future<List<PostLikeUserModel>> listLikes(
    String postId, {
    int page = 1,
    int limit = 20,
  }) =>
      _remote.listLikes(postId, page: page, limit: limit);

  Future<bool> bookmarkPost(String postId) => _remote.bookmarkPost(postId);

  Future<bool> removeBookmark(String postId) => _remote.removeBookmark(postId);
}

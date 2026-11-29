import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/user_model.dart';
import 'users_remote_data_source.dart';

final usersRepositoryProvider = Provider<UsersRepository>((ref) {
  return UsersRepository(ref.watch(usersRemoteDataSourceProvider));
});

class UsersRepository {
  UsersRepository(this._remote);

  final UsersRemoteDataSource _remote;

  Future<UserModel> getMe() => _remote.getMe();

  Future<UserModel> getUserById(String id) => _remote.getUserById(id);

  Future<List<UserModel>> searchUsers(String query, {int page = 1, int limit = 20}) {
    return _remote.searchUsers(query, page: page, limit: limit);
  }
}

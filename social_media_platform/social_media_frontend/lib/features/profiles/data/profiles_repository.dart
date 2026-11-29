import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../domain/profile_model.dart';
import 'profiles_remote_data_source.dart';

final profilesRepositoryProvider = Provider<ProfilesRepository>((ref) {
  return ProfilesRepository(ref.watch(profilesRemoteDataSourceProvider));
});

class ProfilesRepository {
  ProfilesRepository(this._remote);

  final ProfilesRemoteDataSource _remote;

  Future<ProfileViewModel> getMyProfile() => _remote.getMyProfile();

  Future<ProfileViewModel> getProfileByUsername(String username) =>
      _remote.getProfileByUsername(username);

  Future<ProfileViewModel> updateMyProfile(UpdateProfileRequest request) =>
      _remote.updateMyProfile(request);
}

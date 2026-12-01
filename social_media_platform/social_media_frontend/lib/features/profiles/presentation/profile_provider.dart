import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../authentication/presentation/auth_provider.dart';
import '../../users/domain/user_model.dart';
import '../data/profiles_repository.dart';
import '../domain/profile_model.dart';

final myProfileProvider = FutureProvider<ProfileViewModel>((ref) async {
  ref.watch(authStateProvider.select((s) => s.user?.id));
  return ref.watch(profilesRepositoryProvider).getMyProfile();
});

final profileByUsernameProvider =
    FutureProvider.family<ProfileViewModel, String>((ref, username) async {
  ref.watch(authStateProvider.select((s) => s.user?.id));
  return ref.watch(profilesRepositoryProvider).getProfileByUsername(username);
});

final editProfileControllerProvider =
    StateNotifierProvider<EditProfileController, AsyncValue<ProfileViewModel?>>(
  (ref) => EditProfileController(ref),
);

class EditProfileController
    extends StateNotifier<AsyncValue<ProfileViewModel?>> {
  EditProfileController(this._ref) : super(const AsyncValue.data(null));

  final Ref _ref;

  Future<bool> updateProfile(UpdateProfileRequest request) async {
    state = const AsyncValue.loading();
    try {
      final updated =
          await _ref.read(profilesRepositoryProvider).updateMyProfile(request);

      final currentUser = _ref.read(authStateProvider).user;
      if (currentUser != null) {
        _ref.read(authStateProvider.notifier).updateCurrentUser(
              UserModel(
                id: currentUser.id,
                username: currentUser.username,
                email: currentUser.email,
                isActive: currentUser.isActive,
                emailVerified: currentUser.emailVerified,
                createdAt: currentUser.createdAt,
                updatedAt: currentUser.updatedAt,
                profile: updated.profile,
              ),
            );
      }

      _ref.invalidate(myProfileProvider);
      _ref.invalidate(profileByUsernameProvider(updated.username));
      state = AsyncValue.data(updated);
      return true;
    } on ApiException catch (e, st) {
      state = AsyncValue.error(e.message, st);
      return false;
    } catch (e, st) {
      state = AsyncValue.error('Failed to update profile', st);
      return false;
    }
  }
}

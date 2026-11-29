import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/storage/token_storage_service.dart';
import '../../users/domain/user_model.dart';
import '../domain/auth_models.dart';
import 'auth_remote_data_source.dart';

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepository(
    remote: ref.watch(authRemoteDataSourceProvider),
    tokenStorage: ref.watch(tokenStorageServiceProvider),
  );
});

class AuthRepository {
  AuthRepository({
    required AuthRemoteDataSource remote,
    required TokenStorageService tokenStorage,
  })  : _remote = remote,
        _tokenStorage = tokenStorage;

  final AuthRemoteDataSource _remote;
  final TokenStorageService _tokenStorage;

  Future<UserModel> register(RegisterRequest request) async {
    final session = await _remote.register(request);
    await _tokenStorage.saveTokens(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
      rememberSession: true,
    );
    return session.user;
  }

  Future<UserModel> login(
    LoginRequest request, {
    bool rememberSession = true,
  }) async {
    final session = await _remote.login(request);
    await _tokenStorage.saveTokens(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
      rememberSession: rememberSession,
    );
    return session.user;
  }

  Future<UserModel?> restoreSession() async {
    final shouldRestore = await _tokenStorage.shouldRestoreSession();
    if (!shouldRestore) {
      await _tokenStorage.clearTokens();
      return null;
    }

    final tokens = await _tokenStorage.readTokens();
    if (tokens == null) {
      return null;
    }

    try {
      return await _remote.getMe();
    } catch (_) {
      await _tokenStorage.clearTokens();
      return null;
    }
  }

  Future<void> logout() async {
    final refreshToken = await _tokenStorage.getRefreshToken();
    try {
      if (refreshToken != null) {
        await _remote.logout(refreshToken: refreshToken);
      }
    } finally {
      await _tokenStorage.clearTokens();
    }
  }

  Future<void> logoutAll() async {
    try {
      await _remote.logoutAll();
    } finally {
      await _tokenStorage.clearTokens();
    }
  }
}

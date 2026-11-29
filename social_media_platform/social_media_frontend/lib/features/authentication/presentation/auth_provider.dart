import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/network/api_exception.dart';
import '../../users/domain/user_model.dart';
import '../data/auth_repository.dart';
import '../domain/auth_models.dart';

final authStateProvider =
    StateNotifierProvider<AuthNotifier, AuthState>((ref) {
  final notifier = AuthNotifier(ref.watch(authRepositoryProvider));
  notifier.restoreSession();
  return notifier;
});

class AuthNotifier extends StateNotifier<AuthState> {
  AuthNotifier(this._repository) : super(const AuthState.initial());

  final AuthRepository _repository;

  Future<void> restoreSession() async {
    try {
      final user = await _repository.restoreSession();
      if (user != null) {
        state = AuthState.authenticated(user);
      } else {
        state = const AuthState.unauthenticated();
      }
    } catch (_) {
      state = const AuthState.unauthenticated();
    }
  }

  Future<bool> register(RegisterRequest request) async {
    state = const AuthState.loading();
    try {
      final user = await _repository.register(request);
      state = AuthState.authenticated(user);
      return true;
    } on ApiException catch (e) {
      state = AuthState.error(e.message);
      return false;
    } catch (_) {
      state = const AuthState.error('Unable to complete registration');
      return false;
    }
  }

  Future<bool> login(
    LoginRequest request, {
    bool rememberSession = true,
  }) async {
    state = const AuthState.loading();
    try {
      final user = await _repository.login(
        request,
        rememberSession: rememberSession,
      );
      state = AuthState.authenticated(user);
      return true;
    } on ApiException catch (e) {
      state = AuthState.error(e.message);
      return false;
    } catch (_) {
      state = const AuthState.error('Unable to sign in');
      return false;
    }
  }

  Future<void> logout() async {
    state = AuthState.loading(user: state.user);
    try {
      await _repository.logout();
    } finally {
      state = const AuthState.unauthenticated();
    }
  }

  Future<void> logoutAll() async {
    state = AuthState.loading(user: state.user);
    try {
      await _repository.logoutAll();
    } finally {
      state = const AuthState.unauthenticated();
    }
  }

  Future<void> handleSessionExpired() async {
    state = const AuthState.unauthenticated(
      errorMessage: 'Your session expired. Please sign in again.',
    );
  }

  void updateCurrentUser(UserModel updatedUser) {
    if (state.isAuthenticated) {
      state = AuthState.authenticated(updatedUser);
    }
  }

  void clearError() {
    if (state.status == AuthStatus.error) {
      state = const AuthState.unauthenticated();
    }
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/storage/token_storage_service.dart';
import '../../../authentication/domain/auth_models.dart';
import '../../../authentication/presentation/auth_provider.dart';
import '../../data/chat_socket_service.dart';

final chatSocketServiceProvider = Provider<ChatSocketService>((ref) {
  final service = ChatSocketService();
  ref.onDispose(service.dispose);
  return service;
});

/// Keeps the shared Socket.IO connection synchronized with the authenticated
/// user session, reconnecting on login/token changes and disconnecting on logout.
final chatSocketLifecycleProvider = Provider<void>((ref) {
  final socketService = ref.watch(chatSocketServiceProvider);
  final tokenStorage = ref.watch(tokenStorageServiceProvider);

  Future<void> syncSocket(AuthState authState) async {
    if (!authState.isAuthenticated || authState.user == null) {
      socketService.disconnect();
      return;
    }

    final token = await tokenStorage.getAccessToken();
    if (token == null || token.isEmpty) {
      socketService.disconnect();
      return;
    }

    socketService.connect(
      accessToken: token,
      currentUserId: authState.user!.id,
    );
  }

  // Sync initial auth state immediately
  syncSocket(ref.read(authStateProvider));

  ref.listen<AuthState>(authStateProvider, (_, next) {
    syncSocket(next);
  });
});

final chatSocketConnectedProvider = StreamProvider<bool>((ref) {
  ref.watch(chatSocketLifecycleProvider);
  final service = ref.watch(chatSocketServiceProvider);
  return service.connectionStream;
});

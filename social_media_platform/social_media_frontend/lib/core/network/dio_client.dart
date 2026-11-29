import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../features/authentication/presentation/auth_provider.dart';
import '../config/app_config.dart';
import '../storage/token_storage_service.dart';
import 'auth_interceptor.dart';

BaseOptions _defaultDioOptions() {
  return BaseOptions(
    baseUrl: AppConfig.apiBaseUrl,
    connectTimeout: AppConfig.connectTimeout,
    receiveTimeout: AppConfig.receiveTimeout,
    headers: const {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
    },
  );
}

final rawDioProvider = Provider<Dio>((ref) {
  return Dio(_defaultDioOptions());
});

final dioProvider = Provider<Dio>((ref) {
  final dio = Dio(_defaultDioOptions());
  final refreshDio = ref.watch(rawDioProvider);
  final tokenStorage = ref.watch(tokenStorageServiceProvider);

  dio.interceptors.add(
    AuthInterceptor(
      tokenStorage: tokenStorage,
      retryDio: dio,
      refreshExecutor: (refreshToken) async {
        final response = await refreshDio.post<Map<String, dynamic>>(
          '/auth/refresh',
          data: {'refreshToken': refreshToken},
        );
        final data = response.data?['data'] as Map<String, dynamic>?;
        if (data == null) return null;
        final access = data['accessToken']?.toString();
        final refresh = data['refreshToken']?.toString();
        if (access == null || refresh == null) return null;
        return AuthTokens(accessToken: access, refreshToken: refresh);
      },
      onSessionExpired: () async {
        await ref.read(authStateProvider.notifier).handleSessionExpired();
      },
    ),
  );

  return dio;
});

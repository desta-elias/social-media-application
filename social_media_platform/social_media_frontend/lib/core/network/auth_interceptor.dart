import 'dart:async';
import 'package:dio/dio.dart';
import '../storage/token_storage_service.dart';

typedef TokenRefreshExecutor = Future<AuthTokens?> Function(String refreshToken);
typedef SessionExpiredCallback = Future<void> Function();

class AuthInterceptor extends Interceptor {
  AuthInterceptor({
    required TokenStorageService tokenStorage,
    required Dio retryDio,
    required TokenRefreshExecutor refreshExecutor,
    required SessionExpiredCallback onSessionExpired,
  })  : _tokenStorage = tokenStorage,
        _retryDio = retryDio,
        _refreshExecutor = refreshExecutor,
        _onSessionExpired = onSessionExpired;

  final TokenStorageService _tokenStorage;
  final Dio _retryDio;
  final TokenRefreshExecutor _refreshExecutor;
  final SessionExpiredCallback _onSessionExpired;

  Completer<AuthTokens?>? _refreshCompleter;

  static const _publicPaths = {
    '/auth/login',
    '/auth/register',
    '/auth/refresh',
    '/health',
  };

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (_isPublicPath(options.path)) {
      return handler.next(options);
    }

    final accessToken = await _tokenStorage.getAccessToken();
    if (accessToken != null && accessToken.isNotEmpty) {
      options.headers['Authorization'] = 'Bearer $accessToken';
    }
    return handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final statusCode = err.response?.statusCode;
    final requestOptions = err.requestOptions;

    if (statusCode != 401 ||
        _isPublicPath(requestOptions.path) ||
        requestOptions.extra['_retried'] == true) {
      return handler.next(err);
    }

    final newTokens = await _refreshSingleFlight();
    if (newTokens == null) {
      await _tokenStorage.clearTokens();
      await _onSessionExpired();
      return handler.next(err);
    }

    try {
      final clonedOptions = requestOptions.copyWith(
        headers: {
          ...requestOptions.headers,
          'Authorization': 'Bearer ${newTokens.accessToken}',
        },
        extra: {
          ...requestOptions.extra,
          '_retried': true,
        },
      );

      final response = await _retryDio.fetch<dynamic>(clonedOptions);
      return handler.resolve(response);
    } on DioException catch (retryError) {
      return handler.next(retryError);
    }
  }

  Future<AuthTokens?> _refreshSingleFlight() async {
    if (_refreshCompleter != null) {
      return _refreshCompleter!.future;
    }

    final completer = Completer<AuthTokens?>();
    _refreshCompleter = completer;

    try {
      final refreshToken = await _tokenStorage.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) {
        completer.complete(null);
        return null;
      }

      final tokens = await _refreshExecutor(refreshToken);
      if (tokens != null) {
        await _tokenStorage.saveTokens(
          accessToken: tokens.accessToken,
          refreshToken: tokens.refreshToken,
        );
      }
      completer.complete(tokens);
      return tokens;
    } catch (_) {
      completer.complete(null);
      return null;
    } finally {
      _refreshCompleter = null;
    }
  }

  bool _isPublicPath(String path) {
    return _publicPaths.any((publicPath) => path.endsWith(publicPath));
  }
}

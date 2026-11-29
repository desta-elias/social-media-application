import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:social_media_frontend/core/network/api_exception.dart';
import 'package:social_media_frontend/core/network/auth_interceptor.dart';
import 'package:social_media_frontend/core/router/app_router.dart';
import 'package:social_media_frontend/core/router/app_routes.dart';
import 'package:social_media_frontend/core/storage/token_storage_service.dart';
import 'package:social_media_frontend/features/authentication/data/auth_repository.dart';
import 'package:social_media_frontend/features/authentication/domain/auth_models.dart';
import 'package:social_media_frontend/features/authentication/presentation/auth_provider.dart';
import 'package:social_media_frontend/features/users/domain/user_model.dart';

class MockAuthRepository extends Mock implements AuthRepository {}

class MockTokenStorageService extends Mock implements TokenStorageService {}

class MockDio extends Mock implements Dio {}

void main() {
  const sampleUser = UserModel(
    id: '11111111-1111-1111-1111-111111111111',
    username: 'maya_lin',
    email: 'maya@example.com',
  );

  group('AuthNotifier & session restoration', () {
    late MockAuthRepository repository;

    setUp(() {
      repository = MockAuthRepository();
      registerFallbackValue(
        const LoginRequest(identifier: 'maya', password: 'Password123'),
      );
    });

    test('restores authenticated session when stored session is valid',
        () async {
      when(() => repository.restoreSession())
          .thenAnswer((_) async => sampleUser);

      final notifier = AuthNotifier(repository);
      await notifier.restoreSession();

      expect(notifier.state.status, AuthStatus.authenticated);
      expect(notifier.state.user?.username, 'maya_lin');
    });

    test('transitions through error and authenticated states on login',
        () async {
      when(() => repository.login(any(), rememberSession: any(named: 'rememberSession')))
          .thenThrow(const ApiException(message: 'Invalid credentials', statusCode: 401));

      final notifier = AuthNotifier(repository);
      final failed = await notifier.login(
        const LoginRequest(identifier: 'maya', password: 'wrong'),
      );

      expect(failed, isFalse);
      expect(notifier.state.status, AuthStatus.error);
      expect(notifier.state.errorMessage, 'Invalid credentials');

      when(() => repository.login(any(), rememberSession: any(named: 'rememberSession')))
          .thenAnswer((_) async => sampleUser);

      final succeeded = await notifier.login(
        const LoginRequest(identifier: 'maya', password: 'Password123'),
      );

      expect(succeeded, isTrue);
      expect(notifier.state.status, AuthStatus.authenticated);
    });
  });

  group('AuthInterceptor single-flight refresh', () {
    test('executes only one refresh call for concurrent 401 errors', () async {
      final tokenStorage = MockTokenStorageService();
      final retryDio = MockDio();
      var refreshCalls = 0;
      var expiredCalled = false;

      when(() => tokenStorage.getRefreshToken())
          .thenAnswer((_) async => 'old_refresh_token');
      when(
        () => tokenStorage.saveTokens(
          accessToken: any(named: 'accessToken'),
          refreshToken: any(named: 'refreshToken'),
        ),
      ).thenAnswer((_) async {});
      when(() => retryDio.fetch<dynamic>(any())).thenAnswer(
        (invocation) async {
          final opts = invocation.positionalArguments.first as RequestOptions;
          return Response<dynamic>(
            requestOptions: opts,
            statusCode: 200,
            data: {'success': true},
          );
        },
      );

      registerFallbackValue(RequestOptions(path: '/profiles/me'));

      final interceptor = AuthInterceptor(
        tokenStorage: tokenStorage,
        retryDio: retryDio,
        refreshExecutor: (refreshToken) async {
          refreshCalls++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          return const AuthTokens(
            accessToken: 'new_access',
            refreshToken: 'new_refresh',
          );
        },
        onSessionExpired: () async {
          expiredCalled = true;
        },
      );

      final err1 = DioException(
        requestOptions: RequestOptions(path: '/profiles/me'),
        response: Response(
          requestOptions: RequestOptions(path: '/profiles/me'),
          statusCode: 401,
        ),
      );
      final err2 = DioException(
        requestOptions: RequestOptions(path: '/users/me'),
        response: Response(
          requestOptions: RequestOptions(path: '/users/me'),
          statusCode: 401,
        ),
      );

      final handler1 = _TestErrorHandler();
      final handler2 = _TestErrorHandler();

      await Future.wait([
        interceptor.onError(err1, handler1),
        interceptor.onError(err2, handler2),
      ]);

      expect(refreshCalls, 1);
      expect(expiredCalled, isFalse);
      expect(handler1.resolved, isTrue);
      expect(handler2.resolved, isTrue);
    });

    test('clears tokens and triggers session expired when refresh fails',
        () async {
      final tokenStorage = MockTokenStorageService();
      final retryDio = MockDio();
      var expiredCalled = false;

      when(() => tokenStorage.getRefreshToken())
          .thenAnswer((_) async => 'expired_token');
      when(() => tokenStorage.clearTokens()).thenAnswer((_) async {});

      final interceptor = AuthInterceptor(
        tokenStorage: tokenStorage,
        retryDio: retryDio,
        refreshExecutor: (_) async => null,
        onSessionExpired: () async {
          expiredCalled = true;
        },
      );

      final err = DioException(
        requestOptions: RequestOptions(path: '/profiles/me'),
        response: Response(
          requestOptions: RequestOptions(path: '/profiles/me'),
          statusCode: 401,
        ),
      );
      final handler = _TestErrorHandler();

      await interceptor.onError(err, handler);

      expect(expiredCalled, isTrue);
      expect(handler.passedError, isTrue);
      verify(() => tokenStorage.clearTokens()).called(1);
    });
  });

  group('Navigation auth redirects', () {
    test('redirects unauthenticated users to login and authenticated away from login/register', () {
      const unauth = AuthState.unauthenticated();
      const auth = AuthState.authenticated(sampleUser);

      expect(resolveAuthRedirect(unauth, AppRoutes.profile), AppRoutes.login);
      expect(resolveAuthRedirect(unauth, AppRoutes.login), isNull);
      expect(resolveAuthRedirect(unauth, AppRoutes.bootstrap), isNull);

      expect(resolveAuthRedirect(auth, AppRoutes.login), AppRoutes.home);
      expect(resolveAuthRedirect(auth, AppRoutes.register), AppRoutes.home);
      expect(resolveAuthRedirect(auth, AppRoutes.home), isNull);
      expect(resolveAuthRedirect(auth, AppRoutes.profile), isNull);
    });
  });
}

class _TestErrorHandler extends ErrorInterceptorHandler {
  bool resolved = false;
  bool passedError = false;

  @override
  void resolve(Response<dynamic> response) {
    resolved = true;
  }

  @override
  void next(DioException err) {
    passedError = true;
  }
}

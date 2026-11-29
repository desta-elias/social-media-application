import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:social_media_frontend/core/network/api_exception.dart';
import 'package:social_media_frontend/features/health/data/health_repository.dart';

class MockDio extends Mock implements Dio {}

void main() {
  late MockDio mockDio;
  late HealthRepository repository;

  setUp(() {
    mockDio = MockDio();
    repository = HealthRepository(mockDio);
  });

  test('checkHealth parses valid NestJS health payload', () async {
    when(() => mockDio.get<Map<String, dynamic>>('/health')).thenAnswer(
      (_) async => Response<Map<String, dynamic>>(
        requestOptions: RequestOptions(path: '/health'),
        statusCode: 200,
        data: {
          'success': true,
          'data': {
            'status': 'ok',
            'service': 'social_media_backend',
            'version': 'v1',
            'database': 'up',
            'timestamp': '2026-11-29T10:00:00.000Z',
          },
        },
      ),
    );

    final result = await repository.checkHealth();

    expect(result.isHealthy, isTrue);
    expect(result.service, 'social_media_backend');
    expect(result.database, 'up');
    expect(result.version, 'v1');
  });

  test('checkHealth throws ApiException on DioException', () async {
    when(() => mockDio.get<Map<String, dynamic>>('/health')).thenThrow(
      DioException(
        requestOptions: RequestOptions(path: '/health'),
        message: 'Connection refused',
      ),
    );

    expect(
      () => repository.checkHealth(),
      throwsA(isA<ApiException>()),
    );
  });
}

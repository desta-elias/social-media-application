import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:social_media_frontend/features/health/domain/health_status.dart';
import 'package:social_media_frontend/features/health/presentation/health_provider.dart';
import 'package:social_media_frontend/features/health/presentation/phase1_bootstrap_screen.dart';

void main() {
  testWidgets('Phase1BootstrapScreen renders connected state', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          healthStatusProvider.overrideWith(
            (ref) async => const HealthStatus(
              status: 'ok',
              service: 'social_media_backend',
              version: 'v1',
              database: 'up',
              timestamp: '2026-11-29T10:00:00.000Z',
            ),
          ),
        ],
        child: const MaterialApp(home: Phase1BootstrapScreen()),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Backend Connected'), findsOneWidget);
    expect(find.text('social_media_backend'), findsOneWidget);
    expect(find.text('Test Connection'), findsOneWidget);
  });

  testWidgets('Phase1BootstrapScreen renders error state on failure',
      (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          healthStatusProvider.overrideWith(
            (ref) => Future<HealthStatus>.error(Exception('Network offline')),
          ),
        ],
        child: const MaterialApp(home: Phase1BootstrapScreen()),
      ),
    );

    await tester.pumpAndSettle();

    expect(find.text('Connection Failed'), findsOneWidget);
    expect(find.text('Test Connection'), findsOneWidget);
  });
}

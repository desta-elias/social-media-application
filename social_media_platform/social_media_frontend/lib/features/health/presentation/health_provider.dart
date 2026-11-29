import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../data/health_repository.dart';
import '../domain/health_status.dart';

final healthStatusProvider = FutureProvider<HealthStatus>((ref) async {
  return ref.watch(healthRepositoryProvider).checkHealth();
});

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_config.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import 'health_provider.dart';

class Phase1BootstrapScreen extends ConsumerWidget {
  const Phase1BootstrapScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final healthAsync = ref.watch(healthStatusProvider);
    final theme = Theme.of(context);

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 460),
            child: Padding(
              padding: const EdgeInsets.all(AppSpacing.lg),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    AppConfig.appName,
                    style: theme.textTheme.displaySmall,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Phase 1 • Backend Connectivity Check',
                    style: theme.textTheme.bodyMedium,
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppSpacing.xl),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(AppSpacing.lg),
                      child: healthAsync.when(
                        data: (health) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  health.isHealthy
                                      ? Icons.check_circle_rounded
                                      : Icons.warning_amber_rounded,
                                  color: health.isHealthy
                                      ? AppColors.success
                                      : AppColors.warning,
                                ),
                                const SizedBox(width: AppSpacing.sm),
                                Text(
                                  health.isHealthy
                                      ? 'Backend Connected'
                                      : 'Degraded Response',
                                  style: theme.textTheme.titleMedium,
                                ),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.md),
                            _InfoRow(label: 'Service', value: health.service),
                            _InfoRow(label: 'API Version', value: health.version),
                            _InfoRow(label: 'Database', value: health.database),
                            _InfoRow(
                              label: 'Endpoint',
                              value: '${AppConfig.apiBaseUrl}/health',
                            ),
                          ],
                        ),
                        loading: () => const Padding(
                          padding: EdgeInsets.symmetric(vertical: AppSpacing.lg),
                          child: Column(
                            children: [
                              CircularProgressIndicator(),
                              SizedBox(height: AppSpacing.md),
                              Text('Connecting to NestJS backend...'),
                            ],
                          ),
                        ),
                        error: (error, _) => Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Row(
                              children: [
                                Icon(Icons.error_outline_rounded,
                                    color: AppColors.error),
                                SizedBox(width: AppSpacing.sm),
                                Text('Connection Failed'),
                              ],
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              error.toString(),
                              style: theme.textTheme.bodyMedium,
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            Text(
                              'Target: ${AppConfig.apiBaseUrl}/health',
                              style: theme.textTheme.labelMedium,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton.icon(
                    onPressed: () => ref.invalidate(healthStatusProvider),
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Test Connection'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: theme.textTheme.bodyMedium),
          Flexible(
            child: Text(
              value,
              style: theme.textTheme.bodyLarge,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

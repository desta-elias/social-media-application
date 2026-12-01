import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../storage/token_storage_service.dart';
import 'app_spacing.dart';

const _themeModeStorageKey = 'app_theme_mode';

final themeModeProvider = StateNotifierProvider<ThemeModeNotifier, ThemeMode>(
  (ref) => ThemeModeNotifier(ref.watch(secureStorageProvider)),
);

class ThemeModeNotifier extends StateNotifier<ThemeMode> {
  ThemeModeNotifier(this._storage, {ThemeMode initialMode = ThemeMode.system})
      : super(initialMode) {
    _loadSavedTheme();
  }

  final FlutterSecureStorage _storage;

  Future<void> _loadSavedTheme() async {
    try {
      final raw = await _storage.read(key: _themeModeStorageKey);
      if (!mounted || raw == null) return;
      final parsed = _parseThemeMode(raw);
      if (parsed != null && parsed != state) {
        state = parsed;
      }
    } catch (_) {
      // Ignore storage errors (e.g., widget tests without platform channels).
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    try {
      await _storage.write(
        key: _themeModeStorageKey,
        value: _serializeThemeMode(mode),
      );
    } catch (_) {
      // Ignore storage errors in tests or restricted environments.
    }
  }

  static ThemeMode? _parseThemeMode(String raw) {
    switch (raw) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      case 'system':
        return ThemeMode.system;
      default:
        return null;
    }
  }

  static String _serializeThemeMode(ThemeMode mode) {
    switch (mode) {
      case ThemeMode.light:
        return 'light';
      case ThemeMode.dark:
        return 'dark';
      case ThemeMode.system:
        return 'system';
    }
  }
}

IconData themeModeIcon(ThemeMode mode) {
  switch (mode) {
    case ThemeMode.light:
      return Icons.light_mode_outlined;
    case ThemeMode.dark:
      return Icons.dark_mode_outlined;
    case ThemeMode.system:
      return Icons.brightness_auto_outlined;
  }
}

String themeModeLabel(ThemeMode mode) {
  switch (mode) {
    case ThemeMode.light:
      return 'Light';
    case ThemeMode.dark:
      return 'Dark';
    case ThemeMode.system:
      return 'System';
  }
}

Future<void> showThemePickerSheet(BuildContext context, WidgetRef ref) async {
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      return Consumer(
        builder: (context, sheetRef, _) {
          final currentMode = sheetRef.watch(themeModeProvider);
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                0,
                AppSpacing.md,
                AppSpacing.md,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: AppSpacing.xs,
                    ),
                    child: Text(
                      'Appearance',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  RadioListTile<ThemeMode>(
                    value: ThemeMode.system,
                    groupValue: currentMode,
                    secondary: const Icon(Icons.brightness_auto_outlined),
                    title: const Text('System default'),
                    subtitle: const Text('Match your device light or dark setting'),
                    onChanged: (value) async {
                      if (value != null) {
                        await sheetRef
                            .read(themeModeProvider.notifier)
                            .setThemeMode(value);
                      }
                      if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                    },
                  ),
                  RadioListTile<ThemeMode>(
                    value: ThemeMode.light,
                    groupValue: currentMode,
                    secondary: const Icon(Icons.light_mode_outlined),
                    title: const Text('Light mode'),
                    onChanged: (value) async {
                      if (value != null) {
                        await sheetRef
                            .read(themeModeProvider.notifier)
                            .setThemeMode(value);
                      }
                      if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                    },
                  ),
                  RadioListTile<ThemeMode>(
                    value: ThemeMode.dark,
                    groupValue: currentMode,
                    secondary: const Icon(Icons.dark_mode_outlined),
                    title: const Text('Dark mode'),
                    onChanged: (value) async {
                      if (value != null) {
                        await sheetRef
                            .read(themeModeProvider.notifier)
                            .setThemeMode(value);
                      }
                      if (sheetContext.mounted) Navigator.of(sheetContext).pop();
                    },
                  ),
                ],
              ),
            ),
          );
        },
      );
    },
  );
}

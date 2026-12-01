class AppConfig {
  const AppConfig._();

  static const String appName = 'Verve';

  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:3000/api/v1',
  );

  static const String environment = String.fromEnvironment(
    'APP_ENV',
    defaultValue: 'development',
  );

  static const Duration connectTimeout = Duration(seconds: 15);
  static const Duration receiveTimeout = Duration(seconds: 15);

  static String get socketBaseUrl {
    const override = String.fromEnvironment('SOCKET_BASE_URL', defaultValue: '');
    if (override.isNotEmpty) {
      return override;
    }
    final apiUri = Uri.tryParse(apiBaseUrl);
    if (apiUri == null || !apiUri.hasAuthority) {
      return 'http://localhost:3000';
    }
    return Uri(
      scheme: apiUri.scheme,
      host: apiUri.host,
      port: apiUri.hasPort ? apiUri.port : null,
    ).toString();
  }

  /// Resolves relative media paths (e.g. `/uploads/...` from local dev storage)
  /// and rewrites local loopback URLs (`localhost` / `127.0.0.1`) to match the
  /// configured backend origin (e.g. `10.0.2.2` on Android emulators or LAN IPs
  /// on physical devices), while passing external CDN URLs through unchanged.
  static String resolveMediaUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty) {
      return trimmed;
    }

    final apiUri = Uri.tryParse(apiBaseUrl);
    if (apiUri == null || !apiUri.hasAuthority) {
      return trimmed;
    }

    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      final mediaUri = Uri.tryParse(trimmed);
      if (mediaUri != null &&
          _isLoopbackHost(mediaUri.host) &&
          !_isLoopbackHost(apiUri.host)) {
        return mediaUri
            .replace(
              scheme: apiUri.scheme,
              host: apiUri.host,
              port: apiUri.hasPort ? apiUri.port : null,
            )
            .toString();
      }
      return trimmed;
    }

    final origin = Uri(
      scheme: apiUri.scheme,
      host: apiUri.host,
      port: apiUri.hasPort ? apiUri.port : null,
    ).toString();
    if (trimmed.startsWith('/')) {
      return '$origin$trimmed';
    }
    return '$origin/$trimmed';
  }

  static bool _isLoopbackHost(String host) {
    final normalized = host.toLowerCase();
    return normalized == 'localhost' || normalized == '127.0.0.1';
  }
}

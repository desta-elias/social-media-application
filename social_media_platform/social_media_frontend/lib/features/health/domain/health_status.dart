class HealthStatus {
  const HealthStatus({
    required this.status,
    required this.service,
    required this.version,
    required this.database,
    required this.timestamp,
  });

  final String status;
  final String service;
  final String version;
  final String database;
  final String timestamp;

  bool get isHealthy => status.toLowerCase() == 'ok';

  factory HealthStatus.fromJson(Map<String, dynamic> json) {
    final payload = json['data'] is Map<String, dynamic>
        ? json['data'] as Map<String, dynamic>
        : json;

    return HealthStatus(
      status: (payload['status'] ?? 'unknown').toString(),
      service: (payload['service'] ?? 'social_media_backend').toString(),
      version: (payload['version'] ?? 'v1').toString(),
      database: (payload['database'] ?? 'unknown').toString(),
      timestamp: (payload['timestamp'] ?? '').toString(),
    );
  }
}

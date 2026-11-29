import { Injectable, Optional } from '@nestjs/common';
import { InjectDataSource } from '@nestjs/typeorm';
import { DataSource } from 'typeorm';

export interface HealthCheckResult {
  status: 'ok' | 'degraded';
  service: string;
  version: string;
  database: 'up' | 'down';
  timestamp: string;
}

@Injectable()
export class HealthService {
  constructor(
    @Optional()
    @InjectDataSource()
    private readonly dataSource?: DataSource,
  ) {}

  async check(): Promise<HealthCheckResult> {
    let dbUp = false;

    if (this.dataSource?.isInitialized) {
      try {
        await this.dataSource.query('SELECT 1');
        dbUp = true;
      } catch {
        dbUp = false;
      }
    }

    return {
      status: dbUp ? 'ok' : 'degraded',
      service: 'social_media_backend',
      version: 'v1',
      database: dbUp ? 'up' : 'down',
      timestamp: new Date().toISOString(),
    };
  }
}

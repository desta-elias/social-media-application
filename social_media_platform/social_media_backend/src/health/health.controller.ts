import { Controller, Get } from '@nestjs/common';
import { ApiOperation, ApiResponse, ApiTags } from '@nestjs/swagger';
import { HealthService, type HealthCheckResult } from './health.service.js';

@ApiTags('Health')
@Controller('health')
export class HealthController {
  constructor(private readonly healthService: HealthService) {}

  @Get()
  @ApiOperation({ summary: 'Check API and PostgreSQL database health' })
  @ApiResponse({
    status: 200,
    description: 'Service and database health status',
  })
  async getHealth(): Promise<HealthCheckResult> {
    return this.healthService.check();
  }
}

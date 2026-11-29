import { Test, TestingModule } from '@nestjs/testing';
import { DataSource } from 'typeorm';
import { HealthController } from './health.controller.js';
import { HealthService } from './health.service.js';

describe('HealthController', () => {
  let controller: HealthController;

  it('returns ok when database query succeeds', async () => {
    const mockDataSource = {
      isInitialized: true,
      query: vi.fn().mockResolvedValue([{ '?column?': 1 }]),
    } as unknown as DataSource;

    const module: TestingModule = await Test.createTestingModule({
      controllers: [HealthController],
      providers: [
        HealthService,
        { provide: DataSource, useValue: mockDataSource },
      ],
    }).compile();

    controller = module.get<HealthController>(HealthController);
    const result = await controller.getHealth();

    expect(result.status).toBe('ok');
    expect(result.database).toBe('up');
    expect(result.service).toBe('social_media_backend');
    expect(result.version).toBe('v1');
  });

  it('returns degraded when database query fails', async () => {
    const mockDataSource = {
      isInitialized: true,
      query: vi.fn().mockRejectedValue(new Error('Connection refused')),
    } as unknown as DataSource;

    const module: TestingModule = await Test.createTestingModule({
      controllers: [HealthController],
      providers: [
        HealthService,
        { provide: DataSource, useValue: mockDataSource },
      ],
    }).compile();

    controller = module.get<HealthController>(HealthController);
    const result = await controller.getHealth();

    expect(result.status).toBe('degraded');
    expect(result.database).toBe('down');
  });
});

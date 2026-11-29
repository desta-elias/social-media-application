import { mkdir, unlink, writeFile } from 'node:fs/promises';
import path from 'node:path';
import { Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import type {
  MediaStorageProvider,
  UploadObjectInput,
  UploadObjectResult,
} from './media-storage.interface.js';

@Injectable()
export class LocalMediaStorage implements MediaStorageProvider {
  private readonly baseDir: string;
  private readonly publicBaseUrl: string;

  constructor(configService: ConfigService) {
    const dir = configService.get<string>('media.localUploadDir', 'uploads');
    this.baseDir = path.resolve(process.cwd(), dir);
    this.publicBaseUrl = configService
      .get<string>('media.publicBaseUrl', 'http://localhost:3000')
      .replace(/\/+$/, '');
  }

  async upload(input: UploadObjectInput): Promise<UploadObjectResult> {
    const resolvedPath = this.resolveSafePath(input.key);
    await mkdir(path.dirname(resolvedPath), { recursive: true });
    await writeFile(resolvedPath, input.buffer);

    return {
      url: `${this.publicBaseUrl}/uploads/${input.key.replace(/^\/+/, '')}`,
      thumbnailUrl: null,
      storageKey: input.key,
    };
  }

  async delete(storageKey: string): Promise<void> {
    const resolvedPath = this.resolveSafePath(storageKey);
    try {
      await unlink(resolvedPath);
    } catch (error) {
      if ((error as NodeJS.ErrnoException).code !== 'ENOENT') {
        throw error;
      }
    }
  }

  private resolveSafePath(storageKey: string): string {
    const sanitized = storageKey.replace(/^\/+/, '');
    const resolved = path.resolve(this.baseDir, sanitized);
    if (!resolved.startsWith(this.baseDir + path.sep)) {
      throw new Error('Invalid storage key path');
    }
    return resolved;
  }
}

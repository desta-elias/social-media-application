import { createHash } from 'node:crypto';
import { Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { MediaType } from '../entities/post-media.entity.js';
import type {
  MediaStorageProvider,
  StorageMediaType,
  UploadObjectInput,
  UploadObjectResult,
} from './media-storage.interface.js';

@Injectable()
export class CloudinaryMediaStorage implements MediaStorageProvider {
  private readonly cloudName: string;
  private readonly apiKey: string;
  private readonly apiSecret: string;
  private readonly folder: string;

  constructor(configService: ConfigService) {
    this.cloudName = configService.get<string>(
      'media.cloudinary.cloudName',
      '',
    );
    this.apiKey = configService.get<string>('media.cloudinary.apiKey', '');
    this.apiSecret = configService.get<string>(
      'media.cloudinary.apiSecret',
      '',
    );
    this.folder = configService.get<string>(
      'media.cloudinary.folder',
      'social_media_platform',
    );
  }

  async upload(input: UploadObjectInput): Promise<UploadObjectResult> {
    if (!this.cloudName || !this.apiKey || !this.apiSecret) {
      throw new Error('Cloudinary credentials are not configured');
    }

    const timestamp = Math.floor(Date.now() / 1000).toString();
    const publicId = input.key.replace(/\.[^/.]+$/, '');
    const signature = this.signParams({
      folder: this.folder,
      public_id: publicId,
      timestamp,
    });

    const resourceType =
      input.mediaType === MediaType.VIDEO
        ? 'video'
        : input.mediaType === MediaType.IMAGE
          ? 'image'
          : 'raw';
    const form = new FormData();
    form.append(
      'file',
      new Blob([new Uint8Array(input.buffer)], { type: input.mimeType }),
      pathBasename(input.key),
    );
    form.append('api_key', this.apiKey);
    form.append('timestamp', timestamp);
    form.append('folder', this.folder);
    form.append('public_id', publicId);
    form.append('signature', signature);

    const response = await fetch(
      `https://api.cloudinary.com/v1_1/${this.cloudName}/${resourceType}/upload`,
      { method: 'POST', body: form },
    );

    if (!response.ok) {
      throw new Error(`Cloudinary upload failed (${response.status})`);
    }

    const payload = (await response.json()) as {
      secure_url: string;
      public_id: string;
    };

    return {
      url: payload.secure_url,
      thumbnailUrl:
        input.mediaType === MediaType.VIDEO
          ? payload.secure_url.replace(/\.[^/.]+$/, '.jpg')
          : null,
      storageKey: payload.public_id,
    };
  }

  async delete(storageKey: string, mediaType?: StorageMediaType): Promise<void> {
    if (!this.cloudName || !this.apiKey || !this.apiSecret) {
      return;
    }

    const timestamp = Math.floor(Date.now() / 1000).toString();
    const signature = this.signParams({
      public_id: storageKey,
      timestamp,
    });
    const resourceType =
      mediaType === MediaType.VIDEO
        ? 'video'
        : mediaType === 'FILE'
          ? 'raw'
          : 'image';

    const body = new URLSearchParams({
      public_id: storageKey,
      api_key: this.apiKey,
      timestamp,
      signature,
    });

    await fetch(
      `https://api.cloudinary.com/v1_1/${this.cloudName}/${resourceType}/destroy`,
      { method: 'POST', body },
    );
  }

  private signParams(params: Record<string, string>): string {
    const serialized = Object.keys(params)
      .sort()
      .map((key) => `${key}=${params[key]}`)
      .join('&');
    return createHash('sha1')
      .update(`${serialized}${this.apiSecret}`)
      .digest('hex');
  }
}

function pathBasename(value: string): string {
  const parts = value.split('/');
  return parts[parts.length - 1] || 'upload';
}

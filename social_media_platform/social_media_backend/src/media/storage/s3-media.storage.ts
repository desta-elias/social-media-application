import {
  DeleteObjectCommand,
  PutObjectCommand,
  S3Client,
} from '@aws-sdk/client-s3';
import { getSignedUrl } from '@aws-sdk/s3-request-presigner';
import { Injectable } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import type {
  MediaStorageProvider,
  SignedUploadResult,
  UploadObjectInput,
  UploadObjectResult,
} from './media-storage.interface.js';

@Injectable()
export class S3MediaStorage implements MediaStorageProvider {
  private readonly client: S3Client;
  private readonly bucket: string;
  private readonly publicUrlBase: string;
  private readonly region: string;

  constructor(configService: ConfigService) {
    this.region = configService.get<string>('media.s3.region', 'us-east-1');
    this.bucket = configService.get<string>('media.s3.bucket', '');
    this.publicUrlBase = configService
      .get<string>('media.s3.publicUrlBase', '')
      .replace(/\/+$/, '');
    const endpoint = configService.get<string>('media.s3.endpoint', '');
    const accessKeyId = configService.get<string>('media.s3.accessKeyId', '');
    const secretAccessKey = configService.get<string>(
      'media.s3.secretAccessKey',
      '',
    );
    const forcePathStyle = configService.get<boolean>(
      'media.s3.forcePathStyle',
      false,
    );

    this.client = new S3Client({
      region: this.region,
      endpoint: endpoint || undefined,
      forcePathStyle,
      credentials:
        accessKeyId && secretAccessKey
          ? { accessKeyId, secretAccessKey }
          : undefined,
    });
  }

  async upload(input: UploadObjectInput): Promise<UploadObjectResult> {
    if (!this.bucket) {
      throw new Error('S3_BUCKET is not configured');
    }

    await this.client.send(
      new PutObjectCommand({
        Bucket: this.bucket,
        Key: input.key,
        Body: input.buffer,
        ContentType: input.mimeType,
      }),
    );

    return {
      url: this.buildPublicUrl(input.key),
      thumbnailUrl: null,
      storageKey: input.key,
    };
  }

  async delete(storageKey: string): Promise<void> {
    if (!this.bucket) {
      return;
    }

    await this.client.send(
      new DeleteObjectCommand({
        Bucket: this.bucket,
        Key: storageKey,
      }),
    );
  }

  async createSignedUploadUrl(
    key: string,
    mimeType: string,
  ): Promise<SignedUploadResult> {
    if (!this.bucket) {
      throw new Error('S3_BUCKET is not configured');
    }

    const expiresInSeconds = 300;
    const command = new PutObjectCommand({
      Bucket: this.bucket,
      Key: key,
      ContentType: mimeType,
    });

    const uploadUrl = await getSignedUrl(this.client, command, {
      expiresIn: expiresInSeconds,
    });

    return {
      uploadUrl,
      storageKey: key,
      publicUrl: this.buildPublicUrl(key),
      expiresInSeconds,
    };
  }

  private buildPublicUrl(key: string): string {
    const normalizedKey = key.replace(/^\/+/, '');
    if (this.publicUrlBase) {
      return `${this.publicUrlBase}/${normalizedKey}`;
    }
    return `https://${this.bucket}.s3.${this.region}.amazonaws.com/${normalizedKey}`;
  }
}

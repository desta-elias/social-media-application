import { Module } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { TypeOrmModule } from '@nestjs/typeorm';
import { PostMedia } from './entities/post-media.entity.js';
import { MediaController } from './media.controller.js';
import { MediaService } from './media.service.js';
import { CloudinaryMediaStorage } from './storage/cloudinary-media.storage.js';
import { LocalMediaStorage } from './storage/local-media.storage.js';
import { MEDIA_STORAGE_PROVIDER } from './storage/media-storage.interface.js';
import { S3MediaStorage } from './storage/s3-media.storage.js';

@Module({
  imports: [TypeOrmModule.forFeature([PostMedia])],
  controllers: [MediaController],
  providers: [
    LocalMediaStorage,
    S3MediaStorage,
    CloudinaryMediaStorage,
    {
      provide: MEDIA_STORAGE_PROVIDER,
      inject: [
        ConfigService,
        LocalMediaStorage,
        S3MediaStorage,
        CloudinaryMediaStorage,
      ],
      useFactory: (
        configService: ConfigService,
        localStorage: LocalMediaStorage,
        s3Storage: S3MediaStorage,
        cloudinaryStorage: CloudinaryMediaStorage,
      ) => {
        const provider = configService.get<string>('media.provider', 'local');
        if (provider === 's3') return s3Storage;
        if (provider === 'cloudinary') return cloudinaryStorage;
        return localStorage;
      },
    },
    MediaService,
  ],
  exports: [MediaService, TypeOrmModule, MEDIA_STORAGE_PROVIDER],
})
export class MediaModule {}

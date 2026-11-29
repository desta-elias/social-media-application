import { randomUUID } from 'node:crypto';
import {
  BadRequestException,
  ForbiddenException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { InjectRepository } from '@nestjs/typeorm';
import { EntityManager, In, IsNull, LessThan, Repository } from 'typeorm';
import { MediaType, PostMedia } from './entities/post-media.entity.js';
import { PresignMediaDto } from './dto/presign-media.dto.js';
import {
  MEDIA_STORAGE_PROVIDER,
  type MediaStorageProvider,
} from './storage/media-storage.interface.js';
import {
  validateAllowedMimeType,
  validateMediaBuffer,
} from './utils/file-validator.js';

export interface MediaResponseDto {
  id: string;
  mediaType: MediaType;
  mediaUrl: string;
  thumbnailUrl: string | null;
  mimeType: string | null;
  displayOrder: number;
  width: number | null;
  height: number | null;
  fileSize: number | null;
  createdAt: Date;
}

export function serializeMedia(media: PostMedia): MediaResponseDto {
  return {
    id: media.id,
    mediaType: media.mediaType,
    mediaUrl: media.mediaUrl,
    thumbnailUrl: media.thumbnailUrl ?? null,
    mimeType: media.mimeType ?? null,
    displayOrder: media.displayOrder,
    width: media.width ?? null,
    height: media.height ?? null,
    fileSize: media.fileSize ? Number(media.fileSize) : null,
    createdAt: media.createdAt,
  };
}

@Injectable()
export class MediaService {
  constructor(
    @InjectRepository(PostMedia)
    private readonly mediaRepository: Repository<PostMedia>,
    @Inject(MEDIA_STORAGE_PROVIDER)
    private readonly storageProvider: MediaStorageProvider,
    private readonly configService: ConfigService,
  ) {}

  async uploadFile(
    ownerId: string,
    file: Express.Multer.File,
  ): Promise<MediaResponseDto> {
    if (!file || !file.buffer) {
      throw new BadRequestException('No media file provided');
    }

    const maxImageSizeBytes = this.configService.get<number>(
      'media.maxImageSizeBytes',
      10 * 1024 * 1024,
    );
    const maxVideoSizeBytes = this.configService.get<number>(
      'media.maxVideoSizeBytes',
      50 * 1024 * 1024,
    );

    const validated = validateMediaBuffer(file.buffer, file.mimetype ?? '', {
      maxImageSizeBytes,
      maxVideoSizeBytes,
    });

    const storageKey = `${ownerId}/${randomUUID()}.${validated.extension}`;
    const uploaded = await this.storageProvider.upload({
      key: storageKey,
      buffer: file.buffer,
      mimeType: validated.mimeType,
      mediaType: validated.mediaType,
    });

    const entity = this.mediaRepository.create({
      ownerId,
      postId: null,
      mediaType: validated.mediaType,
      mediaUrl: uploaded.url,
      thumbnailUrl: uploaded.thumbnailUrl ?? null,
      storageKey: uploaded.storageKey,
      mimeType: validated.mimeType,
      displayOrder: 0,
      fileSize: String(file.buffer.length),
    });

    const saved = await this.mediaRepository.save(entity);
    return serializeMedia(saved);
  }

  async createPresignedUpload(ownerId: string, dto: PresignMediaDto) {
    if (!this.storageProvider.createSignedUploadUrl) {
      throw new BadRequestException(
        'Signed direct uploads are only enabled with S3 storage provider',
      );
    }

    const validated = validateAllowedMimeType(dto.mimeType);
    const maxLimit =
      validated.mediaType === MediaType.IMAGE
        ? this.configService.get<number>(
            'media.maxImageSizeBytes',
            10 * 1024 * 1024,
          )
        : this.configService.get<number>(
            'media.maxVideoSizeBytes',
            50 * 1024 * 1024,
          );

    if (dto.fileSize > maxLimit) {
      throw new BadRequestException(
        `File exceeds maximum allowed size of ${maxLimit} bytes`,
      );
    }

    const key = `${ownerId}/${randomUUID()}.${validated.extension}`;
    const signed = await this.storageProvider.createSignedUploadUrl(
      key,
      validated.mimeType,
    );

    const entity = this.mediaRepository.create({
      ownerId,
      postId: null,
      mediaType: validated.mediaType,
      mediaUrl: signed.publicUrl,
      thumbnailUrl: null,
      storageKey: signed.storageKey,
      mimeType: validated.mimeType,
      displayOrder: 0,
      width: dto.width ?? null,
      height: dto.height ?? null,
      fileSize: String(dto.fileSize),
    });

    const saved = await this.mediaRepository.save(entity);
    return {
      media: serializeMedia(saved),
      uploadUrl: signed.uploadUrl,
      expiresInSeconds: signed.expiresInSeconds,
    };
  }

  async deleteMedia(
    ownerId: string,
    mediaId: string,
  ): Promise<{ deleted: true; id: string }> {
    const media = await this.mediaRepository.findOne({
      where: { id: mediaId },
    });

    if (!media) {
      throw new NotFoundException('Media item not found');
    }

    if (media.ownerId !== ownerId) {
      throw new ForbiddenException('You do not own this media item');
    }

    if (media.storageKey) {
      await this.storageProvider.delete(media.storageKey, media.mediaType);
    }

    await this.mediaRepository.remove(media);
    return { deleted: true, id: mediaId };
  }

  async attachMediaToPost(
    manager: EntityManager,
    ownerId: string,
    postId: string,
    mediaIds: string[],
  ): Promise<PostMedia[]> {
    const uniqueIds = [...new Set(mediaIds)];
    const maxAttachments = this.configService.get<number>(
      'media.maxAttachmentsPerPost',
      10,
    );

    if (uniqueIds.length > maxAttachments) {
      throw new BadRequestException(
        `A post can contain at most ${maxAttachments} media attachments`,
      );
    }

    if (uniqueIds.length === 0) {
      return [];
    }

    const repo = manager.getRepository(PostMedia);
    const items = await repo.find({
      where: { id: In(uniqueIds) },
    });

    if (items.length !== uniqueIds.length) {
      throw new BadRequestException('One or more media items were not found');
    }

    const byId = new Map(items.map((item) => [item.id, item]));
    const ordered: PostMedia[] = [];

    for (let index = 0; index < uniqueIds.length; index++) {
      const id = uniqueIds[index];
      const item = byId.get(id)!;

      if (item.ownerId !== ownerId) {
        throw new ForbiddenException(
          'Cannot attach media that belongs to another user',
        );
      }

      if (item.postId !== null && item.postId !== postId) {
        throw new BadRequestException(
          'Media item is already attached to another post',
        );
      }

      item.postId = postId;
      item.displayOrder = index;
      ordered.push(item);
    }

    return repo.save(ordered);
  }

  async cleanupOrphanedMedia(olderThanHours = 24): Promise<number> {
    const cutoff = new Date(Date.now() - olderThanHours * 3600 * 1000);
    const orphans = await this.mediaRepository.find({
      where: {
        postId: IsNull(),
        createdAt: LessThan(cutoff),
      },
    });

    for (const item of orphans) {
      if (item.storageKey) {
        await this.storageProvider.delete(item.storageKey, item.mediaType);
      }
    }

    if (orphans.length > 0) {
      await this.mediaRepository.remove(orphans);
    }

    return orphans.length;
  }
}

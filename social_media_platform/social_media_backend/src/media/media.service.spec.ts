import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { Test } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import { randomUUID } from 'node:crypto';
import { MediaType, PostMedia } from './entities/post-media.entity.js';
import { MediaService } from './media.service.js';
import { MEDIA_STORAGE_PROVIDER } from './storage/media-storage.interface.js';

describe('MediaService', () => {
  const userA = '11111111-1111-1111-1111-111111111111';
  const userB = '22222222-2222-2222-2222-222222222222';
  let mediaItems: PostMedia[];
  let service: MediaService;
  let storageMock: {
    upload: ReturnType<typeof vi.fn>;
    delete: ReturnType<typeof vi.fn>;
  };

  beforeEach(async () => {
    mediaItems = [];
    storageMock = {
      upload: vi.fn(async ({ key }: { key: string }) => ({
        url: `http://localhost:3000/uploads/${key}`,
        thumbnailUrl: null,
        storageKey: key,
      })),
      delete: vi.fn(async () => undefined),
    };

    const mediaRepo = {
      create: vi.fn((data: Partial<PostMedia>) =>
        Object.assign(new PostMedia(), {
          id: randomUUID(),
          createdAt: new Date(),
          ...data,
        }),
      ),
      save: vi.fn(async (entity: PostMedia) => {
        mediaItems.push(entity);
        return entity;
      }),
      findOne: vi.fn(async ({ where }: { where: { id: string } }) => {
        return mediaItems.find((m) => m.id === where.id) ?? null;
      }),
      remove: vi.fn(async (entity: PostMedia) => {
        mediaItems = mediaItems.filter((m) => m.id !== entity.id);
      }),
    };

    const moduleRef = await Test.createTestingModule({
      providers: [
        MediaService,
        { provide: getRepositoryToken(PostMedia), useValue: mediaRepo },
        { provide: MEDIA_STORAGE_PROVIDER, useValue: storageMock },
        {
          provide: ConfigService,
          useValue: {
            get: vi.fn((_k: string, def: unknown) => def),
          },
        },
      ],
    }).compile();

    service = moduleRef.get(MediaService);
  });

  it('validates PNG magic bytes and uploads safely', async () => {
    const validPng = Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]);
    const uploaded = await service.uploadFile(userA, {
      buffer: validPng,
      mimetype: 'image/png',
    } as Express.Multer.File);

    expect(uploaded.mediaType).toBe(MediaType.IMAGE);
    expect(storageMock.upload).toHaveBeenCalledTimes(1);

    // Other user cannot delete userA's media
    await expect(service.deleteMedia(userB, uploaded.id)).rejects.toThrow(
      ForbiddenException,
    );

    const removed = await service.deleteMedia(userA, uploaded.id);
    expect(removed.deleted).toBe(true);
    expect(storageMock.delete).toHaveBeenCalledTimes(1);
  });

  it('rejects files with spoofed MIME or unknown magic bytes', async () => {
    const fakeScript = Buffer.from('#!/bin/bash\nrm -rf /', 'utf8');
    await expect(
      service.uploadFile(userA, {
        buffer: fakeScript,
        mimetype: 'image/png',
      } as Express.Multer.File),
    ).rejects.toThrow(BadRequestException);
  });
});

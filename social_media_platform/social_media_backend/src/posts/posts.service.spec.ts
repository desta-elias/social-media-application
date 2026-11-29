import {
  BadRequestException,
  ForbiddenException,
} from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import { randomUUID } from 'node:crypto';
import { DataSource } from 'typeorm';
import { Follow } from '../follows/entities/follow.entity.js';
import { MediaService } from '../media/media.service.js';
import { User } from '../users/entities/user.entity.js';
import { Post, PostVisibility } from './entities/post.entity.js';
import { PostPresenterService } from './post-presenter.service.js';
import { PostsService } from './posts.service.js';

describe('PostsService', () => {
  const userA = '11111111-1111-1111-1111-111111111111';
  const userB = '22222222-2222-2222-2222-222222222222';
  let posts: Post[];
  let service: PostsService;
  let presenter: {
    canViewPost: ReturnType<typeof vi.fn>;
    hydratePosts: ReturnType<typeof vi.fn>;
  };

  beforeEach(async () => {
    posts = [];

    const postsRepo = {
      create: vi.fn((data: Partial<Post>) =>
        Object.assign(new Post(), {
          id: randomUUID(),
          deletedAt: null,
          createdAt: new Date(),
          updatedAt: new Date(),
          media: [],
          ...data,
        }),
      ),
      save: vi.fn(async (entity: Post) => {
        const idx = posts.findIndex((p) => p.id === entity.id);
        if (idx >= 0) posts[idx] = entity;
        else posts.push(entity);
        return entity;
      }),
      findOne: vi.fn(async ({ where }: { where: { id: string } }) => {
        return posts.find((p) => p.id === where.id) ?? null;
      }),
      softDelete: vi.fn(async ({ id }: { id: string }) => {
        const found = posts.find((p) => p.id === id);
        if (found) found.deletedAt = new Date();
      }),
    };

    const dataSource = {
      transaction: vi.fn(
        async (
          cb: (m: { getRepository: () => typeof postsRepo }) => Promise<unknown>,
        ) => cb({ getRepository: () => postsRepo }),
      ),
    };

    presenter = {
      canViewPost: vi.fn(async (post: Post, viewerId: string) => {
        if (post.userId === viewerId) return true;
        return post.visibility === PostVisibility.PUBLIC;
      }),
      hydratePosts: vi.fn(async (list: Post[]) =>
        list.map((p) => ({
          id: p.id,
          userId: p.userId,
          caption: p.caption,
          visibility: p.visibility,
          commentsEnabled: p.commentsEnabled,
          createdAt: p.createdAt,
          updatedAt: p.updatedAt,
          author: {
            id: p.userId,
            username: 'user',
            fullName: 'User',
            avatarUrl: null,
            isPrivate: false,
          },
          media: [],
          likesCount: 0,
          commentsCount: 0,
          isLikedByMe: false,
          isBookmarkedByMe: false,
        })),
      ),
    };

    const moduleRef = await Test.createTestingModule({
      providers: [
        PostsService,
        { provide: DataSource, useValue: dataSource },
        { provide: getRepositoryToken(Post), useValue: postsRepo },
        { provide: getRepositoryToken(User), useValue: {} },
        { provide: getRepositoryToken(Follow), useValue: {} },
        {
          provide: MediaService,
          useValue: { attachMediaToPost: vi.fn() },
        },
        { provide: PostPresenterService, useValue: presenter },
      ],
    }).compile();

    service = moduleRef.get(PostsService);
  });

  it('rejects empty post with neither caption nor media', async () => {
    await expect(
      service.create(userA, {
        caption: '   ',
        visibility: PostVisibility.PUBLIC,
        commentsEnabled: true,
        mediaIds: [],
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('creates post and enforces ownership on update and soft delete', async () => {
    const created = await service.create(userA, {
      caption: 'Hello world',
      visibility: PostVisibility.PUBLIC,
      commentsEnabled: true,
    });

    expect(created.caption).toBe('Hello world');

    await expect(
      service.update(created.id, userB, { caption: 'Hijack' }),
    ).rejects.toThrow(ForbiddenException);

    await expect(service.softDelete(created.id, userB)).rejects.toThrow(
      ForbiddenException,
    );

    const updated = await service.update(created.id, userA, {
      caption: 'Edited world',
    });
    expect(updated.caption).toBe('Edited world');

    const deleted = await service.softDelete(created.id, userA);
    expect(deleted.deleted).toBe(true);
  });
});

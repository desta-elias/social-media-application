import { BadRequestException } from '@nestjs/common';
import { getRepositoryToken } from '@nestjs/typeorm';
import { Test } from '@nestjs/testing';
import { FeedService } from './feed.service.js';
import { Post, PostVisibility } from '../posts/entities/post.entity.js';
import { PostPresenterService } from '../posts/post-presenter.service.js';

describe('FeedService', () => {
  const viewerId = '11111111-1111-1111-1111-111111111111';

  function createPost(id: string, createdAt: Date): Post {
    return Object.assign(new Post(), {
      id,
      userId: '22222222-2222-2222-2222-222222222222',
      caption: `Post ${id}`,
      visibility: PostVisibility.PUBLIC,
      commentsEnabled: true,
      createdAt,
      updatedAt: createdAt,
      deletedAt: null,
    });
  }

  it('returns cursor-paginated feed with nextCursor when more items exist', async () => {
    const t1 = new Date('2026-01-03T12:00:00.000Z');
    const t2 = new Date('2026-01-02T12:00:00.000Z');
    const t3 = new Date('2026-01-01T12:00:00.000Z');

    const rows = [
      createPost('aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa', t1),
      createPost('bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb', t2),
      createPost('cccccccc-cccc-cccc-cccc-cccccccccccc', t3),
    ];

    const qb = {
      innerJoinAndSelect: vi.fn().mockReturnThis(),
      leftJoinAndSelect: vi.fn().mockReturnThis(),
      where: vi.fn().mockReturnThis(),
      andWhere: vi.fn().mockReturnThis(),
      orderBy: vi.fn().mockReturnThis(),
      addOrderBy: vi.fn().mockReturnThis(),
      take: vi.fn().mockReturnThis(),
      getMany: vi.fn(async () => rows),
    };

    const presenter = {
      hydratePosts: vi.fn(async (items: Post[]) =>
        items.map((p) => ({
          id: p.id,
          caption: p.caption,
          visibility: p.visibility,
          commentsEnabled: p.commentsEnabled,
          createdAt: p.createdAt,
          updatedAt: p.updatedAt,
          author: { id: p.userId, username: 'alex', fullName: 'Alex', avatarUrl: null, isPrivate: false },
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
        FeedService,
        {
          provide: getRepositoryToken(Post),
          useValue: { createQueryBuilder: vi.fn(() => qb) },
        },
        { provide: PostPresenterService, useValue: presenter },
      ],
    }).compile();

    const service = moduleRef.get(FeedService);
    const page1 = await service.getFeed(viewerId, { limit: 2 });

    expect(qb.take).toHaveBeenCalledWith(3);
    expect(page1.items).toHaveLength(2);
    expect(page1.hasMore).toBe(true);
    expect(page1.nextCursor).toBeTruthy();

    // Passing nextCursor back into getFeed decodes cleanly and applies cursor filter
    qb.getMany.mockResolvedValueOnce([rows[2]]);
    const page2 = await service.getFeed(viewerId, {
      limit: 2,
      cursor: page1.nextCursor!,
    });

    expect(page2.items).toHaveLength(1);
    expect(page2.hasMore).toBe(false);
    expect(page2.nextCursor).toBeNull();
    expect(qb.andWhere).toHaveBeenCalledWith(
      expect.stringContaining('post.createdAt < :cursorDate'),
      expect.objectContaining({
        cursorId: 'bbbbbbbb-bbbb-bbbb-bbbb-bbbbbbbbbbbb',
      }),
    );
  });

  it('rejects malformed pagination cursor with BadRequestException', async () => {
    const moduleRef = await Test.createTestingModule({
      providers: [
        FeedService,
        { provide: getRepositoryToken(Post), useValue: { createQueryBuilder: vi.fn() } },
        { provide: PostPresenterService, useValue: { hydratePosts: vi.fn() } },
      ],
    }).compile();

    const service = moduleRef.get(FeedService);
    await expect(
      service.getFeed(viewerId, { cursor: 'not-valid-base64-json' }),
    ).rejects.toThrow(BadRequestException);
  });
});

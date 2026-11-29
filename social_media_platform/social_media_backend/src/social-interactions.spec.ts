import {
  BadRequestException,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';
import { getRepositoryToken } from '@nestjs/typeorm';
import { Test } from '@nestjs/testing';
import { randomUUID } from 'node:crypto';
import { Bookmark } from './bookmarks/entities/bookmark.entity.js';
import { BookmarksService } from './bookmarks/bookmarks.service.js';
import { CommentsService } from './comments/comments.service.js';
import { Comment } from './comments/entities/comment.entity.js';
import { Follow, FollowStatus } from './follows/entities/follow.entity.js';
import { FollowsService } from './follows/follows.service.js';
import { Like } from './likes/entities/like.entity.js';
import { LikesService } from './likes/likes.service.js';
import {
  Notification,
  NotificationType,
} from './notifications/entities/notification.entity.js';
import { NotificationsService } from './notifications/notifications.service.js';
import { Post, PostVisibility } from './posts/entities/post.entity.js';
import { PostPresenterService } from './posts/post-presenter.service.js';
import { Profile } from './profiles/entities/profile.entity.js';
import { User } from './users/entities/user.entity.js';

describe('Social Interactions Unit Tests', () => {
  const userA = '11111111-1111-1111-1111-111111111111';
  const userB = '22222222-2222-2222-2222-222222222222';
  const postId = '33333333-3333-3333-3333-333333333333';

  it('prevents duplicate likes and notifies post author', async () => {
    const likes: Like[] = [];
    const notifications = { createNotification: vi.fn() };
    const post = Object.assign(new Post(), {
      id: postId,
      userId: userA,
      visibility: PostVisibility.PUBLIC,
      deletedAt: null,
    });

    const moduleRef = await Test.createTestingModule({
      providers: [
        LikesService,
        {
          provide: getRepositoryToken(Like),
          useValue: {
            findOne: vi.fn(async ({ where }: { where: { postId: string; userId: string } }) =>
              likes.find((l) => l.postId === where.postId && l.userId === where.userId) ?? null,
            ),
            create: vi.fn((d: Partial<Like>) =>
              Object.assign(new Like(), { id: randomUUID(), createdAt: new Date(), ...d }),
            ),
            save: vi.fn(async (l: Like) => {
              likes.push(l);
              return l;
            }),
            delete: vi.fn(async ({ postId: p, userId: u }: { postId: string; userId: string }) => {
              const idx = likes.findIndex((l) => l.postId === p && l.userId === u);
              if (idx >= 0) likes.splice(idx, 1);
            }),
            count: vi.fn(async () => likes.length),
          },
        },
        {
          provide: getRepositoryToken(Post),
          useValue: { findOne: vi.fn(async () => post) },
        },
        {
          provide: PostPresenterService,
          useValue: { canViewPost: vi.fn(async () => true) },
        },
        { provide: NotificationsService, useValue: notifications },
      ],
    }).compile();

    const likesService = moduleRef.get(LikesService);
    const first = await likesService.likePost(postId, userB);
    const duplicate = await likesService.likePost(postId, userB);

    expect(first.likesCount).toBe(1);
    expect(duplicate.likesCount).toBe(1);
    expect(notifications.createNotification).toHaveBeenCalledTimes(1);

    const unliked = await likesService.unlikePost(postId, userB);
    expect(unliked.likesCount).toBe(0);
    expect(unliked.isLikedByMe).toBe(false);
  });

  it('enforces comment ownership, replies, and commentsEnabled', async () => {
    const comments: Comment[] = [];
    const post = Object.assign(new Post(), {
      id: postId,
      userId: userA,
      visibility: PostVisibility.PUBLIC,
      commentsEnabled: true,
      deletedAt: null,
    });
    const notifications = { createNotification: vi.fn() };

    const moduleRef = await Test.createTestingModule({
      providers: [
        CommentsService,
        {
          provide: getRepositoryToken(Comment),
          useValue: {
            create: vi.fn((d: Partial<Comment>) =>
              Object.assign(new Comment(), {
                id: randomUUID(),
                createdAt: new Date(),
                updatedAt: new Date(),
                deletedAt: null,
                ...d,
              }),
            ),
            save: vi.fn(async (c: Comment) => {
              const idx = comments.findIndex((x) => x.id === c.id);
              if (idx >= 0) comments[idx] = c;
              else comments.push(c);
              return c;
            }),
            findOne: vi.fn(async ({ where }: { where: { id: string } }) =>
              comments.find((c) => c.id === where.id) ?? null,
            ),
            softDelete: vi.fn(async ({ id }: { id: string }) => {
              const c = comments.find((x) => x.id === id);
              if (c) c.deletedAt = new Date();
            }),
          },
        },
        {
          provide: getRepositoryToken(Post),
          useValue: { findOne: vi.fn(async () => post) },
        },
        {
          provide: PostPresenterService,
          useValue: { canViewPost: vi.fn(async () => true) },
        },
        { provide: NotificationsService, useValue: notifications },
      ],
    }).compile();

    const commentsService = moduleRef.get(CommentsService);
    const created = await commentsService.createComment(postId, userB, {
      content: 'Nice shot!',
    });
    expect(created.content).toBe('Nice shot!');

    const reply = await commentsService.createReply(created.id, userA, {
      content: 'Thank you!',
    });
    expect(reply.parentCommentId).toBe(created.id);

    await expect(
      commentsService.deleteComment(created.id, userA),
    ).rejects.toThrow(ForbiddenException);

    post.commentsEnabled = false;
    await expect(
      commentsService.createComment(postId, userB, { content: 'Blocked' }),
    ).rejects.toThrow(ForbiddenException);
  });

  it('handles private account follow requests, owner approval, and self-follow rejection', async () => {
    const follows: Follow[] = [];
    const targetPrivateUser = Object.assign(new User(), {
      id: userA,
      isActive: true,
      profile: Object.assign(new Profile(), { isPrivate: true }),
    });

    const moduleRef = await Test.createTestingModule({
      providers: [
        FollowsService,
        {
          provide: getRepositoryToken(Follow),
          useValue: {
            findOne: vi.fn(async ({ where }: { where: Record<string, unknown> }) =>
              follows.find((f) =>
                Object.entries(where).every(
                  ([k, v]) => (f as unknown as Record<string, unknown>)[k] === v,
                ),
              ) ?? null,
            ),
            create: vi.fn((d: Partial<Follow>) =>
              Object.assign(new Follow(), { id: randomUUID(), createdAt: new Date(), ...d }),
            ),
            save: vi.fn(async (f: Follow) => {
              const idx = follows.findIndex((x) => x.id === f.id);
              if (idx >= 0) follows[idx] = f;
              else follows.push(f);
              return f;
            }),
            count: vi.fn(async () =>
              follows.filter((f) => f.status === FollowStatus.ACCEPTED).length,
            ),
          },
        },
        {
          provide: getRepositoryToken(User),
          useValue: { findOne: vi.fn(async () => targetPrivateUser) },
        },
        {
          provide: NotificationsService,
          useValue: { createNotification: vi.fn() },
        },
      ],
    }).compile();

    const followsService = moduleRef.get(FollowsService);

    await expect(followsService.followUser(userA, userA)).rejects.toThrow(
      BadRequestException,
    );

    const pending = await followsService.followUser(userB, userA);
    expect(pending.status).toBe(FollowStatus.PENDING);

    // UserB cannot accept their own follow request to UserA
    await expect(
      followsService.acceptFollowRequest(userB, follows[0].id),
    ).rejects.toThrow(ForbiddenException);

    const accepted = await followsService.acceptFollowRequest(
      userA,
      follows[0].id,
    );
    expect(accepted.status).toBe(FollowStatus.ACCEPTED);
  });

  it('enforces bookmark privacy and notification ownership', async () => {
    const notifications: Notification[] = [
      Object.assign(new Notification(), {
        id: '44444444-4444-4444-4444-444444444444',
        recipientId: userA,
        actorId: userB,
        type: NotificationType.POST_LIKE,
        isRead: false,
        createdAt: new Date(),
      }),
    ];

    const notifModule = await Test.createTestingModule({
      providers: [
        NotificationsService,
        {
          provide: getRepositoryToken(Notification),
          useValue: {
            findOne: vi.fn(async ({ where }: { where: Record<string, unknown> }) =>
              notifications.find((n) =>
                Object.entries(where).every(
                  ([k, v]) => (n as unknown as Record<string, unknown>)[k] === v,
                ),
              ) ?? null,
            ),
            save: vi.fn(async (n: Notification) => n),
            create: vi.fn((d: Partial<Notification>) =>
              Object.assign(new Notification(), { id: randomUUID(), ...d }),
            ),
          },
        },
      ],
    }).compile();

    const notifService = notifModule.get(NotificationsService);

    // Self notification skipped
    expect(
      await notifService.createNotification({
        recipientId: userA,
        actorId: userA,
        type: NotificationType.POST_LIKE,
      }),
    ).toBeNull();

    // UserB cannot mark UserA's notification read
    await expect(
      notifService.markAsRead(userB, notifications[0].id),
    ).rejects.toThrow(NotFoundException);

    // Bookmarks deny inaccessible private posts
    const bookmarkModule = await Test.createTestingModule({
      providers: [
        BookmarksService,
        {
          provide: getRepositoryToken(Bookmark),
          useValue: { findOne: vi.fn(), create: vi.fn(), save: vi.fn() },
        },
        {
          provide: getRepositoryToken(Post),
          useValue: {
            findOne: vi.fn(async () =>
              Object.assign(new Post(), {
                id: postId,
                userId: userA,
                visibility: PostVisibility.PRIVATE,
                deletedAt: null,
              }),
            ),
          },
        },
        {
          provide: PostPresenterService,
          useValue: { canViewPost: vi.fn(async () => false) },
        },
      ],
    }).compile();

    const bookmarksService = bookmarkModule.get(BookmarksService);
    await expect(bookmarksService.bookmarkPost(postId, userB)).rejects.toThrow(
      ForbiddenException,
    );
  });
});

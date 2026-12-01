import {
  INestApplication,
  ValidationPipe,
  VersioningType,
} from '@nestjs/common';
import { ConfigModule } from '@nestjs/config';
import { JwtModule } from '@nestjs/jwt';
import { PassportModule } from '@nestjs/passport';
import { Test } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import { randomUUID } from 'node:crypto';
import request from 'supertest';
import { App } from 'supertest/types.js';
import { DataSource } from 'typeorm';
import { AuthController } from '../src/auth/auth.controller.js';
import { AuthService } from '../src/auth/auth.service.js';
import { RefreshToken } from '../src/auth/entities/refresh-token.entity.js';
import { JwtStrategy } from '../src/auth/strategies/jwt.strategy.js';
import { BookmarksController } from '../src/bookmarks/bookmarks.controller.js';
import { BookmarksService } from '../src/bookmarks/bookmarks.service.js';
import { Bookmark } from '../src/bookmarks/entities/bookmark.entity.js';
import { CommentsController } from '../src/comments/comments.controller.js';
import { CommentsService } from '../src/comments/comments.service.js';
import { Comment } from '../src/comments/entities/comment.entity.js';
import { AllExceptionsFilter } from '../src/common/filters/http-exception.filter.js';
import { TransformResponseInterceptor } from '../src/common/interceptors/transform-response.interceptor.js';
import authConfig from '../src/config/auth.config.js';
import mediaConfig from '../src/config/media.config.js';
import { FeedController } from '../src/feed/feed.controller.js';
import { FeedService } from '../src/feed/feed.service.js';
import { Follow } from '../src/follows/entities/follow.entity.js';
import { FollowsController } from '../src/follows/follows.controller.js';
import { FollowsService } from '../src/follows/follows.service.js';
import { Like } from '../src/likes/entities/like.entity.js';
import { LikesController } from '../src/likes/likes.controller.js';
import { LikesService } from '../src/likes/likes.service.js';
import { PostMedia } from '../src/media/entities/post-media.entity.js';
import { MediaService } from '../src/media/media.service.js';
import { Notification } from '../src/notifications/entities/notification.entity.js';
import { NotificationsController } from '../src/notifications/notifications.controller.js';
import { NotificationsService } from '../src/notifications/notifications.service.js';
import { Post, PostVisibility } from '../src/posts/entities/post.entity.js';
import { PostPresenterService } from '../src/posts/post-presenter.service.js';
import { PostsController } from '../src/posts/posts.controller.js';
import { PostsService } from '../src/posts/posts.service.js';
import { UserPostsController } from '../src/posts/user-posts.controller.js';
import { Profile } from '../src/profiles/entities/profile.entity.js';
import { ProfilesController } from '../src/profiles/profiles.controller.js';
import { ProfilesService } from '../src/profiles/profiles.service.js';
import { User } from '../src/users/entities/user.entity.js';
import { UsersController } from '../src/users/users.controller.js';
import { UsersService } from '../src/users/users.service.js';

describe('Social Media Core Workflow (e2e)', () => {
  let app: INestApplication<App>;

  beforeEach(async () => {
    const users: User[] = [];
    const profiles: Profile[] = [];
    const refreshTokens: RefreshToken[] = [];
    const posts: Post[] = [];
    const mediaItems: PostMedia[] = [];
    const likes: Like[] = [];
    const comments: Comment[] = [];
    const follows: Follow[] = [];
    const bookmarks: Bookmark[] = [];
    const notifications: Notification[] = [];

    const hydrateUser = (u: User): User =>
      Object.assign(new User(), u, {
        profile: profiles.find((p) => p.userId === u.id),
      });

    const hydratePost = (p: Post): Post => {
      const author = users.find((u) => u.id === p.userId);
      return Object.assign(new Post(), p, {
        user: author ? hydrateUser(author) : undefined,
        media: mediaItems.filter((m) => m.postId === p.id),
      });
    };

    const userRepo = {
      findOne: vi.fn(async ({ where }: { where: Record<string, unknown> }) => {
        const found = users.find((u) =>
          Object.entries(where).every(
            ([k, v]) => (u as unknown as Record<string, unknown>)[k] === v,
          ),
        );
        return found ? hydrateUser(found) : null;
      }),
      create: vi.fn((d: Partial<User>) =>
        Object.assign(new User(), {
          id: randomUUID(),
          createdAt: new Date(),
          updatedAt: new Date(),
          ...d,
        }),
      ),
      save: vi.fn(async (entity: User) => {
        users.push(entity);
        return entity;
      }),
    };

    const profileRepo = {
      create: vi.fn((d: Partial<Profile>) =>
        Object.assign(new Profile(), {
          id: randomUUID(),
          isPrivate: false,
          updatedAt: new Date(),
          ...d,
        }),
      ),
      save: vi.fn(async (entity: Profile) => {
        const idx = profiles.findIndex((p) => p.id === entity.id);
        if (idx >= 0) profiles[idx] = entity;
        else profiles.push(entity);
        return entity;
      }),
    };

    const tokenRepo = {
      create: vi.fn((d: Partial<RefreshToken>) =>
        Object.assign(new RefreshToken(), { id: randomUUID(), createdAt: new Date(), ...d }),
      ),
      save: vi.fn(async (t: RefreshToken) => {
        refreshTokens.push(t);
        return t;
      }),
    };

    const postRepo = {
      create: vi.fn((d: Partial<Post>) =>
        Object.assign(new Post(), {
          id: randomUUID(),
          deletedAt: null,
          createdAt: new Date(),
          updatedAt: new Date(),
          ...d,
        }),
      ),
      save: vi.fn(async (p: Post) => {
        const idx = posts.findIndex((x) => x.id === p.id);
        if (idx >= 0) posts[idx] = p;
        else posts.push(p);
        return p;
      }),
      findOne: vi.fn(async ({ where }: { where: { id: string } }) => {
        const found = posts.find((p) => p.id === where.id);
        return found ? hydratePost(found) : null;
      }),
      count: vi.fn(async ({ where }: { where: { userId: string } }) =>
        posts.filter((p) => p.userId === where.userId && p.deletedAt === null).length,
      ),
      softDelete: vi.fn(async ({ id }: { id: string }) => {
        const found = posts.find((p) => p.id === id);
        if (found) found.deletedAt = new Date();
      }),
      createQueryBuilder: vi.fn(() => ({
        innerJoinAndSelect: vi.fn().mockReturnThis(),
        leftJoinAndSelect: vi.fn().mockReturnThis(),
        where: vi.fn().mockReturnThis(),
        andWhere: vi.fn().mockReturnThis(),
        orderBy: vi.fn().mockReturnThis(),
        addOrderBy: vi.fn().mockReturnThis(),
        take: vi.fn().mockReturnThis(),
        getMany: vi.fn(async () =>
          posts
            .filter((p) => p.deletedAt === null && p.visibility !== PostVisibility.PRIVATE)
            .map(hydratePost),
        ),
      })),
    };

    const likeRepo = {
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
      find: vi.fn(async ({ where }: { where: { userId: string } }) =>
        likes.filter((l) => l.userId === where.userId),
      ),
      count: vi.fn(async ({ where }: { where: { postId: string } }) =>
        likes.filter((l) => l.postId === where.postId).length,
      ),
      createQueryBuilder: vi.fn(() => ({
        select: vi.fn().mockReturnThis(),
        addSelect: vi.fn().mockReturnThis(),
        where: vi.fn().mockReturnThis(),
        groupBy: vi.fn().mockReturnThis(),
        getRawMany: vi.fn(async () => {
          const counts = new Map<string, number>();
          for (const l of likes) {
            counts.set(l.postId, (counts.get(l.postId) ?? 0) + 1);
          }
          return [...counts.entries()].map(([postId, c]) => ({
            postId,
            count: String(c),
          }));
        }),
      })),
    };

    const commentRepo = {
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
        comments.push(c);
        return c;
      }),
      findOne: vi.fn(async ({ where }: { where: { id: string } }) => {
        const found = comments.find((c) => c.id === where.id);
        if (!found) return null;
        const author = users.find((u) => u.id === found.userId);
        return Object.assign(new Comment(), found, {
          user: author ? hydrateUser(author) : undefined,
        });
      }),
      createQueryBuilder: vi.fn(() => ({
        select: vi.fn().mockReturnThis(),
        addSelect: vi.fn().mockReturnThis(),
        where: vi.fn().mockReturnThis(),
        andWhere: vi.fn().mockReturnThis(),
        groupBy: vi.fn().mockReturnThis(),
        getRawMany: vi.fn(async () => {
          const counts = new Map<string, number>();
          for (const c of comments.filter((x) => x.deletedAt === null)) {
            counts.set(c.postId, (counts.get(c.postId) ?? 0) + 1);
          }
          return [...counts.entries()].map(([postId, c]) => ({
            postId,
            count: String(c),
          }));
        }),
      })),
    };

    const matchesFollowWhere = (
      f: Follow,
      where: Record<string, unknown>,
    ): boolean =>
      Object.entries(where).every(([k, v]) => {
        const val = (f as unknown as Record<string, unknown>)[k];
        if (
          v &&
          typeof v === 'object' &&
          '_value' in (v as Record<string, unknown>)
        ) {
          const arr = (v as { _value?: unknown[] })._value ?? [];
          return arr.includes(val);
        }
        return val === v;
      });

    const followRepo = {
      findOne: vi.fn(async ({ where }: { where: Record<string, unknown> }) =>
        follows.find((f) => matchesFollowWhere(f, where)) ?? null,
      ),
      find: vi.fn(async ({ where }: { where: Record<string, unknown> }) =>
        follows.filter((f) => matchesFollowWhere(f, where)),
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
      remove: vi.fn(async (f: Follow) => {
        const idx = follows.findIndex((x) => x.id === f.id);
        if (idx >= 0) follows.splice(idx, 1);
        return f;
      }),
      delete: vi.fn(async (where: Record<string, unknown>) => {
        for (let i = follows.length - 1; i >= 0; i--) {
          if (matchesFollowWhere(follows[i], where)) {
            follows.splice(i, 1);
          }
        }
        return { affected: 1 };
      }),
      count: vi.fn(async ({ where }: { where: Record<string, unknown> }) =>
        follows.filter((f) => matchesFollowWhere(f, where)).length,
      ),
      findAndCount: vi.fn(async ({ where }: { where: Record<string, unknown> }) => {
        const matched = follows
          .filter((f) => matchesFollowWhere(f, where))
          .map((f) => {
            const follower = users.find((u) => u.id === f.followerId);
            const following = users.find((u) => u.id === f.followingId);
            return Object.assign(new Follow(), f, {
              follower: follower ? hydrateUser(follower) : undefined,
              following: following ? hydrateUser(following) : undefined,
            });
          });
        return [matched, matched.length];
      }),
    };

    const bookmarkRepo = {
      findOne: vi.fn(async ({ where }: { where: { userId: string; postId: string } }) =>
        bookmarks.find((b) => b.userId === where.userId && b.postId === where.postId) ?? null,
      ),
      create: vi.fn((d: Partial<Bookmark>) =>
        Object.assign(new Bookmark(), { id: randomUUID(), createdAt: new Date(), ...d }),
      ),
      save: vi.fn(async (b: Bookmark) => {
        bookmarks.push(b);
        return b;
      }),
      find: vi.fn(async ({ where }: { where: { userId: string } }) =>
        bookmarks.filter((b) => b.userId === where.userId),
      ),
      createQueryBuilder: vi.fn(() => {
        let targetUserId = '';
        return {
          innerJoinAndSelect: vi.fn().mockReturnThis(),
          leftJoinAndSelect: vi.fn().mockReturnThis(),
          where: vi.fn((_sql: string, params: { userId: string }) => {
            targetUserId = params.userId;
            return {
              andWhere: vi.fn().mockReturnThis(),
              orderBy: vi.fn().mockReturnThis(),
              skip: vi.fn().mockReturnThis(),
              take: vi.fn().mockReturnThis(),
              getManyAndCount: vi.fn(async () => {
                const matched = bookmarks
                  .filter((b) => b.userId === targetUserId)
                  .map((b) => {
                    const p = posts.find((x) => x.id === b.postId);
                    return Object.assign(new Bookmark(), b, {
                      post: p ? hydratePost(p) : undefined,
                    });
                  });
                return [matched, matched.length];
              }),
            };
          }),
        };
      }),
    };

    const notificationRepo = {
      findOne: vi.fn(async () => null),
      create: vi.fn((d: Partial<Notification>) =>
        Object.assign(new Notification(), { id: randomUUID(), createdAt: new Date(), ...d }),
      ),
      save: vi.fn(async (n: Notification) => {
        notifications.push(n);
        return n;
      }),
      createQueryBuilder: vi.fn(() => {
        let recipientId = '';
        return {
          leftJoinAndSelect: vi.fn().mockReturnThis(),
          where: vi.fn((_sql: string, params: { userId: string }) => {
            recipientId = params.userId;
            return {
              orderBy: vi.fn().mockReturnThis(),
              skip: vi.fn().mockReturnThis(),
              take: vi.fn().mockReturnThis(),
              getManyAndCount: vi.fn(async () => {
                const matched = notifications
                  .filter((n) => n.recipientId === recipientId)
                  .map((n) => {
                    const actor = users.find((u) => u.id === n.actorId);
                    return Object.assign(new Notification(), n, {
                      actor: actor ? hydrateUser(actor) : undefined,
                    });
                  });
                return [matched, matched.length];
              }),
            };
          }),
        };
      }),
    };

    const dataSource = {
      transaction: vi.fn(
        async (
          cb: (manager: { getRepository: (ent: unknown) => unknown }) => Promise<unknown>,
        ) =>
          cb({
            getRepository: (ent: unknown) => {
              if (ent === User) return userRepo;
              if (ent === Profile) return profileRepo;
              if (ent === RefreshToken) return tokenRepo;
              if (ent === Post) return postRepo;
              throw new Error('Unknown entity');
            },
          }),
      ),
    };

    process.env.JWT_ACCESS_SECRET = 'social-core-e2e-test-secret-32-chars';

    const moduleFixture = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({ isGlobal: true, load: [authConfig, mediaConfig] }),
        PassportModule.register({ defaultStrategy: 'jwt' }),
        JwtModule.register({ secret: process.env.JWT_ACCESS_SECRET }),
      ],
      controllers: [
        AuthController,
        UsersController,
        ProfilesController,
        PostsController,
        FeedController,
        UserPostsController,
        LikesController,
        CommentsController,
        FollowsController,
        BookmarksController,
        NotificationsController,
      ],
      providers: [
        AuthService,
        JwtStrategy,
        UsersService,
        ProfilesService,
        PostsService,
        FeedService,
        PostPresenterService,
        LikesService,
        CommentsService,
        FollowsService,
        BookmarksService,
        NotificationsService,
        { provide: MediaService, useValue: { attachMediaToPost: vi.fn() } },
        { provide: DataSource, useValue: dataSource },
        { provide: getRepositoryToken(User), useValue: userRepo },
        { provide: getRepositoryToken(Profile), useValue: profileRepo },
        { provide: getRepositoryToken(RefreshToken), useValue: tokenRepo },
        { provide: getRepositoryToken(Post), useValue: postRepo },
        { provide: getRepositoryToken(Like), useValue: likeRepo },
        { provide: getRepositoryToken(Comment), useValue: commentRepo },
        { provide: getRepositoryToken(Follow), useValue: followRepo },
        { provide: getRepositoryToken(Bookmark), useValue: bookmarkRepo },
        { provide: getRepositoryToken(Notification), useValue: notificationRepo },
      ],
    }).compile();

    app = moduleFixture.createNestApplication();
    app.setGlobalPrefix('api');
    app.enableVersioning({ type: VersioningType.URI, defaultVersion: '1' });
    app.useGlobalPipes(
      new ValidationPipe({
        whitelist: true,
        forbidNonWhitelisted: true,
        transform: true,
      }),
    );
    app.useGlobalInterceptors(new TransformResponseInterceptor());
    app.useGlobalFilters(new AllExceptionsFilter());
    await app.init();
  });

  afterEach(async () => {
    await app.close();
  });

  it('executes complete multi-user social media E2E workflow with authorization', async () => {
    // 1. Register User A & User B
    const regA = await request(app.getHttpServer())
      .post('/api/v1/auth/register')
      .send({
        fullName: 'User Alpha',
        username: 'user_alpha',
        email: 'alpha@example.com',
        password: 'Password123',
        confirmPassword: 'Password123',
      })
      .expect(201);

    const regB = await request(app.getHttpServer())
      .post('/api/v1/auth/register')
      .send({
        fullName: 'User Beta',
        username: 'user_beta',
        email: 'beta@example.com',
        password: 'Password123',
        confirmPassword: 'Password123',
      })
      .expect(201);

    const tokenA = regA.body.data.accessToken as string;
    const userAId = regA.body.data.user.id as string;
    const tokenB = regB.body.data.accessToken as string;

    // 2. User A creates a public post and a private post
    const publicPostRes = await request(app.getHttpServer())
      .post('/api/v1/posts')
      .set('Authorization', `Bearer ${tokenA}`)
      .send({
        caption: 'Public morning view',
        visibility: PostVisibility.PUBLIC,
      })
      .expect(201);
    const publicPostId = publicPostRes.body.data.id as string;

    const privatePostRes = await request(app.getHttpServer())
      .post('/api/v1/posts')
      .set('Authorization', `Bearer ${tokenA}`)
      .send({
        caption: 'Private draft note',
        visibility: PostVisibility.PRIVATE,
      })
      .expect(201);
    const privatePostId = privatePostRes.body.data.id as string;

    // 3. User B views public post
    const viewed = await request(app.getHttpServer())
      .get(`/api/v1/posts/${publicPostId}`)
      .set('Authorization', `Bearer ${tokenB}`)
      .expect(200);
    expect(viewed.body.data.caption).toBe('Public morning view');

    // 4. User B likes the public post
    const likeRes = await request(app.getHttpServer())
      .post(`/api/v1/posts/${publicPostId}/like`)
      .set('Authorization', `Bearer ${tokenB}`)
      .expect(200);
    expect(likeRes.body.data.likesCount).toBe(1);
    expect(likeRes.body.data.isLikedByMe).toBe(true);

    // 5. User B comments on the post
    const commentRes = await request(app.getHttpServer())
      .post(`/api/v1/posts/${publicPostId}/comments`)
      .set('Authorization', `Bearer ${tokenB}`)
      .send({ content: 'Great framing!' })
      .expect(201);
    expect(commentRes.body.data.content).toBe('Great framing!');

    // 6. User B follows User A
    const followRes = await request(app.getHttpServer())
      .post(`/api/v1/users/${userAId}/follow`)
      .set('Authorization', `Bearer ${tokenB}`)
      .expect(200);
    expect(followRes.body.data.status).toBe('ACCEPTED');

    // 7. User A receives notifications (POST_LIKE, POST_COMMENT, NEW_FOLLOW)
    const notifRes = await request(app.getHttpServer())
      .get('/api/v1/notifications')
      .set('Authorization', `Bearer ${tokenA}`)
      .expect(200);
    expect(notifRes.body.data.items).toHaveLength(3);

    // 8. User A views follower relationship
    const followersRes = await request(app.getHttpServer())
      .get(`/api/v1/users/${userAId}/followers`)
      .set('Authorization', `Bearer ${tokenA}`)
      .expect(200);
    expect(followersRes.body.data.items).toHaveLength(1);
    expect(followersRes.body.data.items[0].username).toBe('user_beta');

    // 9. User B bookmarks the post & retrieves saved posts
    await request(app.getHttpServer())
      .post(`/api/v1/posts/${publicPostId}/bookmark`)
      .set('Authorization', `Bearer ${tokenB}`)
      .expect(200);

    const bookmarksB = await request(app.getHttpServer())
      .get('/api/v1/users/me/bookmarks')
      .set('Authorization', `Bearer ${tokenB}`)
      .expect(200);
    expect(bookmarksB.body.data.items).toHaveLength(1);

    // 10. User A cannot see User B's private bookmarks
    const bookmarksA = await request(app.getHttpServer())
      .get('/api/v1/users/me/bookmarks')
      .set('Authorization', `Bearer ${tokenA}`)
      .expect(200);
    expect(bookmarksA.body.data.items).toHaveLength(0);

    // 11. User B cannot access User A's private post
    await request(app.getHttpServer())
      .get(`/api/v1/posts/${privatePostId}`)
      .set('Authorization', `Bearer ${tokenB}`)
      .expect(403);

    // 12. User B cannot delete User A's post
    await request(app.getHttpServer())
      .delete(`/api/v1/posts/${publicPostId}`)
      .set('Authorization', `Bearer ${tokenB}`)
      .expect(403);

    // 13. Feed & follow-requests routes resolve properly without colliding with /users/:id
    const feedRes = await request(app.getHttpServer())
      .get('/api/v1/feed')
      .set('Authorization', `Bearer ${tokenB}`)
      .expect(200);
    expect(feedRes.body.data.items).toHaveLength(1);
    expect(feedRes.body.data.items[0].id).toBe(publicPostId);

    const requestsRes = await request(app.getHttpServer())
      .get('/api/v1/users/me/follow-requests')
      .set('Authorization', `Bearer ${tokenA}`)
      .expect(200);
    expect(requestsRes.body.data.items).toHaveLength(0);
  });

  it('supports private account follow requests, rejection, re-request, acceptance, and follow-back', async () => {
    const regA = await request(app.getHttpServer())
      .post('/api/v1/auth/register')
      .send({
        fullName: 'Private Owner',
        username: 'private_owner',
        email: 'priv_owner@example.com',
        password: 'Password123',
        confirmPassword: 'Password123',
      })
      .expect(201);

    const regB = await request(app.getHttpServer())
      .post('/api/v1/auth/register')
      .send({
        fullName: 'Requester User',
        username: 'req_user',
        email: 'req_user@example.com',
        password: 'Password123',
        confirmPassword: 'Password123',
      })
      .expect(201);

    const tokenA = regA.body.data.accessToken as string;
    const userAId = regA.body.data.user.id as string;
    const tokenB = regB.body.data.accessToken as string;
    const userBId = regB.body.data.user.id as string;

    // 1. User A switches account to private
    await request(app.getHttpServer())
      .patch('/api/v1/profiles/me')
      .set('Authorization', `Bearer ${tokenA}`)
      .send({ isPrivate: true })
      .expect(200);

    // 2. User B sends follow request -> PENDING
    const req1Res = await request(app.getHttpServer())
      .post(`/api/v1/users/${userAId}/follow`)
      .set('Authorization', `Bearer ${tokenB}`)
      .expect(200);
    expect(req1Res.body.data.status).toBe('PENDING');

    // 3. User A sees pending request with followStatus: NONE
    const incoming1 = await request(app.getHttpServer())
      .get('/api/v1/users/me/follow-requests')
      .set('Authorization', `Bearer ${tokenA}`)
      .expect(200);
    expect(incoming1.body.data.items).toHaveLength(1);
    expect(incoming1.body.data.items[0].followStatus).toBe('NONE');
    const reqId1 = incoming1.body.data.items[0].id as string;

    // 4. User A rejects -> User B can re-request
    await request(app.getHttpServer())
      .post(`/api/v1/users/me/follow-requests/${reqId1}/reject`)
      .set('Authorization', `Bearer ${tokenA}`)
      .expect(200);

    const req2Res = await request(app.getHttpServer())
      .post(`/api/v1/users/${userAId}/follow`)
      .set('Authorization', `Bearer ${tokenB}`)
      .expect(200);
    expect(req2Res.body.data.status).toBe('PENDING');

    const incoming2 = await request(app.getHttpServer())
      .get('/api/v1/users/me/follow-requests')
      .set('Authorization', `Bearer ${tokenA}`)
      .expect(200);
    const reqId2 = incoming2.body.data.items[0].id as string;

    // 5. User A accepts -> response includes followerId and followStatus: NONE
    const acceptRes = await request(app.getHttpServer())
      .post(`/api/v1/users/me/follow-requests/${reqId2}/accept`)
      .set('Authorization', `Bearer ${tokenA}`)
      .expect(200);
    expect(acceptRes.body.data).toMatchObject({
      id: reqId2,
      followerId: userBId,
      status: 'ACCEPTED',
      followStatus: 'NONE',
    });

    // 6. User A sees followsYou: true & followStatus: NONE on User B profile and followers list
    const profileB = await request(app.getHttpServer())
      .get('/api/v1/profiles/req_user')
      .set('Authorization', `Bearer ${tokenA}`)
      .expect(200);
    expect(profileB.body.data.relationship).toEqual({
      followStatus: 'NONE',
      followsYou: true,
    });

    const followersBefore = await request(app.getHttpServer())
      .get(`/api/v1/users/${userAId}/followers`)
      .set('Authorization', `Bearer ${tokenA}`)
      .expect(200);
    expect(followersBefore.body.data.items[0]).toMatchObject({
      userId: userBId,
      followStatus: 'NONE',
      followsYou: true,
    });

    // 7. User A follows User B back
    const followBackRes = await request(app.getHttpServer())
      .post(`/api/v1/users/${userBId}/follow`)
      .set('Authorization', `Bearer ${tokenA}`)
      .expect(200);
    expect(followBackRes.body.data.status).toBe('ACCEPTED');

    const followersAfter = await request(app.getHttpServer())
      .get(`/api/v1/users/${userAId}/followers`)
      .set('Authorization', `Bearer ${tokenA}`)
      .expect(200);
    expect(followersAfter.body.data.items[0]).toMatchObject({
      userId: userBId,
      followStatus: 'ACCEPTED',
      followsYou: true,
    });
  });
});

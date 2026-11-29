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
import { AllExceptionsFilter } from '../src/common/filters/http-exception.filter.js';
import { TransformResponseInterceptor } from '../src/common/interceptors/transform-response.interceptor.js';
import authConfig from '../src/config/auth.config.js';
import { Profile } from '../src/profiles/entities/profile.entity.js';
import { ProfilesController } from '../src/profiles/profiles.controller.js';
import { ProfilesService } from '../src/profiles/profiles.service.js';
import { User } from '../src/users/entities/user.entity.js';
import { UsersController } from '../src/users/users.controller.js';
import { UsersService } from '../src/users/users.service.js';

describe('Auth, Users, and Profiles (e2e)', () => {
  let app: INestApplication<App>;

  beforeEach(async () => {
    const users: User[] = [];
    const profiles: Profile[] = [];
    const refreshTokens: RefreshToken[] = [];

    const userRepo = {
      findOne: vi.fn(async ({ where }: { where: Record<string, unknown> }) => {
        const found = users.find((u) =>
          Object.entries(where).every(
            ([k, v]) => (u as unknown as Record<string, unknown>)[k] === v,
          ),
        );
        if (!found) return null;
        return Object.assign(new User(), found, {
          profile: profiles.find((p) => p.userId === found.id),
        });
      }),
      create: vi.fn((data: Partial<User>) => ({
        id: randomUUID(),
        createdAt: new Date(),
        updatedAt: new Date(),
        ...data,
      })),
      save: vi.fn(async (entity: User) => {
        const idx = users.findIndex((u) => u.id === entity.id);
        if (idx >= 0) users[idx] = entity;
        else users.push(entity);
        return entity;
      }),
      createQueryBuilder: vi.fn(() => {
        let searchPattern = '';
        let loginIdentifier = '';
        let isSearch = false;
        let skipVal = 0;
        let takeVal = 20;

        const builder = {
          addSelect: vi.fn(() => builder),
          leftJoinAndSelect: vi.fn(() => builder),
          where: vi.fn((sql: string, params: Record<string, unknown>) => {
            if (sql.includes('identifier')) {
              loginIdentifier = String(params.identifier);
            }
            return builder;
          }),
          andWhere: vi.fn((_sql: string, params: { pattern?: string }) => {
            isSearch = true;
            searchPattern = (params.pattern ?? '')
              .replace(/%/g, '')
              .toLowerCase();
            return builder;
          }),
          orderBy: vi.fn(() => builder),
          skip: vi.fn((s: number) => {
            skipVal = s;
            return builder;
          }),
          take: vi.fn((t: number) => {
            takeVal = t;
            return builder;
          }),
          getOne: vi.fn(async () => {
            const found = users.find(
              (u) =>
                u.email === loginIdentifier || u.username === loginIdentifier,
            );
            if (!found) return null;
            return Object.assign(new User(), found, {
              profile: profiles.find((p) => p.userId === found.id),
            });
          }),
          getManyAndCount: vi.fn(async () => {
            const matched = users
              .filter((u) => u.isActive)
              .map((u) =>
                Object.assign(new User(), u, {
                  profile: profiles.find((p) => p.userId === u.id),
                }),
              )
              .filter((u) => {
                if (!isSearch || !searchPattern) return true;
                return (
                  u.username.toLowerCase().includes(searchPattern) ||
                  (u.profile?.fullName.toLowerCase().includes(searchPattern) ??
                    false)
                );
              });
            return [matched.slice(skipVal, skipVal + takeVal), matched.length];
          }),
        };
        return builder;
      }),
    };

    const profileRepo = {
      create: vi.fn((data: Partial<Profile>) => ({
        id: randomUUID(),
        bio: null,
        avatarUrl: null,
        coverImageUrl: null,
        website: null,
        location: null,
        updatedAt: new Date(),
        ...data,
      })),
      save: vi.fn(async (entity: Profile) => {
        const idx = profiles.findIndex((p) => p.id === entity.id);
        if (idx >= 0) profiles[idx] = entity;
        else profiles.push(entity);
        return entity;
      }),
    };

    const tokenRepo = {
      findOne: vi.fn(async ({ where }: { where: { tokenHash: string } }) => {
        const found = refreshTokens.find(
          (t) => t.tokenHash === where.tokenHash,
        );
        if (!found) return null;
        const user = users.find((u) => u.id === found.userId);
        return Object.assign(new RefreshToken(), found, {
          user: user
            ? Object.assign(new User(), user, {
                profile: profiles.find((p) => p.userId === user.id),
              })
            : undefined,
        });
      }),
      create: vi.fn((data: Partial<RefreshToken>) => ({
        id: randomUUID(),
        createdAt: new Date(),
        ...data,
      })),
      save: vi.fn(async (entity: RefreshToken) => {
        const idx = refreshTokens.findIndex((t) => t.id === entity.id);
        if (idx >= 0) refreshTokens[idx] = entity;
        else refreshTokens.push(entity);
        return entity;
      }),
      update: vi.fn(
        async (
          criteria: Record<string, unknown>,
          partial: Partial<RefreshToken>,
        ) => {
          for (const token of refreshTokens) {
            const matches = Object.entries(criteria).every(([k, v]) => {
              const val = (token as unknown as Record<string, unknown>)[k];
              if (
                v &&
                typeof v === 'object' &&
                '_type' in (v as Record<string, unknown>)
              ) {
                return val === null;
              }
              return val === v;
            });
            if (matches) {
              Object.assign(token, partial);
            }
          }
        },
      ),
    };

    const dataSource = {
      transaction: vi.fn(
        async (
          cb: (manager: {
            getRepository: (ent: unknown) => unknown;
          }) => Promise<unknown>,
        ) =>
          cb({
            getRepository: (ent: unknown) => {
              if (ent === User) return userRepo;
              if (ent === Profile) return profileRepo;
              if (ent === RefreshToken) return tokenRepo;
              throw new Error('Unknown entity');
            },
          }),
      ),
    };

    process.env.JWT_ACCESS_SECRET = 'e2e-test-access-secret-32-chars-min';

    const moduleFixture = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({ isGlobal: true, load: [authConfig] }),
        PassportModule.register({ defaultStrategy: 'jwt' }),
        JwtModule.register({ secret: process.env.JWT_ACCESS_SECRET }),
      ],
      controllers: [AuthController, UsersController, ProfilesController],
      providers: [
        AuthService,
        JwtStrategy,
        UsersService,
        ProfilesService,
        { provide: DataSource, useValue: dataSource },
        { provide: getRepositoryToken(User), useValue: userRepo },
        { provide: getRepositoryToken(Profile), useValue: profileRepo },
        { provide: getRepositoryToken(RefreshToken), useValue: tokenRepo },
      ],
    }).compile();

    app = moduleFixture.createNestApplication();
    app.setGlobalPrefix('api');
    app.enableVersioning({
      type: VersioningType.URI,
      defaultVersion: '1',
    });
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

  it('executes full auth, token rotation, reuse detection, user search, and profile edit flow', async () => {
    // 1. Invalid registration rejected
    await request(app.getHttpServer())
      .post('/api/v1/auth/register')
      .send({
        fullName: 'A',
        username: 'bad user!',
        email: 'not-an-email',
        password: 'weak',
        confirmPassword: 'weak',
      })
      .expect(400);

    // 2. Successful registration
    const regRes = await request(app.getHttpServer())
      .post('/api/v1/auth/register')
      .send({
        fullName: 'Maya Lin',
        username: 'maya_lin',
        email: 'maya@example.com',
        password: 'Password123',
        confirmPassword: 'Password123',
      })
      .expect(201);

    const { accessToken, refreshToken, user } = regRes.body.data;
    expect(accessToken).toBeTruthy();
    expect(refreshToken).toBeTruthy();
    expect(user.username).toBe('maya_lin');
    expect(user.passwordHash).toBeUndefined();

    // 3. Unauthenticated profile access rejected
    await request(app.getHttpServer())
      .get('/api/v1/profiles/me')
      .expect(401);

    // 4. Authenticated /auth/me succeeds
    const meRes = await request(app.getHttpServer())
      .get('/api/v1/auth/me')
      .set('Authorization', `Bearer ${accessToken}`)
      .expect(200);
    expect(meRes.body.data.email).toBe('maya@example.com');

    // 5. Reject extra fields on PATCH /profiles/me
    await request(app.getHttpServer())
      .patch('/api/v1/profiles/me')
      .set('Authorization', `Bearer ${accessToken}`)
      .send({ userId: '00000000-0000-0000-0000-000000000000' })
      .expect(400);

    // 6. Update own profile
    const patchRes = await request(app.getHttpServer())
      .patch('/api/v1/profiles/me')
      .set('Authorization', `Bearer ${accessToken}`)
      .send({
        fullName: 'Maya Lin Studio',
        bio: 'Visual designer & coffee lover',
        website: 'https://maya.design',
        location: 'Tokyo',
      })
      .expect(200);

    expect(patchRes.body.data.profile.fullName).toBe('Maya Lin Studio');
    expect(patchRes.body.data.profile.location).toBe('Tokyo');

    // 7. Retrieve profile by username & search users
    const byUsername = await request(app.getHttpServer())
      .get('/api/v1/profiles/maya_lin')
      .set('Authorization', `Bearer ${accessToken}`)
      .expect(200);
    expect(byUsername.body.data.profile.website).toBe('https://maya.design');

    const searchRes = await request(app.getHttpServer())
      .get('/api/v1/users/search?q=maya')
      .set('Authorization', `Bearer ${accessToken}`)
      .expect(200);
    expect(searchRes.body.data.items).toHaveLength(1);
    expect(searchRes.body.data.items[0].email).toBeUndefined();

    // 8. Refresh token rotation & reuse detection
    const refreshRes = await request(app.getHttpServer())
      .post('/api/v1/auth/refresh')
      .send({ refreshToken })
      .expect(200);
    expect(refreshRes.body.data.refreshToken).not.toBe(refreshToken);

    // Replay old refresh token -> 401 reuse detection
    await request(app.getHttpServer())
      .post('/api/v1/auth/refresh')
      .send({ refreshToken })
      .expect(401);

    // Subsequent refresh with rotated token must also fail because all sessions were revoked!
    await request(app.getHttpServer())
      .post('/api/v1/auth/refresh')
      .send({ refreshToken: refreshRes.body.data.refreshToken })
      .expect(401);
  });
});

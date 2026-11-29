import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtService } from '@nestjs/jwt';
import { Test } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import * as argon2 from 'argon2';
import { randomUUID } from 'node:crypto';
import { DataSource } from 'typeorm';
import { Profile } from '../profiles/entities/profile.entity.js';
import { User } from '../users/entities/user.entity.js';
import { UsersService } from '../users/users.service.js';
import { AuthService } from './auth.service.js';
import { RefreshToken } from './entities/refresh-token.entity.js';

interface InMemoryStore {
  users: User[];
  profiles: Profile[];
  refreshTokens: RefreshToken[];
}

function createInMemoryHarness() {
  const store: InMemoryStore = {
    users: [],
    profiles: [],
    refreshTokens: [],
  };

  const userRepo = {
    findOne: vi.fn(async ({ where }: { where: Record<string, unknown> }) => {
      const found = store.users.find((u) =>
        Object.entries(where).every(([k, v]) => (u as unknown as Record<string, unknown>)[k] === v),
      );
      if (!found) return null;
      return Object.assign(new User(), found, {
        profile: store.profiles.find((p) => p.userId === found.id),
      });
    }),
    create: vi.fn((data: Partial<User>) => ({
      id: randomUUID(),
      createdAt: new Date(),
      updatedAt: new Date(),
      ...data,
    })),
    save: vi.fn(async (entity: User) => {
      const idx = store.users.findIndex((u) => u.id === entity.id);
      if (idx >= 0) store.users[idx] = entity;
      else store.users.push(entity);
      return entity;
    }),
    createQueryBuilder: vi.fn(() => {
      let identifier = '';
      return {
        addSelect: vi.fn().mockReturnThis(),
        leftJoinAndSelect: vi.fn().mockReturnThis(),
        where: vi.fn((_sql: string, params: { identifier: string }) => {
          identifier = params.identifier;
          return {
            getOne: async () => {
              const found = store.users.find(
                (u) => u.email === identifier || u.username === identifier,
              );
              if (!found) return null;
              return Object.assign(new User(), found, {
                profile: store.profiles.find((p) => p.userId === found.id),
              });
            },
          };
        }),
      };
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
      const idx = store.profiles.findIndex((p) => p.id === entity.id);
      if (idx >= 0) store.profiles[idx] = entity;
      else store.profiles.push(entity);
      return entity;
    }),
  };

  const tokenRepo = {
    findOne: vi.fn(async ({ where }: { where: { tokenHash: string } }) => {
      const found = store.refreshTokens.find(
        (t) => t.tokenHash === where.tokenHash,
      );
      if (!found) return null;
      const user = store.users.find((u) => u.id === found.userId);
      return Object.assign(new RefreshToken(), found, {
        user: user
          ? Object.assign(new User(), user, {
              profile: store.profiles.find((p) => p.userId === user.id),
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
      const idx = store.refreshTokens.findIndex((t) => t.id === entity.id);
      if (idx >= 0) store.refreshTokens[idx] = entity;
      else store.refreshTokens.push(entity);
      return entity;
    }),
    update: vi.fn(
      async (
        criteria: Record<string, unknown>,
        partial: Partial<RefreshToken>,
      ) => {
        for (const token of store.refreshTokens) {
          const matches = Object.entries(criteria).every(([k, v]) => {
            const val = (token as unknown as Record<string, unknown>)[k];
            if (v && typeof v === 'object' && '_type' in (v as Record<string, unknown>)) {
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
      async (cb: (manager: { getRepository: (ent: unknown) => unknown }) => Promise<unknown>) => {
        return cb({
          getRepository: (ent: unknown) => {
            if (ent === User) return userRepo;
            if (ent === Profile) return profileRepo;
            if (ent === RefreshToken) return tokenRepo;
            throw new Error('Unknown entity');
          },
        });
      },
    ),
  };

  return { store, userRepo, profileRepo, tokenRepo, dataSource };
}

describe('AuthService', () => {
  let authService: AuthService;
  let harness: ReturnType<typeof createInMemoryHarness>;

  beforeEach(async () => {
    harness = createInMemoryHarness();

    const moduleRef = await Test.createTestingModule({
      providers: [
        AuthService,
        { provide: DataSource, useValue: harness.dataSource },
        {
          provide: JwtService,
          useValue: new JwtService({ secret: 'test-secret-key-min-32-chars!!' }),
        },
        {
          provide: ConfigService,
          useValue: {
            get: vi.fn((key: string, fallback: unknown) => {
              if (key === 'auth.jwtAccessExpiresIn') return '15m';
              if (key === 'auth.jwtRefreshExpiresInDays') return 7;
              return fallback;
            }),
          },
        },
        {
          provide: UsersService,
          useValue: {
            getCurrentUser: vi.fn(async (id: string) => {
              const user = harness.store.users.find((u) => u.id === id);
              return user;
            }),
          },
        },
        { provide: getRepositoryToken(User), useValue: harness.userRepo },
        {
          provide: getRepositoryToken(RefreshToken),
          useValue: harness.tokenRepo,
        },
      ],
    }).compile();

    authService = moduleRef.get(AuthService);
  });

  it('registers user and creates profile without leaking passwordHash', async () => {
    const result = await authService.register({
      fullName: 'Alex Rivera',
      username: 'Alex_Rivera',
      email: 'ALEX@Example.com',
      password: 'Password123',
      confirmPassword: 'Password123',
    });

    expect(result.accessToken).toBeTruthy();
    expect(result.refreshToken).toBeTruthy();
    expect(result.user.email).toBe('alex@example.com');
    expect(result.user.username).toBe('alex_rivera');
    expect(result.user.profile?.fullName).toBe('Alex Rivera');
    expect((result.user as unknown as Record<string, unknown>).passwordHash).toBeUndefined();
    expect(harness.store.refreshTokens).toHaveLength(1);
    expect(harness.store.refreshTokens[0].tokenHash).not.toBe(result.refreshToken);
  });

  it('rejects duplicate email registration', async () => {
    await authService.register({
      fullName: 'Alex Rivera',
      username: 'alex_1',
      email: 'alex@example.com',
      password: 'Password123',
      confirmPassword: 'Password123',
    });

    await expect(
      authService.register({
        fullName: 'Alex Two',
        username: 'alex_2',
        email: 'ALEX@example.com',
        password: 'Password123',
        confirmPassword: 'Password123',
      }),
    ).rejects.toThrow(ConflictException);
  });

  it('rejects duplicate username registration', async () => {
    await authService.register({
      fullName: 'Alex Rivera',
      username: 'alex_r',
      email: 'alex1@example.com',
      password: 'Password123',
      confirmPassword: 'Password123',
    });

    await expect(
      authService.register({
        fullName: 'Alex Two',
        username: 'ALEX_R',
        email: 'alex2@example.com',
        password: 'Password123',
        confirmPassword: 'Password123',
      }),
    ).rejects.toThrow(ConflictException);
  });

  it('rejects registration when passwords do not match', async () => {
    await expect(
      authService.register({
        fullName: 'Alex',
        username: 'alex_mismatch',
        email: 'alex@example.com',
        password: 'Password123',
        confirmPassword: 'Different123',
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('logs in using email or username and rejects invalid password or inactive user', async () => {
    await authService.register({
      fullName: 'Alex Rivera',
      username: 'alex_r',
      email: 'alex@example.com',
      password: 'Password123',
      confirmPassword: 'Password123',
    });

    const emailLogin = await authService.login({
      identifier: 'alex@example.com',
      password: 'Password123',
    });
    expect(emailLogin.user.username).toBe('alex_r');

    const usernameLogin = await authService.login({
      identifier: 'ALEX_R',
      password: 'Password123',
    });
    expect(usernameLogin.user.email).toBe('alex@example.com');

    await expect(
      authService.login({
        identifier: 'alex@example.com',
        password: 'WrongPassword1',
      }),
    ).rejects.toThrow(UnauthorizedException);

    harness.store.users[0].isActive = false;
    await expect(
      authService.login({
        identifier: 'alex@example.com',
        password: 'Password123',
      }),
    ).rejects.toThrow(ForbiddenException);
  });

  it('rotates refresh token and revokes all sessions on reuse detection', async () => {
    const registered = await authService.register({
      fullName: 'Alex Rivera',
      username: 'alex_r',
      email: 'alex@example.com',
      password: 'Password123',
      confirmPassword: 'Password123',
    });

    const rotated = await authService.refresh({
      refreshToken: registered.refreshToken,
    });

    expect(rotated.refreshToken).not.toBe(registered.refreshToken);
    expect(harness.store.refreshTokens[0].revokedAt).not.toBeNull();
    expect(harness.store.refreshTokens[0].replacedByTokenId).toBe(
      harness.store.refreshTokens[1].id,
    );

    // Replay the old token -> reuse detection must revoke ALL active sessions
    await expect(
      authService.refresh({ refreshToken: registered.refreshToken }),
    ).rejects.toThrow(UnauthorizedException);

    expect(harness.store.refreshTokens.every((t) => t.revokedAt !== null)).toBe(
      true,
    );
  });

  it('supports logout and logout-all token revocation', async () => {
    const session1 = await authService.register({
      fullName: 'Alex Rivera',
      username: 'alex_r',
      email: 'alex@example.com',
      password: 'Password123',
      confirmPassword: 'Password123',
    });

    const session2 = await authService.login({
      identifier: 'alex_r',
      password: 'Password123',
    });

    await authService.logout(session1.user.id, {
      refreshToken: session1.refreshToken,
    });

    const activeAfterLogout = harness.store.refreshTokens.filter(
      (t) => t.revokedAt === null,
    );
    expect(activeAfterLogout).toHaveLength(1);

    await authService.logoutAll(session2.user.id);
    const activeAfterLogoutAll = harness.store.refreshTokens.filter(
      (t) => t.revokedAt === null,
    );
    expect(activeAfterLogoutAll).toHaveLength(0);
    expect(await argon2.verify(harness.store.users[0].passwordHash, 'Password123')).toBe(
      true,
    );
  });
});

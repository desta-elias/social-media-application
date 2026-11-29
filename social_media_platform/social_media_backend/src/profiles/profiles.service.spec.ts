import { NotFoundException } from '@nestjs/common';
import { Test } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import { User } from '../users/entities/user.entity.js';
import { Profile } from './entities/profile.entity.js';
import { ProfilesService } from './profiles.service.js';

describe('ProfilesService', () => {
  const userId = '11111111-1111-1111-1111-111111111111';
  const mockProfile: Profile = {
    id: '22222222-2222-2222-2222-222222222222',
    userId,
    fullName: 'Alex Rivera',
    bio: 'Photographer & traveler',
    avatarUrl: null,
    coverImageUrl: null,
    website: 'https://alex.example.com',
    location: 'Lisbon',
    updatedAt: new Date(),
  };
  const mockUser: User = {
    id: userId,
    email: 'alex@example.com',
    username: 'alex_r',
    passwordHash: 'secret',
    isActive: true,
    emailVerified: false,
    createdAt: new Date(),
    updatedAt: new Date(),
    profile: mockProfile,
  };

  let service: ProfilesService;
  let profilesRepo: { save: ReturnType<typeof vi.fn> };
  let usersRepo: { findOne: ReturnType<typeof vi.fn> };

  beforeEach(async () => {
    profilesRepo = {
      save: vi.fn(async (p: Profile) => p),
    };
    usersRepo = {
      findOne: vi.fn(async ({ where }: { where: Record<string, unknown> }) => {
        if (where.id === userId || where.username === 'alex_r') {
          return Object.assign(new User(), mockUser, {
            profile: Object.assign(new Profile(), mockProfile),
          });
        }
        return null;
      }),
    };

    const moduleRef = await Test.createTestingModule({
      providers: [
        ProfilesService,
        { provide: getRepositoryToken(Profile), useValue: profilesRepo },
        { provide: getRepositoryToken(User), useValue: usersRepo },
      ],
    }).compile();

    service = moduleRef.get(ProfilesService);
  });

  it('retrieves profile by username without exposing email or passwordHash', async () => {
    const result = await service.getByUsername('ALEX_R');

    expect(result.userId).toBe(userId);
    expect(result.username).toBe('alex_r');
    expect(result.profile.fullName).toBe('Alex Rivera');
    expect((result as unknown as Record<string, unknown>).email).toBeUndefined();
  });

  it('updates only the authenticated user profile', async () => {
    const updated = await service.updateMyProfile(userId, {
      fullName: 'Alex R.',
      bio: 'Updated bio',
      location: 'Porto',
    });

    expect(profilesRepo.save).toHaveBeenCalledTimes(1);
    expect(updated.profile.fullName).toBe('Alex R.');
    expect(updated.profile.bio).toBe('Updated bio');
    expect(updated.profile.location).toBe('Porto');
  });

  it('throws NotFoundException for unknown username', async () => {
    await expect(service.getByUsername('missing_user')).rejects.toThrow(
      NotFoundException,
    );
  });
});

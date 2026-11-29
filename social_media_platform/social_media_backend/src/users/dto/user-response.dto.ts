import type { Profile } from '../../profiles/entities/profile.entity.js';
import type { User } from '../entities/user.entity.js';

export interface ProfileSummaryDto {
  id: string;
  userId: string;
  fullName: string;
  bio: string | null;
  avatarUrl: string | null;
  coverImageUrl: string | null;
  website: string | null;
  location: string | null;
  isPrivate: boolean;
  updatedAt: Date;
}

export interface PublicUserDto {
  id: string;
  username: string;
  isActive: boolean;
  createdAt: Date;
  profile: ProfileSummaryDto | null;
}

export interface PrivateUserDto extends PublicUserDto {
  email: string;
  emailVerified: boolean;
  updatedAt: Date;
}

export function serializeProfile(
  profile?: Profile | null,
): ProfileSummaryDto | null {
  if (!profile) {
    return null;
  }

  return {
    id: profile.id,
    userId: profile.userId,
    fullName: profile.fullName,
    bio: profile.bio ?? null,
    avatarUrl: profile.avatarUrl ?? null,
    coverImageUrl: profile.coverImageUrl ?? null,
    website: profile.website ?? null,
    location: profile.location ?? null,
    isPrivate: profile.isPrivate ?? false,
    updatedAt: profile.updatedAt,
  };
}

export function serializePublicUser(user: User): PublicUserDto {
  return {
    id: user.id,
    username: user.username,
    isActive: user.isActive,
    createdAt: user.createdAt,
    profile: serializeProfile(user.profile),
  };
}

export function serializePrivateUser(user: User): PrivateUserDto {
  return {
    ...serializePublicUser(user),
    email: user.email,
    emailVerified: user.emailVerified,
    updatedAt: user.updatedAt,
  };
}

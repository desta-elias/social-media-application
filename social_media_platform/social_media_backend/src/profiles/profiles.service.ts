import { Injectable, NotFoundException, Optional } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { Follow, FollowStatus } from '../follows/entities/follow.entity.js';
import { Post } from '../posts/entities/post.entity.js';
import {
  type ProfileSummaryDto,
  serializeProfile,
} from '../users/dto/user-response.dto.js';
import { User } from '../users/entities/user.entity.js';
import { UpdateProfileDto } from './dto/update-profile.dto.js';
import { Profile } from './entities/profile.entity.js';

export type ProfileFollowStatus = 'NONE' | 'PENDING' | 'ACCEPTED';

export interface ProfileWithUserDto {
  userId: string;
  username: string;
  profile: ProfileSummaryDto;
  stats: {
    postsCount: number;
    followersCount: number;
    followingCount: number;
  };
  relationship: {
    followStatus: ProfileFollowStatus;
    followsYou: boolean;
  };
}

@Injectable()
export class ProfilesService {
  constructor(
    @InjectRepository(Profile)
    private readonly profilesRepository: Repository<Profile>,
    @InjectRepository(User)
    private readonly usersRepository: Repository<User>,
    @Optional()
    @InjectRepository(Post)
    private readonly postsRepository?: Repository<Post>,
    @Optional()
    @InjectRepository(Follow)
    private readonly followsRepository?: Repository<Follow>,
  ) {}

  async getMyProfile(userId: string): Promise<ProfileWithUserDto> {
    const user = await this.usersRepository.findOne({
      where: { id: userId },
      relations: { profile: true },
    });

    if (!user || !user.profile) {
      throw new NotFoundException('Profile not found');
    }

    return this.toProfileResponse(user, user.profile, userId);
  }

  async getByUsername(
    rawUsername: string,
    viewerUserId?: string,
  ): Promise<ProfileWithUserDto> {
    const username = rawUsername.trim().toLowerCase();
    const user = await this.usersRepository.findOne({
      where: { username, isActive: true },
      relations: { profile: true },
    });

    if (!user || !user.profile) {
      throw new NotFoundException('Profile not found');
    }

    return this.toProfileResponse(user, user.profile, viewerUserId);
  }

  async updateMyProfile(
    userId: string,
    dto: UpdateProfileDto,
  ): Promise<ProfileWithUserDto> {
    const user = await this.usersRepository.findOne({
      where: { id: userId, isActive: true },
      relations: { profile: true },
    });

    if (!user || !user.profile) {
      throw new NotFoundException('Profile not found');
    }

    const profile = user.profile;

    if (dto.fullName !== undefined) profile.fullName = dto.fullName;
    if (dto.bio !== undefined) profile.bio = dto.bio;
    if (dto.avatarUrl !== undefined) profile.avatarUrl = dto.avatarUrl;
    if (dto.coverImageUrl !== undefined)
      profile.coverImageUrl = dto.coverImageUrl;
    if (dto.website !== undefined) profile.website = dto.website;
    if (dto.location !== undefined) profile.location = dto.location;
    if (dto.isPrivate !== undefined) profile.isPrivate = dto.isPrivate;

    const savedProfile = await this.profilesRepository.save(profile);
    return this.toProfileResponse(user, savedProfile, userId);
  }

  private async toProfileResponse(
    user: User,
    profile: Profile,
    viewerUserId?: string,
  ): Promise<ProfileWithUserDto> {
    const [postsCount, followersCount, followingCount] = await Promise.all([
      this.postsRepository
        ? this.postsRepository.count({ where: { userId: user.id } })
        : Promise.resolve(0),
      this.followsRepository
        ? this.followsRepository.count({
            where: { followingId: user.id, status: FollowStatus.ACCEPTED },
          })
        : Promise.resolve(0),
      this.followsRepository
        ? this.followsRepository.count({
            where: { followerId: user.id, status: FollowStatus.ACCEPTED },
          })
        : Promise.resolve(0),
    ]);

    let followStatus: ProfileFollowStatus = 'NONE';
    let followsYou = false;

    if (this.followsRepository && viewerUserId && viewerUserId !== user.id) {
      const [outgoing, incoming] = await Promise.all([
        this.followsRepository.findOne({
          where: { followerId: viewerUserId, followingId: user.id },
        }),
        this.followsRepository.findOne({
          where: {
            followerId: user.id,
            followingId: viewerUserId,
            status: FollowStatus.ACCEPTED,
          },
        }),
      ]);
      if (outgoing) {
        followStatus = outgoing.status;
      }
      followsYou = incoming !== null;
    }

    return {
      userId: user.id,
      username: user.username,
      profile: serializeProfile(profile)!,
      stats: {
        postsCount,
        followersCount,
        followingCount,
      },
      relationship: {
        followStatus,
        followsYou,
      },
    };
  }
}

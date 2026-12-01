import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, Repository } from 'typeorm';
import { NotificationType } from '../notifications/entities/notification.entity.js';
import { NotificationsService } from '../notifications/notifications.service.js';
import { PostPaginationDto } from '../posts/dto/post-query.dto.js';
import { User } from '../users/entities/user.entity.js';
import { Follow, FollowStatus } from './entities/follow.entity.js';

export type RelationshipFollowStatus = 'NONE' | 'PENDING' | 'ACCEPTED';

@Injectable()
export class FollowsService {
  constructor(
    @InjectRepository(Follow)
    private readonly followsRepository: Repository<Follow>,
    @InjectRepository(User)
    private readonly usersRepository: Repository<User>,
    private readonly notificationsService: NotificationsService,
  ) {}

  async followUser(followerId: string, targetUserId: string) {
    if (followerId === targetUserId) {
      throw new BadRequestException('You cannot follow yourself');
    }

    const targetUser = await this.usersRepository.findOne({
      where: { id: targetUserId, isActive: true },
      relations: { profile: true },
    });

    if (!targetUser) {
      throw new NotFoundException('User not found');
    }

    let existing = await this.followsRepository.findOne({
      where: { followerId, followingId: targetUserId },
    });

    if (!existing) {
      const isPrivate = targetUser.profile?.isPrivate ?? false;
      const status = isPrivate ? FollowStatus.PENDING : FollowStatus.ACCEPTED;

      existing = this.followsRepository.create({
        followerId,
        followingId: targetUserId,
        status,
      });
      await this.followsRepository.save(existing);

      await this.notificationsService.createNotification({
        recipientId: targetUserId,
        actorId: followerId,
        type: isPrivate
          ? NotificationType.FOLLOW_REQUEST
          : NotificationType.NEW_FOLLOW,
        entityId: existing.id,
        message: isPrivate
          ? 'requested to follow you'
          : 'started following you',
      });
    }

    const counts = await this.getCounts(targetUserId);
    return {
      followingUserId: targetUserId,
      status: existing.status,
      ...counts,
    };
  }

  async unfollowUser(followerId: string, targetUserId: string) {
    if (followerId === targetUserId) {
      throw new BadRequestException('You cannot unfollow yourself');
    }

    const targetUser = await this.usersRepository.findOne({
      where: { id: targetUserId, isActive: true },
    });
    if (!targetUser) {
      throw new NotFoundException('User not found');
    }

    await this.followsRepository.delete({
      followerId,
      followingId: targetUserId,
    });

    const counts = await this.getCounts(targetUserId);
    return {
      followingUserId: targetUserId,
      status: 'NONE',
      ...counts,
    };
  }

  async listIncomingRequests(userId: string, query: PostPaginationDto) {
    const page = query.page ?? 1;
    const limit = query.limit ?? 20;

    const [requests, total] = await this.followsRepository.findAndCount({
      where: {
        followingId: userId,
        status: FollowStatus.PENDING,
      },
      relations: {
        follower: { profile: true },
      },
      order: { createdAt: 'DESC' },
      skip: (page - 1) * limit,
      take: limit,
    });

    const requesterIds = requests.map((req) => req.followerId);
    const { outgoingStatusMap } = await this.getRelationshipMaps(
      userId,
      requesterIds,
    );

    return {
      items: requests.map((req) => ({
        id: req.id,
        followerId: req.followerId,
        status: req.status,
        followStatus: outgoingStatusMap.get(req.followerId) ?? 'NONE',
        createdAt: req.createdAt,
        follower: {
          id: req.follower?.id ?? req.followerId,
          username: req.follower?.username ?? 'unknown',
          fullName:
            req.follower?.profile?.fullName ??
            req.follower?.username ??
            'User',
          avatarUrl: req.follower?.profile?.avatarUrl ?? null,
        },
      })),
      meta: {
        page,
        limit,
        total,
        totalPages: Math.max(1, Math.ceil(total / limit)),
      },
    };
  }

  async acceptFollowRequest(userId: string, requestId: string) {
    const request = await this.followsRepository.findOne({
      where: { id: requestId },
    });

    if (!request) {
      throw new NotFoundException('Follow request not found');
    }

    if (request.followingId !== userId) {
      throw new ForbiddenException(
        'Only the target account owner can accept this follow request',
      );
    }

    if (request.status === FollowStatus.PENDING) {
      request.status = FollowStatus.ACCEPTED;
      await this.followsRepository.save(request);

      await this.notificationsService.createNotification({
        recipientId: request.followerId,
        actorId: userId,
        type: NotificationType.FOLLOW_REQUEST_ACCEPTED,
        entityId: request.id,
        message: 'accepted your follow request',
      });
    }

    const reverseFollow = await this.followsRepository.findOne({
      where: { followerId: userId, followingId: request.followerId },
    });

    return {
      id: request.id,
      followerId: request.followerId,
      status: request.status,
      followStatus: (reverseFollow?.status ?? 'NONE') as RelationshipFollowStatus,
    };
  }

  async rejectFollowRequest(userId: string, requestId: string) {
    const request = await this.followsRepository.findOne({
      where: { id: requestId },
    });

    if (!request) {
      throw new NotFoundException('Follow request not found');
    }

    if (request.followingId !== userId) {
      throw new ForbiddenException(
        'Only the target account owner can reject this follow request',
      );
    }

    await this.followsRepository.remove(request);
    return {
      id: requestId,
      rejected: true,
    };
  }

  async listFollowers(
    targetUserId: string,
    viewerId: string,
    query: PostPaginationDto,
  ) {
    await this.ensureCanViewFollowList(targetUserId, viewerId);

    const page = query.page ?? 1;
    const limit = query.limit ?? 20;

    const [items, total] = await this.followsRepository.findAndCount({
      where: {
        followingId: targetUserId,
        status: FollowStatus.ACCEPTED,
      },
      relations: {
        follower: { profile: true },
      },
      order: { createdAt: 'DESC' },
      skip: (page - 1) * limit,
      take: limit,
    });

    const userIds = items.map((f) => f.followerId);
    const { outgoingStatusMap, incomingAcceptedSet } =
      await this.getRelationshipMaps(viewerId, userIds);

    return {
      items: items.map((f) => ({
        userId: f.followerId,
        username: f.follower?.username ?? 'unknown',
        fullName:
          f.follower?.profile?.fullName ?? f.follower?.username ?? 'User',
        avatarUrl: f.follower?.profile?.avatarUrl ?? null,
        followedAt: f.createdAt,
        followStatus:
          f.followerId === viewerId
            ? ('NONE' as RelationshipFollowStatus)
            : (outgoingStatusMap.get(f.followerId) ?? 'NONE'),
        followsYou:
          f.followerId !== viewerId && incomingAcceptedSet.has(f.followerId),
      })),
      meta: {
        page,
        limit,
        total,
        totalPages: Math.max(1, Math.ceil(total / limit)),
      },
    };
  }

  async listFollowing(
    targetUserId: string,
    viewerId: string,
    query: PostPaginationDto,
  ) {
    await this.ensureCanViewFollowList(targetUserId, viewerId);

    const page = query.page ?? 1;
    const limit = query.limit ?? 20;

    const [items, total] = await this.followsRepository.findAndCount({
      where: {
        followerId: targetUserId,
        status: FollowStatus.ACCEPTED,
      },
      relations: {
        following: { profile: true },
      },
      order: { createdAt: 'DESC' },
      skip: (page - 1) * limit,
      take: limit,
    });

    const userIds = items.map((f) => f.followingId);
    const { outgoingStatusMap, incomingAcceptedSet } =
      await this.getRelationshipMaps(viewerId, userIds);

    return {
      items: items.map((f) => ({
        userId: f.followingId,
        username: f.following?.username ?? 'unknown',
        fullName:
          f.following?.profile?.fullName ?? f.following?.username ?? 'User',
        avatarUrl: f.following?.profile?.avatarUrl ?? null,
        followedAt: f.createdAt,
        followStatus:
          f.followingId === viewerId
            ? ('NONE' as RelationshipFollowStatus)
            : (outgoingStatusMap.get(f.followingId) ?? 'NONE'),
        followsYou:
          f.followingId !== viewerId && incomingAcceptedSet.has(f.followingId),
      })),
      meta: {
        page,
        limit,
        total,
        totalPages: Math.max(1, Math.ceil(total / limit)),
      },
    };
  }

  private async getRelationshipMaps(
    viewerId: string,
    targetUserIds: string[],
  ): Promise<{
    outgoingStatusMap: Map<string, RelationshipFollowStatus>;
    incomingAcceptedSet: Set<string>;
  }> {
    const outgoingStatusMap = new Map<string, RelationshipFollowStatus>();
    const incomingAcceptedSet = new Set<string>();

    const uniqueTargetIds = [
      ...new Set(targetUserIds.filter((id) => id && id !== viewerId)),
    ];
    if (
      uniqueTargetIds.length === 0 ||
      typeof this.followsRepository.find !== 'function'
    ) {
      return { outgoingStatusMap, incomingAcceptedSet };
    }

    const [outgoingRows, incomingRows] = await Promise.all([
      this.followsRepository.find({
        where: {
          followerId: viewerId,
          followingId: In(uniqueTargetIds),
        },
      }),
      this.followsRepository.find({
        where: {
          followerId: In(uniqueTargetIds),
          followingId: viewerId,
          status: FollowStatus.ACCEPTED,
        },
      }),
    ]);

    for (const row of outgoingRows) {
      outgoingStatusMap.set(row.followingId, row.status);
    }
    for (const row of incomingRows) {
      incomingAcceptedSet.add(row.followerId);
    }

    return { outgoingStatusMap, incomingAcceptedSet };
  }

  async getCounts(userId: string) {
    const [followersCount, followingCount] = await Promise.all([
      this.followsRepository.count({
        where: { followingId: userId, status: FollowStatus.ACCEPTED },
      }),
      this.followsRepository.count({
        where: { followerId: userId, status: FollowStatus.ACCEPTED },
      }),
    ]);

    return { followersCount, followingCount };
  }

  private async ensureCanViewFollowList(
    targetUserId: string,
    viewerId: string,
  ): Promise<void> {
    const targetUser = await this.usersRepository.findOne({
      where: { id: targetUserId, isActive: true },
      relations: { profile: true },
    });

    if (!targetUser) {
      throw new NotFoundException('User not found');
    }

    if (targetUserId === viewerId || !(targetUser.profile?.isPrivate ?? false)) {
      return;
    }

    const follow = await this.followsRepository.findOne({
      where: {
        followerId: viewerId,
        followingId: targetUserId,
        status: FollowStatus.ACCEPTED,
      },
    });

    if (!follow) {
      throw new ForbiddenException(
        'This account is private. Follow approval is required.',
      );
    }
  }
}

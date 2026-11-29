import { BadRequestException, Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Brackets, Repository } from 'typeorm';
import { FollowStatus } from '../follows/entities/follow.entity.js';
import { FeedCursorQueryDto } from '../posts/dto/post-query.dto.js';
import type { PostResponseDto } from '../posts/dto/post-response.dto.js';
import { Post, PostVisibility } from '../posts/entities/post.entity.js';
import { PostPresenterService } from '../posts/post-presenter.service.js';

interface FeedCursorPayload {
  createdAt: string;
  id: string;
}

export interface FeedResponseDto {
  items: PostResponseDto[];
  nextCursor: string | null;
  hasMore: boolean;
}

@Injectable()
export class FeedService {
  constructor(
    @InjectRepository(Post)
    private readonly postsRepository: Repository<Post>,
    private readonly presenter: PostPresenterService,
  ) {}

  async getFeed(
    viewerId: string,
    query: FeedCursorQueryDto,
  ): Promise<FeedResponseDto> {
    const limit = query.limit ?? 15;
    const cursor = query.cursor ? this.decodeCursor(query.cursor) : null;

    const qb = this.postsRepository
      .createQueryBuilder('post')
      .innerJoinAndSelect('post.user', 'author')
      .leftJoinAndSelect('author.profile', 'profile')
      .leftJoinAndSelect('post.media', 'media')
      .where('post.deletedAt IS NULL')
      .andWhere('author.isActive = :isActive', { isActive: true })
      .andWhere(
        new Brackets((visibilityQb) => {
          visibilityQb
            .where('post.userId = :viewerId', { viewerId })
            .orWhere(
              '(post.visibility = :publicVis AND COALESCE(profile.isPrivate, false) = false)',
              { publicVis: PostVisibility.PUBLIC },
            )
            .orWhere(
              `(post.visibility IN (:...followerVisibilities) AND EXISTS (
                SELECT 1 FROM follows f
                WHERE f.follower_id = :viewerId
                  AND f.following_id = post.user_id
                  AND f.status = :acceptedStatus
              ))`,
              {
                followerVisibilities: [
                  PostVisibility.PUBLIC,
                  PostVisibility.FOLLOWERS,
                ],
                acceptedStatus: FollowStatus.ACCEPTED,
              },
            );
        }),
      );

    if (cursor) {
      qb.andWhere(
        '(post.createdAt < :cursorDate OR (post.createdAt = :cursorDate AND post.id < :cursorId))',
        {
          cursorDate: new Date(cursor.createdAt),
          cursorId: cursor.id,
        },
      );
    }

    qb.orderBy('post.createdAt', 'DESC')
      .addOrderBy('post.id', 'DESC')
      .take(limit + 1);

    const rows = await qb.getMany();
    const hasMore = rows.length > limit;
    const pageRows = hasMore ? rows.slice(0, limit) : rows;
    const items = await this.presenter.hydratePosts(pageRows, viewerId);

    const lastItem = pageRows[pageRows.length - 1];
    const nextCursor =
      hasMore && lastItem
        ? this.encodeCursor({
            createdAt: lastItem.createdAt.toISOString(),
            id: lastItem.id,
          })
        : null;

    return {
      items,
      nextCursor,
      hasMore,
    };
  }

  private encodeCursor(payload: FeedCursorPayload): string {
    return Buffer.from(JSON.stringify(payload), 'utf8').toString('base64url');
  }

  private decodeCursor(raw: string): FeedCursorPayload {
    try {
      const parsed = JSON.parse(
        Buffer.from(raw, 'base64url').toString('utf8'),
      ) as Partial<FeedCursorPayload>;
      if (
        !parsed.createdAt ||
        !parsed.id ||
        Number.isNaN(Date.parse(parsed.createdAt))
      ) {
        throw new Error('Invalid cursor');
      }
      return { createdAt: parsed.createdAt, id: parsed.id };
    } catch {
      throw new BadRequestException('Invalid feed pagination cursor');
    }
  }
}

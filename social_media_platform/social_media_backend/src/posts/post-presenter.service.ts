import { Injectable } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, Repository } from 'typeorm';
import { Bookmark } from '../bookmarks/entities/bookmark.entity.js';
import { Comment } from '../comments/entities/comment.entity.js';
import { Follow, FollowStatus } from '../follows/entities/follow.entity.js';
import { Like } from '../likes/entities/like.entity.js';
import { serializeMedia } from '../media/media.service.js';
import type { PostResponseDto } from './dto/post-response.dto.js';
import { Post, PostVisibility } from './entities/post.entity.js';

@Injectable()
export class PostPresenterService {
  constructor(
    @InjectRepository(Like)
    private readonly likesRepository: Repository<Like>,
    @InjectRepository(Comment)
    private readonly commentsRepository: Repository<Comment>,
    @InjectRepository(Bookmark)
    private readonly bookmarksRepository: Repository<Bookmark>,
    @InjectRepository(Follow)
    private readonly followsRepository: Repository<Follow>,
  ) {}

  async canViewPost(post: Post, viewerId: string): Promise<boolean> {
    if (post.deletedAt !== null) {
      return false;
    }

    if (post.userId === viewerId) {
      return true;
    }

    if (post.visibility === PostVisibility.PRIVATE) {
      return false;
    }

    const authorIsPrivate = post.user?.profile?.isPrivate ?? false;
    if (post.visibility === PostVisibility.FOLLOWERS || authorIsPrivate) {
      const follow = await this.followsRepository.findOne({
        where: {
          followerId: viewerId,
          followingId: post.userId,
          status: FollowStatus.ACCEPTED,
        },
      });
      return follow !== null;
    }

    return true;
  }

  async hydratePosts(
    posts: Post[],
    viewerId: string,
  ): Promise<PostResponseDto[]> {
    if (posts.length === 0) {
      return [];
    }

    const postIds = posts.map((p) => p.id);

    const [likeCountsRaw, commentCountsRaw, viewerLikes, viewerBookmarks] =
      await Promise.all([
        this.likesRepository
          .createQueryBuilder('like')
          .select('like.postId', 'postId')
          .addSelect('COUNT(*)', 'count')
          .where('like.postId IN (:...postIds)', { postIds })
          .groupBy('like.postId')
          .getRawMany<{ postId: string; count: string }>(),
        this.commentsRepository
          .createQueryBuilder('comment')
          .select('comment.postId', 'postId')
          .addSelect('COUNT(*)', 'count')
          .where('comment.postId IN (:...postIds)', { postIds })
          .andWhere('comment.deletedAt IS NULL')
          .groupBy('comment.postId')
          .getRawMany<{ postId: string; count: string }>(),
        this.likesRepository.find({
          where: { userId: viewerId, postId: In(postIds) },
          select: { postId: true },
        }),
        this.bookmarksRepository.find({
          where: { userId: viewerId, postId: In(postIds) },
          select: { postId: true },
        }),
      ]);

    const likesMap = new Map(
      likeCountsRaw.map((row) => [row.postId, parseInt(row.count, 10)]),
    );
    const commentsMap = new Map(
      commentCountsRaw.map((row) => [row.postId, parseInt(row.count, 10)]),
    );
    const likedSet = new Set(viewerLikes.map((l) => l.postId));
    const bookmarkedSet = new Set(viewerBookmarks.map((b) => b.postId));

    return posts.map((post) => {
      const sortedMedia = [...(post.media ?? [])].sort(
        (a, b) => a.displayOrder - b.displayOrder,
      );

      return {
        id: post.id,
        userId: post.userId,
        caption: post.caption ?? null,
        visibility: post.visibility,
        commentsEnabled: post.commentsEnabled,
        createdAt: post.createdAt,
        updatedAt: post.updatedAt,
        author: {
          id: post.user?.id ?? post.userId,
          username: post.user?.username ?? 'unknown',
          fullName:
            post.user?.profile?.fullName ?? post.user?.username ?? 'User',
          avatarUrl: post.user?.profile?.avatarUrl ?? null,
          isPrivate: post.user?.profile?.isPrivate ?? false,
        },
        media: sortedMedia.map(serializeMedia),
        likesCount: likesMap.get(post.id) ?? 0,
        commentsCount: commentsMap.get(post.id) ?? 0,
        isLikedByMe: likedSet.has(post.id),
        isBookmarkedByMe: bookmarkedSet.has(post.id),
      };
    });
  }
}

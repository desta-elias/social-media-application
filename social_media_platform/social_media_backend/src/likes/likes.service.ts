import {
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { NotificationType } from '../notifications/entities/notification.entity.js';
import { NotificationsService } from '../notifications/notifications.service.js';
import { PostPaginationDto } from '../posts/dto/post-query.dto.js';
import { Post } from '../posts/entities/post.entity.js';
import { PostPresenterService } from '../posts/post-presenter.service.js';
import { Like } from './entities/like.entity.js';

@Injectable()
export class LikesService {
  constructor(
    @InjectRepository(Like)
    private readonly likesRepository: Repository<Like>,
    @InjectRepository(Post)
    private readonly postsRepository: Repository<Post>,
    private readonly presenter: PostPresenterService,
    private readonly notificationsService: NotificationsService,
  ) {}

  async likePost(postId: string, userId: string) {
    const post = await this.requireAccessiblePost(postId, userId);

    const existing = await this.likesRepository.findOne({
      where: { postId, userId },
    });

    if (!existing) {
      const like = this.likesRepository.create({ postId, userId });
      await this.likesRepository.save(like);

      await this.notificationsService.createNotification({
        recipientId: post.userId,
        actorId: userId,
        type: NotificationType.POST_LIKE,
        entityId: post.id,
        message: 'liked your post',
      });
    }

    const likesCount = await this.likesRepository.count({ where: { postId } });
    return {
      postId,
      likesCount,
      isLikedByMe: true,
    };
  }

  async unlikePost(postId: string, userId: string) {
    await this.requireAccessiblePost(postId, userId);

    await this.likesRepository.delete({ postId, userId });
    const likesCount = await this.likesRepository.count({ where: { postId } });

    return {
      postId,
      likesCount,
      isLikedByMe: false,
    };
  }

  async listLikes(
    postId: string,
    viewerId: string,
    query: PostPaginationDto,
  ) {
    await this.requireAccessiblePost(postId, viewerId);

    const page = query.page ?? 1;
    const limit = query.limit ?? 20;

    const [likes, total] = await this.likesRepository
      .createQueryBuilder('like')
      .innerJoinAndSelect('like.user', 'user')
      .leftJoinAndSelect('user.profile', 'profile')
      .where('like.postId = :postId', { postId })
      .orderBy('like.createdAt', 'DESC')
      .skip((page - 1) * limit)
      .take(limit)
      .getManyAndCount();

    return {
      items: likes.map((l) => ({
        userId: l.userId,
        username: l.user?.username ?? 'unknown',
        fullName: l.user?.profile?.fullName ?? l.user?.username ?? 'User',
        avatarUrl: l.user?.profile?.avatarUrl ?? null,
        likedAt: l.createdAt,
      })),
      meta: {
        page,
        limit,
        total,
        totalPages: Math.max(1, Math.ceil(total / limit)),
      },
    };
  }

  private async requireAccessiblePost(
    postId: string,
    viewerId: string,
  ): Promise<Post> {
    const post = await this.postsRepository.findOne({
      where: { id: postId },
      relations: { user: { profile: true } },
    });

    if (!post || post.deletedAt !== null) {
      throw new NotFoundException('Post not found');
    }

    const allowed = await this.presenter.canViewPost(post, viewerId);
    if (!allowed) {
      throw new ForbiddenException('You do not have access to this post');
    }

    return post;
  }
}

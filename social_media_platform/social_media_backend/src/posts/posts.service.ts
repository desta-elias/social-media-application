import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { DataSource, In, Repository } from 'typeorm';
import { Follow, FollowStatus } from '../follows/entities/follow.entity.js';
import { MediaService } from '../media/media.service.js';
import { User } from '../users/entities/user.entity.js';
import { CreatePostDto } from './dto/create-post.dto.js';
import { PostPaginationDto } from './dto/post-query.dto.js';
import type { PostResponseDto } from './dto/post-response.dto.js';
import { UpdatePostDto } from './dto/update-post.dto.js';
import { Post, PostVisibility } from './entities/post.entity.js';
import { PostPresenterService } from './post-presenter.service.js';

@Injectable()
export class PostsService {
  constructor(
    private readonly dataSource: DataSource,
    @InjectRepository(Post)
    private readonly postsRepository: Repository<Post>,
    @InjectRepository(User)
    private readonly usersRepository: Repository<User>,
    @InjectRepository(Follow)
    private readonly followsRepository: Repository<Follow>,
    private readonly mediaService: MediaService,
    private readonly presenter: PostPresenterService,
  ) {}

  async create(userId: string, dto: CreatePostDto): Promise<PostResponseDto> {
    const caption = dto.caption?.trim() || null;
    const mediaIds = dto.mediaIds ?? [];

    if (!caption && mediaIds.length === 0) {
      throw new BadRequestException(
        'A post must contain either a caption or at least one media attachment',
      );
    }

    const createdPostId = await this.dataSource.transaction(async (manager) => {
      const postRepo = manager.getRepository(Post);
      const post = postRepo.create({
        userId,
        caption,
        visibility: dto.visibility ?? PostVisibility.PUBLIC,
        commentsEnabled: dto.commentsEnabled ?? true,
      });
      const savedPost = await postRepo.save(post);

      if (mediaIds.length > 0) {
        await this.mediaService.attachMediaToPost(
          manager,
          userId,
          savedPost.id,
          mediaIds,
        );
      }

      return savedPost.id;
    });

    return this.findById(createdPostId, userId);
  }

  async findById(postId: string, viewerId: string): Promise<PostResponseDto> {
    const post = await this.postsRepository.findOne({
      where: { id: postId },
      relations: {
        user: { profile: true },
        media: true,
      },
    });

    if (!post || post.deletedAt !== null) {
      throw new NotFoundException('Post not found');
    }

    const canView = await this.presenter.canViewPost(post, viewerId);
    if (!canView) {
      throw new ForbiddenException('You do not have access to this post');
    }

    const [hydrated] = await this.presenter.hydratePosts([post], viewerId);
    return hydrated;
  }

  async update(
    postId: string,
    userId: string,
    dto: UpdatePostDto,
  ): Promise<PostResponseDto> {
    const post = await this.postsRepository.findOne({
      where: { id: postId },
      relations: { media: true },
    });

    if (!post || post.deletedAt !== null) {
      throw new NotFoundException('Post not found');
    }

    if (post.userId !== userId) {
      throw new ForbiddenException('You can only edit your own posts');
    }

    const nextCaption =
      dto.caption !== undefined ? dto.caption : post.caption;
    const hasMedia = (post.media?.length ?? 0) > 0;

    if (!nextCaption && !hasMedia) {
      throw new BadRequestException(
        'A post must contain either a caption or media attachments',
      );
    }

    if (dto.caption !== undefined) post.caption = dto.caption;
    if (dto.visibility !== undefined) post.visibility = dto.visibility;
    if (dto.commentsEnabled !== undefined) {
      post.commentsEnabled = dto.commentsEnabled;
    }

    await this.postsRepository.save(post);
    return this.findById(postId, userId);
  }

  async softDelete(
    postId: string,
    userId: string,
  ): Promise<{ deleted: true; id: string }> {
    const post = await this.postsRepository.findOne({
      where: { id: postId },
    });

    if (!post || post.deletedAt !== null) {
      throw new NotFoundException('Post not found');
    }

    if (post.userId !== userId) {
      throw new ForbiddenException('You can only delete your own posts');
    }

    await this.postsRepository.softDelete({ id: postId });
    return { deleted: true, id: postId };
  }

  async listUserPosts(
    targetUserId: string,
    viewerId: string,
    query: PostPaginationDto,
  ) {
    const targetUser = await this.usersRepository.findOne({
      where: { id: targetUserId, isActive: true },
      relations: { profile: true },
    });

    if (!targetUser) {
      throw new NotFoundException('User not found');
    }

    const page = query.page ?? 1;
    const limit = query.limit ?? 20;
    const isOwner = targetUserId === viewerId;

    let isFollowing = false;
    if (!isOwner) {
      const follow = await this.followsRepository.findOne({
        where: {
          followerId: viewerId,
          followingId: targetUserId,
          status: FollowStatus.ACCEPTED,
        },
      });
      isFollowing = follow !== null;
    }

    const targetIsPrivate = targetUser.profile?.isPrivate ?? false;
    if (!isOwner && targetIsPrivate && !isFollowing) {
      return {
        items: [] as PostResponseDto[],
        isPrivateRestricted: true,
        meta: { page, limit, total: 0, totalPages: 1 },
      };
    }

    const allowedVisibilities = isOwner
      ? [PostVisibility.PUBLIC, PostVisibility.FOLLOWERS, PostVisibility.PRIVATE]
      : isFollowing
        ? [PostVisibility.PUBLIC, PostVisibility.FOLLOWERS]
        : [PostVisibility.PUBLIC];

    const [posts, total] = await this.postsRepository.findAndCount({
      where: {
        userId: targetUserId,
        visibility: In(allowedVisibilities),
      },
      relations: {
        user: { profile: true },
        media: true,
      },
      order: { createdAt: 'DESC', id: 'DESC' },
      skip: (page - 1) * limit,
      take: limit,
    });

    const items = await this.presenter.hydratePosts(posts, viewerId);

    return {
      items,
      isPrivateRestricted: false,
      meta: {
        page,
        limit,
        total,
        totalPages: Math.max(1, Math.ceil(total / limit)),
      },
    };
  }
}

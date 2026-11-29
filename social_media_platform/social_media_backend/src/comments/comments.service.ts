import {
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { In, IsNull, Repository } from 'typeorm';
import { NotificationType } from '../notifications/entities/notification.entity.js';
import { NotificationsService } from '../notifications/notifications.service.js';
import { PostPaginationDto } from '../posts/dto/post-query.dto.js';
import { Post } from '../posts/entities/post.entity.js';
import { PostPresenterService } from '../posts/post-presenter.service.js';
import { CreateCommentDto } from './dto/create-comment.dto.js';
import { UpdateCommentDto } from './dto/update-comment.dto.js';
import { Comment } from './entities/comment.entity.js';

export interface CommentResponseDto {
  id: string;
  postId: string;
  userId: string;
  parentCommentId: string | null;
  content: string;
  createdAt: Date;
  updatedAt: Date;
  author: {
    id: string;
    username: string;
    fullName: string;
    avatarUrl: string | null;
  };
  repliesCount: number;
  replies: CommentResponseDto[];
}

@Injectable()
export class CommentsService {
  constructor(
    @InjectRepository(Comment)
    private readonly commentsRepository: Repository<Comment>,
    @InjectRepository(Post)
    private readonly postsRepository: Repository<Post>,
    private readonly presenter: PostPresenterService,
    private readonly notificationsService: NotificationsService,
  ) {}

  async createComment(
    postId: string,
    userId: string,
    dto: CreateCommentDto,
  ): Promise<CommentResponseDto> {
    const post = await this.requireAccessiblePost(postId, userId);

    if (!post.commentsEnabled) {
      throw new ForbiddenException('Comments are disabled on this post');
    }

    const comment = this.commentsRepository.create({
      postId,
      userId,
      parentCommentId: null,
      content: dto.content.trim(),
    });
    const saved = await this.commentsRepository.save(comment);

    await this.notificationsService.createNotification({
      recipientId: post.userId,
      actorId: userId,
      type: NotificationType.POST_COMMENT,
      entityId: post.id,
      message: 'commented on your post',
    });

    return this.getSerializedCommentById(saved.id);
  }

  async createReply(
    parentCommentId: string,
    userId: string,
    dto: CreateCommentDto,
  ): Promise<CommentResponseDto> {
    const parent = await this.commentsRepository.findOne({
      where: { id: parentCommentId },
    });

    if (!parent || parent.deletedAt !== null) {
      throw new NotFoundException('Parent comment not found');
    }

    const post = await this.requireAccessiblePost(parent.postId, userId);
    if (!post.commentsEnabled) {
      throw new ForbiddenException('Comments are disabled on this post');
    }

    const reply = this.commentsRepository.create({
      postId: parent.postId,
      userId,
      parentCommentId: parent.id,
      content: dto.content.trim(),
    });
    const saved = await this.commentsRepository.save(reply);

    await this.notificationsService.createNotification({
      recipientId: parent.userId,
      actorId: userId,
      type: NotificationType.COMMENT_REPLY,
      entityId: post.id,
      message: 'replied to your comment',
    });

    return this.getSerializedCommentById(saved.id);
  }

  async listPostComments(
    postId: string,
    viewerId: string,
    query: PostPaginationDto,
  ) {
    await this.requireAccessiblePost(postId, viewerId);

    const page = query.page ?? 1;
    const limit = query.limit ?? 20;

    const [topLevel, total] = await this.commentsRepository.findAndCount({
      where: {
        postId,
        parentCommentId: IsNull(),
      },
      relations: {
        user: { profile: true },
      },
      order: { createdAt: 'DESC' },
      skip: (page - 1) * limit,
      take: limit,
    });

    const parentIds = topLevel.map((c) => c.id);
    const replies =
      parentIds.length > 0
        ? await this.commentsRepository.find({
            where: { parentCommentId: In(parentIds) },
            relations: { user: { profile: true } },
            order: { createdAt: 'ASC' },
          })
        : [];

    const repliesByParent = new Map<string, CommentResponseDto[]>();
    for (const reply of replies) {
      if (!reply.parentCommentId) continue;
      const list = repliesByParent.get(reply.parentCommentId) ?? [];
      list.push(this.serializeComment(reply, []));
      repliesByParent.set(reply.parentCommentId, list);
    }

    return {
      items: topLevel.map((comment) =>
        this.serializeComment(comment, repliesByParent.get(comment.id) ?? []),
      ),
      meta: {
        page,
        limit,
        total,
        totalPages: Math.max(1, Math.ceil(total / limit)),
      },
    };
  }

  async updateComment(
    commentId: string,
    userId: string,
    dto: UpdateCommentDto,
  ): Promise<CommentResponseDto> {
    const comment = await this.commentsRepository.findOne({
      where: { id: commentId },
    });

    if (!comment || comment.deletedAt !== null) {
      throw new NotFoundException('Comment not found');
    }

    if (comment.userId !== userId) {
      throw new ForbiddenException('You can only edit your own comments');
    }

    comment.content = dto.content.trim();
    await this.commentsRepository.save(comment);

    return this.getSerializedCommentById(comment.id);
  }

  async deleteComment(
    commentId: string,
    userId: string,
  ): Promise<{ deleted: true; id: string }> {
    const comment = await this.commentsRepository.findOne({
      where: { id: commentId },
    });

    if (!comment || comment.deletedAt !== null) {
      throw new NotFoundException('Comment not found');
    }

    if (comment.userId !== userId) {
      throw new ForbiddenException('You can only delete your own comments');
    }

    await this.commentsRepository.softDelete({ id: commentId });
    return { deleted: true, id: commentId };
  }

  private async getSerializedCommentById(
    commentId: string,
  ): Promise<CommentResponseDto> {
    const comment = await this.commentsRepository.findOne({
      where: { id: commentId },
      relations: { user: { profile: true } },
    });

    if (!comment) {
      throw new NotFoundException('Comment not found');
    }

    return this.serializeComment(comment, []);
  }

  private serializeComment(
    comment: Comment,
    replies: CommentResponseDto[],
  ): CommentResponseDto {
    return {
      id: comment.id,
      postId: comment.postId,
      userId: comment.userId,
      parentCommentId: comment.parentCommentId ?? null,
      content: comment.content,
      createdAt: comment.createdAt,
      updatedAt: comment.updatedAt,
      author: {
        id: comment.user?.id ?? comment.userId,
        username: comment.user?.username ?? 'unknown',
        fullName:
          comment.user?.profile?.fullName ?? comment.user?.username ?? 'User',
        avatarUrl: comment.user?.profile?.avatarUrl ?? null,
      },
      repliesCount: replies.length,
      replies,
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

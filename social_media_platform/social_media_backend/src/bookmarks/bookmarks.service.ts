import {
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { PostPaginationDto } from '../posts/dto/post-query.dto.js';
import { Post } from '../posts/entities/post.entity.js';
import { PostPresenterService } from '../posts/post-presenter.service.js';
import { Bookmark } from './entities/bookmark.entity.js';

@Injectable()
export class BookmarksService {
  constructor(
    @InjectRepository(Bookmark)
    private readonly bookmarksRepository: Repository<Bookmark>,
    @InjectRepository(Post)
    private readonly postsRepository: Repository<Post>,
    private readonly presenter: PostPresenterService,
  ) {}

  async bookmarkPost(postId: string, userId: string) {
    const post = await this.postsRepository.findOne({
      where: { id: postId },
      relations: { user: { profile: true } },
    });

    if (!post || post.deletedAt !== null) {
      throw new NotFoundException('Post not found');
    }

    const allowed = await this.presenter.canViewPost(post, userId);
    if (!allowed) {
      throw new ForbiddenException('You do not have access to this post');
    }

    const existing = await this.bookmarksRepository.findOne({
      where: { userId, postId },
    });

    if (!existing) {
      const bookmark = this.bookmarksRepository.create({ userId, postId });
      await this.bookmarksRepository.save(bookmark);
    }

    return {
      postId,
      isBookmarkedByMe: true,
    };
  }

  async removeBookmark(postId: string, userId: string) {
    await this.bookmarksRepository.delete({ userId, postId });
    return {
      postId,
      isBookmarkedByMe: false,
    };
  }

  async listMyBookmarks(userId: string, query: PostPaginationDto) {
    const page = query.page ?? 1;
    const limit = query.limit ?? 20;

    const [bookmarks, total] = await this.bookmarksRepository
      .createQueryBuilder('bookmark')
      .innerJoinAndSelect('bookmark.post', 'post')
      .innerJoinAndSelect('post.user', 'author')
      .leftJoinAndSelect('author.profile', 'profile')
      .leftJoinAndSelect('post.media', 'media')
      .where('bookmark.userId = :userId', { userId })
      .andWhere('post.deletedAt IS NULL')
      .orderBy('bookmark.createdAt', 'DESC')
      .skip((page - 1) * limit)
      .take(limit)
      .getManyAndCount();

    const visiblePosts: Post[] = [];
    for (const bookmark of bookmarks) {
      if (!bookmark.post) continue;
      if (await this.presenter.canViewPost(bookmark.post, userId)) {
        visiblePosts.push(bookmark.post);
      }
    }

    const items = await this.presenter.hydratePosts(visiblePosts, userId);

    return {
      items,
      meta: {
        page,
        limit,
        total,
        totalPages: Math.max(1, Math.ceil(total / limit)),
      },
    };
  }
}

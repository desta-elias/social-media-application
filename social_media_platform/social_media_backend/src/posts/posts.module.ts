import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { Bookmark } from '../bookmarks/entities/bookmark.entity.js';
import { Comment } from '../comments/entities/comment.entity.js';
import { Follow } from '../follows/entities/follow.entity.js';
import { Like } from '../likes/entities/like.entity.js';
import { MediaModule } from '../media/media.module.js';
import { User } from '../users/entities/user.entity.js';
import { Post } from './entities/post.entity.js';
import { PostPresenterService } from './post-presenter.service.js';
import { PostsController } from './posts.controller.js';
import { PostsService } from './posts.service.js';
import { UserPostsController } from './user-posts.controller.js';

@Module({
  imports: [
    TypeOrmModule.forFeature([Post, User, Like, Comment, Bookmark, Follow]),
    MediaModule,
  ],
  controllers: [PostsController, UserPostsController],
  providers: [PostsService, PostPresenterService],
  exports: [PostsService, PostPresenterService, TypeOrmModule],
})
export class PostsModule {}

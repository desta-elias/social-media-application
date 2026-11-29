import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { Post } from '../posts/entities/post.entity.js';
import { PostsModule } from '../posts/posts.module.js';
import { BookmarksController } from './bookmarks.controller.js';
import { BookmarksService } from './bookmarks.service.js';
import { Bookmark } from './entities/bookmark.entity.js';

@Module({
  imports: [TypeOrmModule.forFeature([Bookmark, Post]), PostsModule],
  controllers: [BookmarksController],
  providers: [BookmarksService],
  exports: [BookmarksService],
})
export class BookmarksModule {}

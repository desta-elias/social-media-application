import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { NotificationsModule } from '../notifications/notifications.module.js';
import { Post } from '../posts/entities/post.entity.js';
import { PostsModule } from '../posts/posts.module.js';
import { Like } from './entities/like.entity.js';
import { LikesController } from './likes.controller.js';
import { LikesService } from './likes.service.js';

@Module({
  imports: [
    TypeOrmModule.forFeature([Like, Post]),
    PostsModule,
    NotificationsModule,
  ],
  controllers: [LikesController],
  providers: [LikesService],
  exports: [LikesService],
})
export class LikesModule {}

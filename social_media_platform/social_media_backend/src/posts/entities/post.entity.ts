import {
  Column,
  CreateDateColumn,
  DeleteDateColumn,
  Entity,
  Index,
  JoinColumn,
  ManyToOne,
  OneToMany,
  PrimaryGeneratedColumn,
  UpdateDateColumn,
} from 'typeorm';
import { Bookmark } from '../../bookmarks/entities/bookmark.entity.js';
import { Comment } from '../../comments/entities/comment.entity.js';
import { Like } from '../../likes/entities/like.entity.js';
import { PostMedia } from '../../media/entities/post-media.entity.js';
import { User } from '../../users/entities/user.entity.js';

export enum PostVisibility {
  PUBLIC = 'PUBLIC',
  FOLLOWERS = 'FOLLOWERS',
  PRIVATE = 'PRIVATE',
}

@Entity({ name: 'posts' })
@Index('idx_posts_cursor', ['createdAt', 'id'])
export class Post {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Index('idx_posts_user_id')
  @Column({ name: 'user_id', type: 'uuid' })
  userId: string;

  @ManyToOne(() => User, { onDelete: 'CASCADE' })
  @JoinColumn({ name: 'user_id' })
  user?: User;

  @Column({ type: 'text', nullable: true })
  caption: string | null;

  @Column({
    type: 'enum',
    enum: PostVisibility,
    enumName: 'post_visibility_enum',
    default: PostVisibility.PUBLIC,
  })
  visibility: PostVisibility;

  @Column({ name: 'comments_enabled', type: 'boolean', default: true })
  commentsEnabled: boolean;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;

  @UpdateDateColumn({ name: 'updated_at', type: 'timestamptz' })
  updatedAt: Date;

  @DeleteDateColumn({ name: 'deleted_at', type: 'timestamptz', nullable: true })
  deletedAt: Date | null;

  @OneToMany(() => PostMedia, (media) => media.post)
  media?: PostMedia[];

  @OneToMany(() => Like, (like) => like.post)
  likes?: Like[];

  @OneToMany(() => Comment, (comment) => comment.post)
  comments?: Comment[];

  @OneToMany(() => Bookmark, (bookmark) => bookmark.post)
  bookmarks?: Bookmark[];
}

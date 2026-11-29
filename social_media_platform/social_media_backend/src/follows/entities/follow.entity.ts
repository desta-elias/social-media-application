import {
  Check,
  Column,
  CreateDateColumn,
  Entity,
  Index,
  JoinColumn,
  ManyToOne,
  PrimaryGeneratedColumn,
  Unique,
} from 'typeorm';
import { User } from '../../users/entities/user.entity.js';

export enum FollowStatus {
  PENDING = 'PENDING',
  ACCEPTED = 'ACCEPTED',
}

@Entity({ name: 'follows' })
@Unique('UQ_follows_follower_following', ['followerId', 'followingId'])
@Check('CHK_follows_no_self_follow', '"follower_id" <> "following_id"')
export class Follow {
  @PrimaryGeneratedColumn('uuid')
  id: string;

  @Index('idx_follows_follower_id')
  @Column({ name: 'follower_id', type: 'uuid' })
  followerId: string;

  @ManyToOne(() => User, { onDelete: 'CASCADE' })
  @JoinColumn({ name: 'follower_id' })
  follower?: User;

  @Index('idx_follows_following_id')
  @Column({ name: 'following_id', type: 'uuid' })
  followingId: string;

  @ManyToOne(() => User, { onDelete: 'CASCADE' })
  @JoinColumn({ name: 'following_id' })
  following?: User;

  @Column({
    type: 'enum',
    enum: FollowStatus,
    enumName: 'follow_status_enum',
    default: FollowStatus.ACCEPTED,
  })
  status: FollowStatus;

  @CreateDateColumn({ name: 'created_at', type: 'timestamptz' })
  createdAt: Date;
}

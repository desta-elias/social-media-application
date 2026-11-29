import type { MediaResponseDto } from '../../media/media.service.js';
import type { PostVisibility } from '../entities/post.entity.js';

export interface PostAuthorDto {
  id: string;
  username: string;
  fullName: string;
  avatarUrl: string | null;
  isPrivate: boolean;
}

export interface PostResponseDto {
  id: string;
  userId: string;
  caption: string | null;
  visibility: PostVisibility;
  commentsEnabled: boolean;
  createdAt: Date;
  updatedAt: Date;
  author: PostAuthorDto;
  media: MediaResponseDto[];
  likesCount: number;
  commentsCount: number;
  isLikedByMe: boolean;
  isBookmarkedByMe: boolean;
}

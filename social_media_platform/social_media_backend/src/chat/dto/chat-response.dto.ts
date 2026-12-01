import type { ChatAttachmentMediaType } from '../entities/message-attachment.entity.js';
import type {
  MessageDeliveryStatus,
  MessageType,
} from '../entities/message.entity.js';
import type { ConversationType } from '../entities/conversation.entity.js';

export interface ChatUserDto {
  id: string;
  username: string;
  fullName: string;
  avatarUrl: string | null;
  isOnline: boolean;
  lastSeenAt: string | null;
}

export interface MessageAttachmentDto {
  id: string;
  mediaType: ChatAttachmentMediaType;
  mediaUrl: string;
  thumbnailUrl: string | null;
  fileName: string;
  fileSize: number;
  mimeType: string;
  createdAt: Date;
}

export interface MessageReactionItemDto {
  emoji: string;
  count: number;
  reactedByMe: boolean;
  userIds: string[];
}

export interface ReplyMessagePreviewDto {
  id: string;
  senderId: string;
  senderUsername: string;
  type: MessageType;
  content: string | null;
  isDeleted: boolean;
}

export interface SharedPostPreviewDto {
  id: string;
  available: boolean;
  caption: string | null;
  authorId: string | null;
  authorUsername: string | null;
  authorFullName: string | null;
  authorAvatarUrl: string | null;
  thumbnailUrl: string | null;
  mediaCount: number;
}

export interface MessageResponseDto {
  id: string;
  conversationId: string;
  senderId: string;
  sender: ChatUserDto;
  clientMessageId: string | null;
  type: MessageType;
  content: string | null;
  status: MessageDeliveryStatus;
  deliveredAt: Date | null;
  readAt: Date | null;
  isDeleted: boolean;
  editedAt: Date | null;
  deletedAt: Date | null;
  createdAt: Date;
  updatedAt: Date;
  replyToMessageId: string | null;
  replyTo: ReplyMessagePreviewDto | null;
  sharedPostId: string | null;
  sharedPost: SharedPostPreviewDto | null;
  attachments: MessageAttachmentDto[];
  reactions: MessageReactionItemDto[];
}

export interface ConversationResponseDto {
  id: string;
  type: ConversationType;
  title: string | null;
  imageUrl: string | null;
  otherParticipant: ChatUserDto | null;
  participants: ChatUserDto[];
  lastMessage: MessageResponseDto | null;
  unreadCount: number;
  isMuted: boolean;
  isArchived: boolean;
  lastReadMessageId: string | null;
  lastReadAt: Date | null;
  createdAt: Date;
  updatedAt: Date;
}

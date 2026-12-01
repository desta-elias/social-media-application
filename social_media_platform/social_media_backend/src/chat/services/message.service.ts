import {
  BadRequestException,
  ForbiddenException,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { DataSource, In, Not, Repository } from 'typeorm';
import { NotificationType } from '../../notifications/entities/notification.entity.js';
import { NotificationsService } from '../../notifications/notifications.service.js';
import { Post } from '../../posts/entities/post.entity.js';
import { PostPresenterService } from '../../posts/post-presenter.service.js';
import type {
  MessageReactionItemDto,
  MessageResponseDto,
  ReplyMessagePreviewDto,
  SharedPostPreviewDto,
} from '../dto/chat-response.dto.js';
import { CreateMessageDto } from '../dto/create-message.dto.js';
import { ListMessagesQueryDto } from '../dto/list-messages-query.dto.js';
import { UpdateMessageDto } from '../dto/update-message.dto.js';
import { ConversationParticipant } from '../entities/conversation-participant.entity.js';
import { Conversation } from '../entities/conversation.entity.js';
import { MessageAttachment } from '../entities/message-attachment.entity.js';
import { MessageReaction } from '../entities/message-reaction.entity.js';
import {
  Message,
  MessageDeliveryStatus,
  MessageType,
} from '../entities/message.entity.js';
import { ChatService, serializeAttachment } from './chat.service.js';
import { PresenceService } from './presence.service.js';

@Injectable()
export class MessageService {
  constructor(
    @InjectRepository(Message)
    private readonly messagesRepository: Repository<Message>,
    @InjectRepository(MessageAttachment)
    private readonly attachmentsRepository: Repository<MessageAttachment>,
    @InjectRepository(MessageReaction)
    private readonly reactionsRepository: Repository<MessageReaction>,
    @InjectRepository(ConversationParticipant)
    private readonly participantsRepository: Repository<ConversationParticipant>,
    @InjectRepository(Post)
    private readonly postsRepository: Repository<Post>,
    private readonly dataSource: DataSource,
    private readonly chatService: ChatService,
    private readonly postPresenter: PostPresenterService,
    private readonly notificationsService: NotificationsService,
    private readonly presenceService: PresenceService,
  ) {}

  async listMessages(
    conversationId: string,
    viewerId: string,
    query: ListMessagesQueryDto,
  ) {
    await this.chatService.assertParticipant(conversationId, viewerId);

    const limit = query.limit ?? 30;
    const search = query.search?.trim();

    const qb = this.messagesRepository
      .createQueryBuilder('message')
      .withDeleted()
      .leftJoinAndSelect('message.sender', 'sender')
      .leftJoinAndSelect('sender.profile', 'senderProfile')
      .leftJoinAndSelect('message.attachments', 'attachments')
      .leftJoinAndSelect('message.reactions', 'reactions')
      .leftJoinAndSelect('message.replyToMessage', 'replyToMessage')
      .leftJoinAndSelect('replyToMessage.sender', 'replyToSender')
      .leftJoinAndSelect('message.sharedPost', 'sharedPost')
      .leftJoinAndSelect('sharedPost.user', 'sharedPostUser')
      .leftJoinAndSelect('sharedPostUser.profile', 'sharedPostUserProfile')
      .leftJoinAndSelect('sharedPost.media', 'sharedPostMedia')
      .where('message.conversationId = :conversationId', { conversationId });

    if (search) {
      qb.andWhere('message.deletedAt IS NULL').andWhere(
        'message.content ILIKE :pattern',
        { pattern: `%${search}%` },
      );
    }

    if (query.cursor) {
      const parsed = parseCursor(query.cursor);
      qb.andWhere(
        '(message.createdAt < :cursorDate OR (message.createdAt = :cursorDate AND message.id < :cursorId))',
        {
          cursorDate: parsed.createdAt,
          cursorId: parsed.id,
        },
      );
    }

    qb.orderBy('message.createdAt', 'DESC')
      .addOrderBy('message.id', 'DESC')
      .take(limit + 1);

    const rows = await qb.getMany();
    const hasMore = rows.length > limit;
    const pageItems = hasMore ? rows.slice(0, limit) : rows;

    const serialized = await Promise.all(
      pageItems.map((msg) => this.serializeMessage(msg, viewerId)),
    );

    const lastItem = pageItems[pageItems.length - 1];
    const nextCursor =
      hasMore && lastItem
        ? `${lastItem.createdAt.toISOString()}|${lastItem.id}`
        : null;

    return {
      items: serialized,
      nextCursor,
      hasMore,
    };
  }

  async sendMessage(
    conversationId: string,
    senderId: string,
    dto: CreateMessageDto,
  ): Promise<{ message: MessageResponseDto; isDuplicate: boolean }> {
    await this.chatService.assertParticipant(conversationId, senderId);

    const clientMessageId = dto.clientMessageId?.trim() || null;
    if (clientMessageId) {
      const existing = await this.messagesRepository.findOne({
        where: { conversationId, senderId, clientMessageId },
        withDeleted: true,
      });
      if (existing) {
        const hydrated = await this.getHydratedMessageById(
          existing.id,
          senderId,
        );
        return { message: hydrated, isDuplicate: true };
      }
    }

    const attachmentIds = [...new Set(dto.attachmentIds ?? [])];
    const trimmedContent = dto.content?.trim() ?? '';
    const messageType = this.resolveMessageType(dto, attachmentIds);

    if (
      messageType === MessageType.TEXT &&
      trimmedContent.length === 0 &&
      attachmentIds.length === 0 &&
      !dto.sharedPostId
    ) {
      throw new BadRequestException(
        'Message must contain text, attachments, or a shared post',
      );
    }

    if (
      (messageType === MessageType.IMAGE ||
        messageType === MessageType.VIDEO ||
        messageType === MessageType.FILE) &&
      attachmentIds.length === 0
    ) {
      throw new BadRequestException(
        `Message of type ${messageType} requires at least one attachment`,
      );
    }

    if (dto.replyToMessageId) {
      const replyTarget = await this.messagesRepository.findOne({
        where: { id: dto.replyToMessageId },
        withDeleted: true,
      });
      if (!replyTarget || replyTarget.conversationId !== conversationId) {
        throw new BadRequestException(
          'Reply target message does not belong to this conversation',
        );
      }
    }

    if (messageType === MessageType.POST_SHARE || dto.sharedPostId) {
      if (!dto.sharedPostId) {
        throw new BadRequestException('sharedPostId is required for POST_SHARE');
      }
      const post = await this.postsRepository.findOne({
        where: { id: dto.sharedPostId },
        relations: { user: { profile: true } },
      });
      if (!post) {
        throw new NotFoundException('Shared post not found');
      }
      const canView = await this.postPresenter.canViewPost(post, senderId);
      if (!canView) {
        throw new ForbiddenException('You do not have access to share this post');
      }
    }

    const savedMessage = await this.dataSource.transaction(async (manager) => {
      const msgRepo = manager.getRepository(Message);
      const attRepo = manager.getRepository(MessageAttachment);
      const convRepo = manager.getRepository(Conversation);
      const partRepo = manager.getRepository(ConversationParticipant);

      if (attachmentIds.length > 0) {
        const attachments = await attRepo.find({
          where: { id: In(attachmentIds) },
        });
        if (attachments.length !== attachmentIds.length) {
          throw new BadRequestException(
            'One or more chat attachments were not found',
          );
        }
        for (const att of attachments) {
          if (att.uploaderId !== senderId) {
            throw new ForbiddenException(
              'Cannot attach a file uploaded by another user',
            );
          }
          if (att.messageId !== null) {
            throw new BadRequestException(
              'Attachment is already linked to another message',
            );
          }
        }
      }

      const entity = msgRepo.create({
        conversationId,
        senderId,
        clientMessageId,
        type: messageType,
        content: trimmedContent.length > 0 ? trimmedContent : null,
        status: MessageDeliveryStatus.SENT,
        sharedPostId: dto.sharedPostId ?? null,
        replyToMessageId: dto.replyToMessageId ?? null,
      });

      const created = await msgRepo.save(entity);

      if (attachmentIds.length > 0) {
        await attRepo.update(
          { id: In(attachmentIds) },
          { messageId: created.id },
        );
      }

      await convRepo.update(
        { id: conversationId },
        { lastMessageId: created.id, updatedAt: new Date() },
      );

      await partRepo.update(
        { conversationId, isDeleted: true },
        { isDeleted: false },
      );

      await partRepo.update(
        { conversationId, userId: senderId },
        {
          lastReadMessageId: created.id,
          lastReadAt: created.createdAt,
        },
      );

      return created;
    });

    const hydrated = await this.getHydratedMessageById(
      savedMessage.id,
      senderId,
    );

    // Trigger NEW_MESSAGE notifications for participants who are not muted
    // and not actively viewing this conversation on any socket.
    await this.dispatchMessageNotifications(conversationId, senderId, hydrated);

    return { message: hydrated, isDuplicate: false };
  }

  async editMessage(
    messageId: string,
    userId: string,
    dto: UpdateMessageDto,
  ): Promise<MessageResponseDto> {
    const message = await this.messagesRepository.findOne({
      where: { id: messageId },
      withDeleted: true,
    });

    if (!message) {
      throw new NotFoundException('Message not found');
    }

    await this.chatService.assertParticipant(message.conversationId, userId);

    if (message.senderId !== userId) {
      throw new ForbiddenException('You can only edit your own messages');
    }

    if (message.deletedAt !== null) {
      throw new BadRequestException('Cannot edit a deleted message');
    }

    if (message.type === MessageType.SYSTEM) {
      throw new BadRequestException('System messages cannot be edited');
    }

    const trimmed = dto.content.trim();
    if (!trimmed) {
      throw new BadRequestException('Message content cannot be empty');
    }

    message.content = trimmed;
    message.editedAt = new Date();
    await this.messagesRepository.save(message);

    return this.getHydratedMessageById(message.id, userId);
  }

  async deleteMessage(
    messageId: string,
    userId: string,
  ): Promise<MessageResponseDto> {
    const message = await this.messagesRepository.findOne({
      where: { id: messageId },
      withDeleted: true,
    });

    if (!message) {
      throw new NotFoundException('Message not found');
    }

    await this.chatService.assertParticipant(message.conversationId, userId);

    if (message.senderId !== userId) {
      throw new ForbiddenException('You can only delete your own messages');
    }

    if (message.deletedAt === null) {
      message.deletedAt = new Date();
      message.content = null;
      await this.messagesRepository.save(message);
    }

    return this.getHydratedMessageById(message.id, userId);
  }

  async markDelivered(
    conversationId: string,
    recipientId: string,
    messageIds?: string[],
  ): Promise<{
    conversationId: string;
    recipientId: string;
    deliveredAt: Date;
    updatedMessageIds: string[];
  }> {
    await this.chatService.assertParticipant(conversationId, recipientId);

    const qb = this.messagesRepository
      .createQueryBuilder('msg')
      .where('msg.conversationId = :conversationId', { conversationId })
      .andWhere('msg.senderId != :recipientId', { recipientId })
      .andWhere('msg.status = :sentStatus', {
        sentStatus: MessageDeliveryStatus.SENT,
      })
      .andWhere('msg.deletedAt IS NULL');

    if (messageIds && messageIds.length > 0) {
      qb.andWhere('msg.id IN (:...messageIds)', { messageIds });
    }

    const pending = await qb.select(['msg.id']).getMany();
    const now = new Date();
    const updatedIds = pending.map((m) => m.id);

    if (updatedIds.length > 0) {
      await this.messagesRepository.update(
        { id: In(updatedIds) },
        { status: MessageDeliveryStatus.DELIVERED, deliveredAt: now },
      );
    }

    await this.participantsRepository.update(
      { conversationId, userId: recipientId },
      { lastDeliveredAt: now },
    );

    return {
      conversationId,
      recipientId,
      deliveredAt: now,
      updatedMessageIds: updatedIds,
    };
  }

  async markRead(
    conversationId: string,
    readerId: string,
    lastReadMessageId?: string,
  ): Promise<{
    conversationId: string;
    readerId: string;
    lastReadMessageId: string | null;
    readAt: Date;
    updatedMessageIds: string[];
  }> {
    await this.chatService.assertParticipant(conversationId, readerId);

    let cutoffDate = new Date();
    let resolvedLastReadId = lastReadMessageId ?? null;

    if (lastReadMessageId) {
      const target = await this.messagesRepository.findOne({
        where: { id: lastReadMessageId, conversationId },
        withDeleted: true,
      });
      if (!target) {
        throw new NotFoundException('Target read message not found');
      }
      cutoffDate = target.createdAt;
    } else {
      const latest = await this.messagesRepository.findOne({
        where: { conversationId },
        order: { createdAt: 'DESC', id: 'DESC' },
      });
      resolvedLastReadId = latest?.id ?? null;
    }

    const now = new Date();

    const unreadMessages = await this.messagesRepository
      .createQueryBuilder('msg')
      .where('msg.conversationId = :conversationId', { conversationId })
      .andWhere('msg.senderId != :readerId', { readerId })
      .andWhere('msg.status != :readStatus', {
        readStatus: MessageDeliveryStatus.READ,
      })
      .andWhere('msg.createdAt <= :cutoffDate', { cutoffDate })
      .select(['msg.id', 'msg.deliveredAt'])
      .getMany();

    const updatedIds = unreadMessages.map((m) => m.id);

    if (updatedIds.length > 0) {
      await this.messagesRepository
        .createQueryBuilder()
        .update(Message)
        .set({
          status: MessageDeliveryStatus.READ,
          readAt: now,
          deliveredAt: () => 'COALESCE("delivered_at", NOW())',
        })
        .where('id IN (:...ids)', { ids: updatedIds })
        .execute();
    }

    await this.participantsRepository.update(
      { conversationId, userId: readerId },
      {
        lastReadMessageId: resolvedLastReadId,
        lastReadAt: now,
        lastDeliveredAt: now,
      },
    );

    await this.notificationsService.markConversationNotificationsRead(
      readerId,
      conversationId,
    );

    return {
      conversationId,
      readerId,
      lastReadMessageId: resolvedLastReadId,
      readAt: now,
      updatedMessageIds: updatedIds,
    };
  }

  async addReaction(
    messageId: string,
    userId: string,
    emoji: string,
  ): Promise<{
    conversationId: string;
    messageId: string;
    reactions: MessageReactionItemDto[];
  }> {
    const message = await this.messagesRepository.findOne({
      where: { id: messageId },
      withDeleted: true,
    });
    if (!message || message.deletedAt !== null) {
      throw new NotFoundException('Message not found');
    }

    await this.chatService.assertParticipant(message.conversationId, userId);

    const normalizedEmoji = emoji.trim();
    if (!normalizedEmoji) {
      throw new BadRequestException('Emoji is required');
    }

    const existing = await this.reactionsRepository.findOne({
      where: { messageId, userId, emoji: normalizedEmoji },
    });

    if (!existing) {
      await this.reactionsRepository.save(
        this.reactionsRepository.create({
          messageId,
          userId,
          emoji: normalizedEmoji,
        }),
      );
    }

    const reactions = await this.getGroupedReactions(messageId, userId);
    return {
      conversationId: message.conversationId,
      messageId,
      reactions,
    };
  }

  async removeReaction(
    messageId: string,
    userId: string,
    emoji: string,
  ): Promise<{
    conversationId: string;
    messageId: string;
    reactions: MessageReactionItemDto[];
  }> {
    const message = await this.messagesRepository.findOne({
      where: { id: messageId },
      withDeleted: true,
    });
    if (!message) {
      throw new NotFoundException('Message not found');
    }

    await this.chatService.assertParticipant(message.conversationId, userId);

    await this.reactionsRepository.delete({
      messageId,
      userId,
      emoji: emoji.trim(),
    });

    const reactions = await this.getGroupedReactions(messageId, userId);
    return {
      conversationId: message.conversationId,
      messageId,
      reactions,
    };
  }

  async getHydratedMessageById(
    messageId: string,
    viewerId: string,
  ): Promise<MessageResponseDto> {
    const message = await this.messagesRepository.findOne({
      where: { id: messageId },
      withDeleted: true,
      relations: {
        sender: { profile: true },
        attachments: true,
        reactions: true,
        replyToMessage: { sender: true },
        sharedPost: { user: { profile: true }, media: true },
      },
    });

    if (!message) {
      throw new NotFoundException('Message not found');
    }

    return this.serializeMessage(message, viewerId);
  }

  async serializeMessageForViewer(
    messageId: string,
    viewerId: string,
  ): Promise<MessageResponseDto> {
    return this.getHydratedMessageById(messageId, viewerId);
  }

  private async getGroupedReactions(
    messageId: string,
    viewerId: string,
  ): Promise<MessageReactionItemDto[]> {
    const rows = await this.reactionsRepository.find({
      where: { messageId },
      order: { createdAt: 'ASC' },
    });
    return groupReactions(rows, viewerId);
  }

  private async serializeMessage(
    message: Message,
    viewerId: string,
  ): Promise<MessageResponseDto> {
    const isDeleted = message.deletedAt !== null;

    let replyTo: ReplyMessagePreviewDto | null = null;
    if (message.replyToMessage) {
      const replyDeleted = message.replyToMessage.deletedAt !== null;
      replyTo = {
        id: message.replyToMessage.id,
        senderId: message.replyToMessage.senderId,
        senderUsername: message.replyToMessage.sender?.username ?? 'unknown',
        type: message.replyToMessage.type,
        content: replyDeleted ? null : message.replyToMessage.content,
        isDeleted: replyDeleted,
      };
    }

    let sharedPost: SharedPostPreviewDto | null = null;
    if (!isDeleted && message.sharedPostId) {
      sharedPost = await this.serializeSharedPost(
        message.sharedPostId,
        message.sharedPost ?? null,
        viewerId,
      );
    }

    return {
      id: message.id,
      conversationId: message.conversationId,
      senderId: message.senderId,
      sender: this.chatService.serializeChatUser(
        message.sender,
        message.senderId,
      ),
      clientMessageId: message.clientMessageId,
      type: message.type,
      content: isDeleted ? null : message.content,
      status: message.status,
      deliveredAt: message.deliveredAt,
      readAt: message.readAt,
      isDeleted,
      editedAt: message.editedAt,
      deletedAt: message.deletedAt,
      createdAt: message.createdAt,
      updatedAt: message.updatedAt,
      replyToMessageId: message.replyToMessageId,
      replyTo,
      sharedPostId: isDeleted ? null : message.sharedPostId,
      sharedPost,
      attachments: isDeleted
        ? []
        : (message.attachments ?? []).map(serializeAttachment),
      reactions: isDeleted
        ? []
        : groupReactions(message.reactions ?? [], viewerId),
    };
  }

  private async serializeSharedPost(
    postId: string,
    loadedPost: Post | null,
    viewerId: string,
  ): Promise<SharedPostPreviewDto> {
    if (!loadedPost) {
      return {
        id: postId,
        available: false,
        caption: null,
        authorId: null,
        authorUsername: null,
        authorFullName: null,
        authorAvatarUrl: null,
        thumbnailUrl: null,
        mediaCount: 0,
      };
    }

    const canView = await this.postPresenter.canViewPost(loadedPost, viewerId);
    if (!canView) {
      return {
        id: postId,
        available: false,
        caption: null,
        authorId: null,
        authorUsername: null,
        authorFullName: null,
        authorAvatarUrl: null,
        thumbnailUrl: null,
        mediaCount: 0,
      };
    }

    const sortedMedia = [...(loadedPost.media ?? [])].sort(
      (a, b) => a.displayOrder - b.displayOrder,
    );
    const firstMedia = sortedMedia[0];

    return {
      id: loadedPost.id,
      available: true,
      caption: loadedPost.caption ?? null,
      authorId: loadedPost.userId,
      authorUsername: loadedPost.user?.username ?? 'unknown',
      authorFullName:
        loadedPost.user?.profile?.fullName ??
        loadedPost.user?.username ??
        'User',
      authorAvatarUrl: loadedPost.user?.profile?.avatarUrl ?? null,
      thumbnailUrl: firstMedia
        ? (firstMedia.thumbnailUrl ?? firstMedia.mediaUrl)
        : null,
      mediaCount: sortedMedia.length,
    };
  }

  private resolveMessageType(
    dto: CreateMessageDto,
    attachmentIds: string[],
  ): MessageType {
    if (dto.type) {
      return dto.type;
    }
    if (dto.sharedPostId) {
      return MessageType.POST_SHARE;
    }
    if (attachmentIds.length > 0) {
      return MessageType.FILE;
    }
    return MessageType.TEXT;
  }

  private async dispatchMessageNotifications(
    conversationId: string,
    senderId: string,
    message: MessageResponseDto,
  ): Promise<void> {
    const recipients = await this.participantsRepository.find({
      where: { conversationId, userId: Not(senderId) },
    });

    const preview =
      message.type === MessageType.POST_SHARE
        ? 'Shared a post with you'
        : message.type === MessageType.IMAGE
          ? 'Sent an image'
          : message.type === MessageType.VIDEO
            ? 'Sent a video'
            : message.type === MessageType.FILE
              ? 'Sent a file'
              : (message.content ?? 'Sent a message').slice(0, 140);

    await Promise.all(
      recipients.map(async (recipient) => {
        if (recipient.isMuted) {
          return;
        }
        if (
          this.presenceService.isUserViewingConversation(
            recipient.userId,
            conversationId,
          )
        ) {
          return;
        }
        await this.notificationsService.createNotification({
          recipientId: recipient.userId,
          actorId: senderId,
          type: NotificationType.NEW_MESSAGE,
          entityId: conversationId,
          message: preview,
        });
      }),
    );
  }

  async findMessageConversationId(messageId: string): Promise<string | null> {
    const msg = await this.messagesRepository.findOne({
      where: { id: messageId },
      select: { id: true, conversationId: true },
      withDeleted: true,
    });
    return msg?.conversationId ?? null;
  }
}

function groupReactions(
  reactions: MessageReaction[],
  viewerId: string,
): MessageReactionItemDto[] {
  const byEmoji = new Map<string, Set<string>>();
  for (const r of reactions) {
    const set = byEmoji.get(r.emoji) ?? new Set<string>();
    set.add(r.userId);
    byEmoji.set(r.emoji, set);
  }

  return [...byEmoji.entries()].map(([emoji, userSet]) => ({
    emoji,
    count: userSet.size,
    reactedByMe: userSet.has(viewerId),
    userIds: [...userSet],
  }));
}

function parseCursor(cursor: string): { createdAt: Date; id: string } {
  const parts = cursor.split('|');
  if (parts.length !== 2) {
    throw new BadRequestException('Invalid pagination cursor');
  }
  const date = new Date(parts[0]);
  if (Number.isNaN(date.getTime()) || !parts[1]) {
    throw new BadRequestException('Invalid pagination cursor');
  }
  return { createdAt: date, id: parts[1] };
}

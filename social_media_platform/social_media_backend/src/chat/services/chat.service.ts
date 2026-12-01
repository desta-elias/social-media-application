import { randomUUID } from 'node:crypto';
import {
  BadRequestException,
  ForbiddenException,
  Inject,
  Injectable,
  NotFoundException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { InjectRepository } from '@nestjs/typeorm';
import { DataSource, Repository } from 'typeorm';
import {
  MEDIA_STORAGE_PROVIDER,
  type MediaStorageProvider,
} from '../../media/storage/media-storage.interface.js';
import { validateChatAttachmentBuffer } from '../../media/utils/file-validator.js';
import { User } from '../../users/entities/user.entity.js';
import type {
  ChatUserDto,
  ConversationResponseDto,
  MessageAttachmentDto,
  MessageResponseDto,
} from '../dto/chat-response.dto.js';
import { ListConversationsQueryDto } from '../dto/list-conversations-query.dto.js';
import { UpdateConversationPreferencesDto } from '../dto/update-conversation-preferences.dto.js';
import { ConversationParticipant } from '../entities/conversation-participant.entity.js';
import {
  Conversation,
  ConversationType,
} from '../entities/conversation.entity.js';
import {
  ChatAttachmentMediaType,
  MessageAttachment,
} from '../entities/message-attachment.entity.js';
import { Message } from '../entities/message.entity.js';
import { PresenceService } from './presence.service.js';

@Injectable()
export class ChatService {
  constructor(
    @InjectRepository(Conversation)
    private readonly conversationsRepository: Repository<Conversation>,
    @InjectRepository(ConversationParticipant)
    private readonly participantsRepository: Repository<ConversationParticipant>,
    @InjectRepository(Message)
    private readonly messagesRepository: Repository<Message>,
    @InjectRepository(MessageAttachment)
    private readonly attachmentsRepository: Repository<MessageAttachment>,
    @InjectRepository(User)
    private readonly usersRepository: Repository<User>,
    @Inject(MEDIA_STORAGE_PROVIDER)
    private readonly storageProvider: MediaStorageProvider,
    private readonly configService: ConfigService,
    private readonly dataSource: DataSource,
    private readonly presenceService: PresenceService,
  ) {}

  async startOrGetDirectConversation(
    currentUserId: string,
    targetUserId: string,
  ): Promise<ConversationResponseDto> {
    if (currentUserId === targetUserId) {
      throw new BadRequestException('Cannot start a conversation with yourself');
    }

    const targetUser = await this.usersRepository.findOne({
      where: { id: targetUserId, isActive: true },
      relations: { profile: true },
    });

    if (!targetUser) {
      throw new NotFoundException('Target user not found');
    }

    const directKey = buildDirectConversationKey(currentUserId, targetUserId);
    let conversation = await this.conversationsRepository.findOne({
      where: { directKey },
    });

    if (!conversation) {
      try {
        conversation = await this.dataSource.transaction(async (manager) => {
          const convRepo = manager.getRepository(Conversation);
          const partRepo = manager.getRepository(ConversationParticipant);

          const created = await convRepo.save(
            convRepo.create({
              type: ConversationType.DIRECT,
              directKey,
              title: null,
              imageUrl: null,
              createdBy: currentUserId,
              lastMessageId: null,
            }),
          );

          await partRepo.save([
            partRepo.create({
              conversationId: created.id,
              userId: currentUserId,
            }),
            partRepo.create({
              conversationId: created.id,
              userId: targetUserId,
            }),
          ]);

          return created;
        });
      } catch (error) {
        // Handle concurrent race on unique direct_key gracefully
        const code = (error as { code?: string }).code;
        if (code === '23505') {
          conversation = await this.conversationsRepository.findOne({
            where: { directKey },
          });
        } else {
          throw error;
        }
      }
    }

    if (!conversation) {
      throw new NotFoundException('Failed to resolve direct conversation');
    }

    await this.participantsRepository.update(
      { conversationId: conversation.id, userId: currentUserId },
      { isDeleted: false, isArchived: false },
    );

    return this.getConversationById(conversation.id, currentUserId);
  }

  async assertParticipant(
    conversationId: string,
    userId: string,
  ): Promise<ConversationParticipant> {
    const participant = await this.participantsRepository.findOne({
      where: { conversationId, userId },
    });

    if (!participant) {
      const exists = await this.conversationsRepository.exists({
        where: { id: conversationId },
      });
      if (!exists) {
        throw new NotFoundException('Conversation not found');
      }
      throw new ForbiddenException(
        'You are not a participant of this conversation',
      );
    }

    return participant;
  }

  async getParticipantUserIds(conversationId: string): Promise<string[]> {
    const participants = await this.participantsRepository.find({
      where: { conversationId },
      select: { userId: true },
    });
    return participants.map((p) => p.userId);
  }

  async getUserConversationIds(userId: string): Promise<string[]> {
    const rows = await this.participantsRepository.find({
      where: { userId, isDeleted: false },
      select: { conversationId: true },
    });
    return rows.map((r) => r.conversationId);
  }

  async getConversationById(
    conversationId: string,
    viewerId: string,
  ): Promise<ConversationResponseDto> {
    const viewerParticipant = await this.assertParticipant(
      conversationId,
      viewerId,
    );

    const conversation = await this.conversationsRepository.findOne({
      where: { id: conversationId },
      relations: {
        participants: { user: { profile: true } },
        lastMessage: { sender: { profile: true }, attachments: true },
      },
    });

    if (!conversation) {
      throw new NotFoundException('Conversation not found');
    }

    const unreadCount = await this.countUnreadMessages(
      conversationId,
      viewerId,
      viewerParticipant.lastReadAt,
    );

    return this.serializeConversation(
      conversation,
      viewerParticipant,
      unreadCount,
    );
  }

  async listConversations(userId: string, query: ListConversationsQueryDto) {
    const page = query.page ?? 1;
    const limit = query.limit ?? 20;
    const archived = query.archived ?? false;
    const searchTerm = query.search?.trim();

    const qb = this.conversationsRepository
      .createQueryBuilder('conversation')
      .innerJoin(
        'conversation.participants',
        'viewerPart',
        'viewerPart.userId = :userId AND viewerPart.isDeleted = false AND viewerPart.isArchived = :archived',
        { userId, archived },
      )
      .leftJoinAndSelect('conversation.participants', 'participants')
      .leftJoinAndSelect('participants.user', 'participantUser')
      .leftJoinAndSelect('participantUser.profile', 'participantProfile')
      .leftJoinAndSelect('conversation.lastMessage', 'lastMessage')
      .leftJoinAndSelect('lastMessage.sender', 'lastMessageSender')
      .leftJoinAndSelect('lastMessageSender.profile', 'lastMessageSenderProfile')
      .leftJoinAndSelect('lastMessage.attachments', 'lastMessageAttachments');

    if (searchTerm) {
      const pattern = `%${searchTerm}%`;
      qb.andWhere(
        `(
          EXISTS (
            SELECT 1 FROM conversation_participants cp
            INNER JOIN users u ON u.id = cp.user_id
            LEFT JOIN profiles p ON p.user_id = u.id
            WHERE cp.conversation_id = conversation.id
              AND cp.user_id != :userId
              AND (u.username ILIKE :pattern OR p.full_name ILIKE :pattern)
          )
          OR conversation.title ILIKE :pattern
          OR (lastMessage.deleted_at IS NULL AND lastMessage.content ILIKE :pattern)
        )`,
        { userId, pattern },
      );
    }

    qb.orderBy('conversation.updatedAt', 'DESC')
      .skip((page - 1) * limit)
      .take(limit);

    const [conversations, total] = await qb.getManyAndCount();

    const unreadCounts = await this.computeUnreadCountsBatch(
      conversations,
      userId,
    );

    const items = conversations.map((conversation) => {
      const viewerPart = (conversation.participants ?? []).find(
        (p) => p.userId === userId,
      )!;
      return this.serializeConversation(
        conversation,
        viewerPart,
        unreadCounts.get(conversation.id) ?? 0,
      );
    });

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

  async getTotalUnreadCount(userId: string): Promise<{ unreadCount: number }> {
    const parts = await this.participantsRepository.find({
      where: { userId, isDeleted: false, isArchived: false },
    });
    if (parts.length === 0) {
      return { unreadCount: 0 };
    }

    let total = 0;
    for (const part of parts) {
      total += await this.countUnreadMessages(
        part.conversationId,
        userId,
        part.lastReadAt,
      );
    }
    return { unreadCount: total };
  }

  async updatePreferences(
    conversationId: string,
    userId: string,
    dto: UpdateConversationPreferencesDto,
  ): Promise<{
    conversationId: string;
    isMuted: boolean;
    isArchived: boolean;
    isDeleted: boolean;
  }> {
    const participant = await this.assertParticipant(conversationId, userId);

    if (dto.isMuted !== undefined) {
      participant.isMuted = dto.isMuted;
    }
    if (dto.isArchived !== undefined) {
      participant.isArchived = dto.isArchived;
    }
    if (dto.isDeleted !== undefined) {
      participant.isDeleted = dto.isDeleted;
    }

    await this.participantsRepository.save(participant);

    return {
      conversationId,
      isMuted: participant.isMuted,
      isArchived: participant.isArchived,
      isDeleted: participant.isDeleted,
    };
  }

  async uploadAttachment(
    uploaderId: string,
    file: Express.Multer.File,
  ): Promise<MessageAttachmentDto> {
    if (!file || !file.buffer) {
      throw new BadRequestException('No attachment file provided');
    }

    const maxImageSizeBytes = this.configService.get<number>(
      'media.maxImageSizeBytes',
      10 * 1024 * 1024,
    );
    const maxVideoSizeBytes = this.configService.get<number>(
      'media.maxVideoSizeBytes',
      50 * 1024 * 1024,
    );
    const maxDocumentSizeBytes = this.configService.get<number>(
      'media.maxFileSizeBytes',
      25 * 1024 * 1024,
    );

    const validated = validateChatAttachmentBuffer(
      file.buffer,
      file.mimetype ?? '',
      file.originalname ?? 'attachment',
      {
        maxImageSizeBytes,
        maxVideoSizeBytes,
        maxDocumentSizeBytes,
      },
    );

    const storageKey = `chat/${uploaderId}/${randomUUID()}.${validated.extension}`;
    const uploaded = await this.storageProvider.upload({
      key: storageKey,
      buffer: file.buffer,
      mimeType: validated.mimeType,
      mediaType: validated.mediaType as unknown as
        | import('../../media/entities/post-media.entity.js').MediaType
        | 'FILE',
    });

    const sanitizedName = sanitizeFileName(
      file.originalname || `attachment.${validated.extension}`,
    );

    const entity = this.attachmentsRepository.create({
      messageId: null,
      uploaderId,
      mediaType: validated.mediaType as ChatAttachmentMediaType,
      mediaUrl: uploaded.url,
      thumbnailUrl: uploaded.thumbnailUrl ?? null,
      storageKey: uploaded.storageKey,
      fileName: sanitizedName,
      fileSize: String(file.buffer.length),
      mimeType: validated.mimeType,
    });

    const saved = await this.attachmentsRepository.save(entity);
    return serializeAttachment(saved);
  }

  async getAuthorizedAttachment(
    attachmentId: string,
    requesterId: string,
  ): Promise<MessageAttachmentDto & { storageKey: string }> {
    const attachment = await this.attachmentsRepository.findOne({
      where: { id: attachmentId },
      relations: { message: true },
    });

    if (!attachment) {
      throw new NotFoundException('Attachment not found');
    }

    if (attachment.messageId && attachment.message) {
      await this.assertParticipant(
        attachment.message.conversationId,
        requesterId,
      );
    } else if (attachment.uploaderId !== requesterId) {
      throw new ForbiddenException('You do not have access to this attachment');
    }

    return {
      ...serializeAttachment(attachment),
      storageKey: attachment.storageKey,
    };
  }

  async getActiveParticipantsForConversation(
    conversationId: string,
  ): Promise<ConversationParticipant[]> {
    return this.participantsRepository.find({
      where: { conversationId },
    });
  }

  async restoreDeletedParticipants(conversationId: string): Promise<void> {
    await this.participantsRepository.update(
      { conversationId, isDeleted: true },
      { isDeleted: false },
    );
  }

  async touchLastMessage(
    conversationId: string,
    messageId: string,
  ): Promise<void> {
    await this.conversationsRepository.update(
      { id: conversationId },
      { lastMessageId: messageId, updatedAt: new Date() },
    );
  }

  private async countUnreadMessages(
    conversationId: string,
    viewerId: string,
    lastReadAt: Date | null,
  ): Promise<number> {
    const qb = this.messagesRepository
      .createQueryBuilder('msg')
      .where('msg.conversationId = :conversationId', { conversationId })
      .andWhere('msg.senderId != :viewerId', { viewerId })
      .andWhere('msg.deletedAt IS NULL');

    if (lastReadAt) {
      qb.andWhere('msg.createdAt > :lastReadAt', { lastReadAt });
    }

    return qb.getCount();
  }

  private async computeUnreadCountsBatch(
    conversations: Conversation[],
    viewerId: string,
  ): Promise<Map<string, number>> {
    const counts = new Map<string, number>();
    if (conversations.length === 0) {
      return counts;
    }

    const pairs = conversations.map((c) => {
      const part = (c.participants ?? []).find((p) => p.userId === viewerId);
      return { id: c.id, lastReadAt: part?.lastReadAt ?? null };
    });

    await Promise.all(
      pairs.map(async (pair) => {
        const count = await this.countUnreadMessages(
          pair.id,
          viewerId,
          pair.lastReadAt,
        );
        counts.set(pair.id, count);
      }),
    );

    return counts;
  }

  private serializeConversation(
    conversation: Conversation,
    viewerParticipant: ConversationParticipant,
    unreadCount: number,
  ): ConversationResponseDto {
    const participants = (conversation.participants ?? []).map((p) =>
      this.serializeChatUser(p.user, p.userId),
    );
    const otherParticipant =
      conversation.type === ConversationType.DIRECT
        ? (participants.find((p) => p.id !== viewerParticipant.userId) ?? null)
        : null;

    const lastMsg = conversation.lastMessage;
    const serializedLastMessage: MessageResponseDto | null = lastMsg
      ? {
          id: lastMsg.id,
          conversationId: lastMsg.conversationId,
          senderId: lastMsg.senderId,
          sender: this.serializeChatUser(lastMsg.sender, lastMsg.senderId),
          clientMessageId: lastMsg.clientMessageId,
          type: lastMsg.type,
          content: lastMsg.deletedAt ? null : lastMsg.content,
          status: lastMsg.status,
          deliveredAt: lastMsg.deliveredAt,
          readAt: lastMsg.readAt,
          isDeleted: lastMsg.deletedAt !== null,
          editedAt: lastMsg.editedAt,
          deletedAt: lastMsg.deletedAt,
          createdAt: lastMsg.createdAt,
          updatedAt: lastMsg.updatedAt,
          replyToMessageId: lastMsg.replyToMessageId,
          replyTo: null,
          sharedPostId: lastMsg.deletedAt ? null : lastMsg.sharedPostId,
          sharedPost: null,
          attachments: lastMsg.deletedAt
            ? []
            : (lastMsg.attachments ?? []).map(serializeAttachment),
          reactions: [],
        }
      : null;

    return {
      id: conversation.id,
      type: conversation.type,
      title: conversation.title ?? null,
      imageUrl: conversation.imageUrl ?? null,
      otherParticipant,
      participants,
      lastMessage: serializedLastMessage,
      unreadCount,
      isMuted: viewerParticipant.isMuted,
      isArchived: viewerParticipant.isArchived,
      lastReadMessageId: viewerParticipant.lastReadMessageId,
      lastReadAt: viewerParticipant.lastReadAt,
      createdAt: conversation.createdAt,
      updatedAt: conversation.updatedAt,
    };
  }

  serializeChatUser(
    user: User | undefined | null,
    fallbackId: string,
  ): ChatUserDto {
    const id = user?.id ?? fallbackId;
    return {
      id,
      username: user?.username ?? 'unknown',
      fullName: user?.profile?.fullName ?? user?.username ?? 'User',
      avatarUrl: user?.profile?.avatarUrl ?? null,
      isOnline: this.presenceService.isUserOnline(id),
      lastSeenAt: this.presenceService.getLastSeenAt(id),
    };
  }
}

export function serializeAttachment(
  attachment: MessageAttachment,
): MessageAttachmentDto {
  return {
    id: attachment.id,
    mediaType: attachment.mediaType,
    mediaUrl: attachment.mediaUrl,
    thumbnailUrl: attachment.thumbnailUrl ?? null,
    fileName: attachment.fileName,
    fileSize: Number(attachment.fileSize),
    mimeType: attachment.mimeType,
    createdAt: attachment.createdAt,
  };
}

export function buildDirectConversationKey(
  userAId: string,
  userBId: string,
): string {
  return [userAId, userBId].sort().join(':');
}

function sanitizeFileName(name: string): string {
  const base = name.split(/[/\\]/).pop() ?? 'attachment';
  const cleaned = base.replace(/[^\w.\-() ]+/g, '_').trim();
  return (cleaned || 'attachment').slice(0, 200);
}

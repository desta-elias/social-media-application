import { BadRequestException, ForbiddenException } from '@nestjs/common';
import { randomUUID } from 'node:crypto';
import type { DataSource, Repository } from 'typeorm';
import { NotificationType } from '../notifications/entities/notification.entity.js';
import type { NotificationsService } from '../notifications/notifications.service.js';
import { Post, PostVisibility } from '../posts/entities/post.entity.js';
import type { PostPresenterService } from '../posts/post-presenter.service.js';
import { User } from '../users/entities/user.entity.js';
import { ConversationParticipant } from './entities/conversation-participant.entity.js';
import { Conversation } from './entities/conversation.entity.js';
import { MessageAttachment } from './entities/message-attachment.entity.js';
import { MessageReaction } from './entities/message-reaction.entity.js';
import {
  Message,
  MessageDeliveryStatus,
  MessageType,
} from './entities/message.entity.js';
import type { ChatService } from './services/chat.service.js';
import { MessageService } from './services/message.service.js';
import { PresenceService } from './services/presence.service.js';

describe('MessageService', () => {
  let service: MessageService;
  let messagesRepo: Record<string, ReturnType<typeof vi.fn>>;
  let attachmentsRepo: Record<string, ReturnType<typeof vi.fn>>;
  let reactionsRepo: Record<string, ReturnType<typeof vi.fn>>;
  let participantsRepo: Record<string, ReturnType<typeof vi.fn>>;
  let postsRepo: Record<string, ReturnType<typeof vi.fn>>;
  let chatService: Record<string, ReturnType<typeof vi.fn>>;
  let postPresenter: Record<string, ReturnType<typeof vi.fn>>;
  let notificationsService: Record<string, ReturnType<typeof vi.fn>>;
  let presenceService: PresenceService;

  const userA = randomUUID();
  const userB = randomUUID();
  const convId = randomUUID();

  beforeEach(() => {
    messagesRepo = {
      findOne: vi.fn(),
      save: vi.fn(async (m: Message) => m),
      update: vi.fn(),
      createQueryBuilder: vi.fn(),
    };
    attachmentsRepo = {
      find: vi.fn(),
      update: vi.fn(),
    };
    reactionsRepo = {
      findOne: vi.fn(),
      find: vi.fn().mockResolvedValue([]),
      create: vi.fn((d: Partial<MessageReaction>) =>
        Object.assign(new MessageReaction(), { id: randomUUID(), ...d }),
      ),
      save: vi.fn(async (r: MessageReaction) => r),
      delete: vi.fn(),
    };
    participantsRepo = {
      find: vi.fn().mockResolvedValue([
        Object.assign(new ConversationParticipant(), {
          conversationId: convId,
          userId: userB,
          isMuted: false,
        }),
      ]),
      update: vi.fn(),
    };
    postsRepo = {
      findOne: vi.fn(),
    };
    chatService = {
      assertParticipant: vi.fn().mockResolvedValue({}),
      serializeChatUser: vi.fn((u: User | undefined, id: string) => ({
        id: u?.id ?? id,
        username: u?.username ?? 'user',
        fullName: u?.username ?? 'User',
        avatarUrl: null,
        isOnline: false,
        lastSeenAt: null,
      })),
    };
    postPresenter = {
      canViewPost: vi.fn().mockResolvedValue(true),
    };
    notificationsService = {
      createNotification: vi.fn().mockResolvedValue(null),
      markConversationNotificationsRead: vi.fn().mockResolvedValue(1),
    };
    presenceService = new PresenceService();

    const dataSource = {
      transaction: vi.fn(async (cb: (m: unknown) => Promise<unknown>) => {
        const manager = {
          getRepository: vi.fn((entity: unknown) => {
            if (entity === Message) {
              return {
                create: vi.fn((d: Partial<Message>) =>
                  Object.assign(new Message(), {
                    id: randomUUID(),
                    createdAt: new Date(),
                    updatedAt: new Date(),
                    deletedAt: null,
                    editedAt: null,
                    deliveredAt: null,
                    readAt: null,
                    ...d,
                  }),
                ),
                save: vi.fn(async (m: Message) => m),
              };
            }
            if (entity === MessageAttachment) {
              return {
                find: attachmentsRepo.find,
                update: attachmentsRepo.update,
              };
            }
            if (entity === Conversation) {
              return { update: vi.fn() };
            }
            return { update: vi.fn() };
          }),
        };
        return cb(manager);
      }),
    } as unknown as DataSource;

    service = new MessageService(
      messagesRepo as unknown as Repository<Message>,
      attachmentsRepo as unknown as Repository<MessageAttachment>,
      reactionsRepo as unknown as Repository<MessageReaction>,
      participantsRepo as unknown as Repository<ConversationParticipant>,
      postsRepo as unknown as Repository<Post>,
      dataSource,
      chatService as unknown as ChatService,
      postPresenter as unknown as PostPresenterService,
      notificationsService as unknown as NotificationsService,
      presenceService,
    );
  });

  it('sends a message, avoids duplicate on matching clientMessageId, and skips NEW_MESSAGE notification when recipient is viewing', async () => {
    const clientMsgId = 'client-msg-1';
    const createdEntity = Object.assign(new Message(), {
      id: randomUUID(),
      conversationId: convId,
      senderId: userA,
      clientMessageId: clientMsgId,
      type: MessageType.TEXT,
      content: 'Hello Bob',
      status: MessageDeliveryStatus.SENT,
      createdAt: new Date(),
      updatedAt: new Date(),
      deletedAt: null,
      editedAt: null,
      deliveredAt: null,
      readAt: null,
      attachments: [],
      reactions: [],
    });

    messagesRepo.findOne
      .mockResolvedValueOnce(null)
      .mockResolvedValueOnce(createdEntity);

    const first = await service.sendMessage(convId, userA, {
      type: MessageType.TEXT,
      content: 'Hello Bob',
      clientMessageId: clientMsgId,
    });
    expect(first.isDuplicate).toBe(false);
    expect(first.message.content).toBe('Hello Bob');
    expect(notificationsService.createNotification).toHaveBeenCalledWith(
      expect.objectContaining({
        recipientId: userB,
        actorId: userA,
        type: NotificationType.NEW_MESSAGE,
        entityId: convId,
      }),
    );

    // Duplicate send with same clientMessageId
    messagesRepo.findOne.mockResolvedValue(createdEntity);
    const dup = await service.sendMessage(convId, userA, {
      type: MessageType.TEXT,
      content: 'Hello Bob',
      clientMessageId: clientMsgId,
    });
    expect(dup.isDuplicate).toBe(true);
    expect(dup.message.id).toBe(first.message.id);

    // Active conversation viewer suppresses notification
    notificationsService.createNotification.mockClear();
    presenceService.registerConnection(userB, 'sock-b');
    presenceService.setActiveConversation('sock-b', convId);
    messagesRepo.findOne
      .mockResolvedValueOnce(null)
      .mockResolvedValueOnce(createdEntity);
    await service.sendMessage(convId, userA, {
      type: MessageType.TEXT,
      content: 'Hey again',
      clientMessageId: 'client-msg-2',
    });
    expect(notificationsService.createNotification).not.toHaveBeenCalled();
  });

  it('rejects reply targets from a different conversation', async () => {
    messagesRepo.findOne.mockResolvedValue(
      Object.assign(new Message(), {
        id: randomUUID(),
        conversationId: randomUUID(), // different conversation!
      }),
    );

    await expect(
      service.sendMessage(convId, userA, {
        type: MessageType.TEXT,
        content: 'Reply',
        replyToMessageId: randomUUID(),
      }),
    ).rejects.toThrow(BadRequestException);
  });

  it('enforces owner-only edit and soft-delete', async () => {
    const msg = Object.assign(new Message(), {
      id: randomUUID(),
      conversationId: convId,
      senderId: userA,
      type: MessageType.TEXT,
      content: 'Original',
      status: MessageDeliveryStatus.SENT,
      createdAt: new Date(),
      updatedAt: new Date(),
      deletedAt: null,
      editedAt: null,
    });
    messagesRepo.findOne.mockResolvedValue(msg);

    await expect(
      service.editMessage(msg.id, userB, { content: 'Hacked' }),
    ).rejects.toThrow(ForbiddenException);

    await expect(service.deleteMessage(msg.id, userB)).rejects.toThrow(
      ForbiddenException,
    );

    const edited = await service.editMessage(msg.id, userA, {
      content: 'Edited text',
    });
    expect(edited.content).toBe('Edited text');
    expect(edited.editedAt).toBeTruthy();

    const deleted = await service.deleteMessage(msg.id, userA);
    expect(deleted.isDeleted).toBe(true);
    expect(deleted.content).toBeNull();

    await expect(
      service.editMessage(msg.id, userA, { content: 'After delete' }),
    ).rejects.toThrow(BadRequestException);
  });

  it('marks messages as read and clears NEW_MESSAGE notifications for the conversation', async () => {
    const unreadId = randomUUID();
    const selectQb = {
      where: vi.fn().mockReturnThis(),
      andWhere: vi.fn().mockReturnThis(),
      select: vi.fn().mockReturnThis(),
      getMany: vi.fn().mockResolvedValue([{ id: unreadId }]),
    };
    const updateQb = {
      update: vi.fn().mockReturnThis(),
      set: vi.fn().mockReturnThis(),
      where: vi.fn().mockReturnThis(),
      execute: vi.fn().mockResolvedValue({ affected: 1 }),
    };
    messagesRepo.findOne.mockResolvedValue(
      Object.assign(new Message(), {
        id: unreadId,
        conversationId: convId,
        createdAt: new Date(),
      }),
    );
    messagesRepo.createQueryBuilder
      .mockReturnValueOnce(selectQb)
      .mockReturnValueOnce(updateQb);

    const result = await service.markRead(convId, userB, unreadId);
    expect(result.updatedMessageIds).toEqual([unreadId]);
    expect(
      notificationsService.markConversationNotificationsRead,
    ).toHaveBeenCalledWith(userB, convId);
  });

  it('respects PostPresenterService.canViewPost when serializing a shared post', async () => {
    const postId = randomUUID();
    const privatePost = Object.assign(new Post(), {
      id: postId,
      userId: randomUUID(),
      caption: 'Secret caption',
      visibility: PostVisibility.PRIVATE,
      deletedAt: null,
      media: [],
    });

    const msg = Object.assign(new Message(), {
      id: randomUUID(),
      conversationId: convId,
      senderId: userA,
      type: MessageType.POST_SHARE,
      sharedPostId: postId,
      sharedPost: privatePost,
      status: MessageDeliveryStatus.SENT,
      createdAt: new Date(),
      updatedAt: new Date(),
      deletedAt: null,
      attachments: [],
      reactions: [],
    });

    messagesRepo.findOne.mockResolvedValue(msg);
    postPresenter.canViewPost.mockResolvedValue(false);

    const serialized = await service.serializeMessageForViewer(msg.id, userB);
    expect(serialized.sharedPost).toEqual({
      id: postId,
      available: false,
      caption: null,
      authorId: null,
      authorUsername: null,
      authorFullName: null,
      authorAvatarUrl: null,
      thumbnailUrl: null,
      mediaCount: 0,
    });
  });

  it('adds and removes reactions idempotently', async () => {
    const msgId = randomUUID();
    messagesRepo.findOne.mockResolvedValue(
      Object.assign(new Message(), {
        id: msgId,
        conversationId: convId,
        deletedAt: null,
      }),
    );
    reactionsRepo.findOne.mockResolvedValue(null);
    reactionsRepo.find.mockResolvedValue([
      Object.assign(new MessageReaction(), {
        messageId: msgId,
        userId: userA,
        emoji: '🔥',
      }),
    ]);

    const added = await service.addReaction(msgId, userA, '🔥');
    expect(added.reactions).toEqual([
      {
        emoji: '🔥',
        count: 1,
        reactedByMe: true,
        userIds: [userA],
      },
    ]);

    reactionsRepo.find.mockResolvedValue([]);
    const removed = await service.removeReaction(msgId, userA, '🔥');
    expect(removed.reactions).toEqual([]);
  });
});

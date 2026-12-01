import {
  INestApplication,
  ValidationPipe,
  VersioningType,
} from '@nestjs/common';
import { ConfigModule, ConfigService } from '@nestjs/config';
import { JwtModule, JwtService } from '@nestjs/jwt';
import { PassportModule } from '@nestjs/passport';
import { Test } from '@nestjs/testing';
import { getRepositoryToken } from '@nestjs/typeorm';
import { randomUUID } from 'node:crypto';
import { io as ioClient, type Socket as ClientSocket } from 'socket.io-client';
import request from 'supertest';
import type { App } from 'supertest/types.js';
import { DataSource } from 'typeorm';
import { AuthController } from '../src/auth/auth.controller.js';
import { AuthService } from '../src/auth/auth.service.js';
import { RefreshToken } from '../src/auth/entities/refresh-token.entity.js';
import { JwtStrategy } from '../src/auth/strategies/jwt.strategy.js';
import { Bookmark } from '../src/bookmarks/entities/bookmark.entity.js';
import { ChatController } from '../src/chat/controllers/chat.controller.js';
import { ConversationParticipant } from '../src/chat/entities/conversation-participant.entity.js';
import {
  Conversation,
  ConversationType,
} from '../src/chat/entities/conversation.entity.js';
import { MessageAttachment } from '../src/chat/entities/message-attachment.entity.js';
import { MessageReaction } from '../src/chat/entities/message-reaction.entity.js';
import {
  Message,
  MessageDeliveryStatus,
  MessageType,
} from '../src/chat/entities/message.entity.js';
import { ChatGateway } from '../src/chat/gateways/chat.gateway.js';
import { ChatService } from '../src/chat/services/chat.service.js';
import { MessageService } from '../src/chat/services/message.service.js';
import { PresenceService } from '../src/chat/services/presence.service.js';
import { Comment } from '../src/comments/entities/comment.entity.js';
import { AllExceptionsFilter } from '../src/common/filters/http-exception.filter.js';
import { TransformResponseInterceptor } from '../src/common/interceptors/transform-response.interceptor.js';
import authConfig from '../src/config/auth.config.js';
import mediaConfig from '../src/config/media.config.js';
import { Follow } from '../src/follows/entities/follow.entity.js';
import { Like } from '../src/likes/entities/like.entity.js';
import { PostMedia } from '../src/media/entities/post-media.entity.js';
import { MediaService } from '../src/media/media.service.js';
import { MEDIA_STORAGE_PROVIDER } from '../src/media/storage/media-storage.interface.js';
import { Notification } from '../src/notifications/entities/notification.entity.js';
import { NotificationsController } from '../src/notifications/notifications.controller.js';
import { NotificationsService } from '../src/notifications/notifications.service.js';
import { Post, PostVisibility } from '../src/posts/entities/post.entity.js';
import { PostPresenterService } from '../src/posts/post-presenter.service.js';
import { PostsController } from '../src/posts/posts.controller.js';
import { PostsService } from '../src/posts/posts.service.js';
import { Profile } from '../src/profiles/entities/profile.entity.js';
import { User } from '../src/users/entities/user.entity.js';
import { UsersService } from '../src/users/users.service.js';

function waitForEvent<T = unknown>(
  socket: ClientSocket,
  event: string,
  timeoutMs = 3000,
): Promise<T> {
  return new Promise((resolve, reject) => {
    const timer = setTimeout(() => {
      reject(new Error(`Timed out waiting for socket event "${event}"`));
    }, timeoutMs);
    socket.once(event, (data: T) => {
      clearTimeout(timer);
      resolve(data);
    });
  });
}

function emitWithAck<T = unknown>(
  socket: ClientSocket,
  event: string,
  payload: unknown,
): Promise<{ success: boolean; data?: T; error?: { message: string } }> {
  return new Promise((resolve) => {
    socket.emit(
      event,
      payload,
      (res: { success: boolean; data?: T; error?: { message: string } }) => {
        resolve(res);
      },
    );
  });
}

describe('Real-Time Chat & Messaging Integration (e2e)', () => {
  let app: INestApplication<App>;
  let baseUrl: string;
  let jwtService: JwtService;
  const openSockets: ClientSocket[] = [];

  beforeEach(async () => {
    const users: User[] = [];
    const profiles: Profile[] = [];
    const refreshTokens: RefreshToken[] = [];
    const posts: Post[] = [];
    const mediaItems: PostMedia[] = [];
    const follows: Follow[] = [];
    const notifications: Notification[] = [];
    const conversations: Conversation[] = [];
    const participants: ConversationParticipant[] = [];
    const messages: Message[] = [];
    const chatAttachments: MessageAttachment[] = [];
    const reactions: MessageReaction[] = [];

    const hydrateUser = (u: User): User =>
      Object.assign(new User(), u, {
        profile: profiles.find((p) => p.userId === u.id),
      });

    const hydratePost = (p: Post): Post => {
      const author = users.find((u) => u.id === p.userId);
      return Object.assign(new Post(), p, {
        user: author ? hydrateUser(author) : undefined,
        media: mediaItems.filter((m) => m.postId === p.id),
      });
    };

    const hydrateMessage = (m: Message): Message => {
      const sender = users.find((u) => u.id === m.senderId);
      const replyTarget = m.replyToMessageId
        ? messages.find((x) => x.id === m.replyToMessageId)
        : undefined;
      const shared = m.sharedPostId
        ? posts.find((p) => p.id === m.sharedPostId)
        : undefined;

      return Object.assign(new Message(), m, {
        sender: sender ? hydrateUser(sender) : undefined,
        attachments: chatAttachments.filter((a) => a.messageId === m.id),
        reactions: reactions.filter((r) => r.messageId === m.id),
        replyToMessage: replyTarget
          ? Object.assign(new Message(), replyTarget, {
              sender: users.find((u) => u.id === replyTarget.senderId),
            })
          : null,
        sharedPost: shared ? hydratePost(shared) : null,
      });
    };

    const hydrateConversation = (c: Conversation): Conversation => {
      const last = c.lastMessageId
        ? messages.find((m) => m.id === c.lastMessageId)
        : undefined;
      return Object.assign(new Conversation(), c, {
        participants: participants
          .filter((p) => p.conversationId === c.id)
          .map((p) =>
            Object.assign(new ConversationParticipant(), p, {
              user: users.find((u) => u.id === p.userId)
                ? hydrateUser(users.find((u) => u.id === p.userId)!)
                : undefined,
            }),
          ),
        lastMessage: last ? hydrateMessage(last) : null,
      });
    };

    const userRepo = {
      findOne: vi.fn(async ({ where }: { where: Record<string, unknown> }) => {
        const found = users.find((u) =>
          Object.entries(where).every(
            ([k, v]) => (u as unknown as Record<string, unknown>)[k] === v,
          ),
        );
        return found ? hydrateUser(found) : null;
      }),
      create: vi.fn((d: Partial<User>) =>
        Object.assign(new User(), {
          id: randomUUID(),
          isActive: true,
          emailVerified: false,
          createdAt: new Date(),
          updatedAt: new Date(),
          ...d,
        }),
      ),
      save: vi.fn(async (entity: User) => {
        users.push(entity);
        return entity;
      }),
    };

    const profileRepo = {
      create: vi.fn((d: Partial<Profile>) =>
        Object.assign(new Profile(), {
          id: randomUUID(),
          isPrivate: false,
          updatedAt: new Date(),
          ...d,
        }),
      ),
      save: vi.fn(async (entity: Profile) => {
        profiles.push(entity);
        return entity;
      }),
    };

    const tokenRepo = {
      create: vi.fn((d: Partial<RefreshToken>) =>
        Object.assign(new RefreshToken(), {
          id: randomUUID(),
          createdAt: new Date(),
          ...d,
        }),
      ),
      save: vi.fn(async (t: RefreshToken) => {
        refreshTokens.push(t);
        return t;
      }),
    };

    const postRepo = {
      create: vi.fn((d: Partial<Post>) =>
        Object.assign(new Post(), {
          id: randomUUID(),
          deletedAt: null,
          createdAt: new Date(),
          updatedAt: new Date(),
          ...d,
        }),
      ),
      save: vi.fn(async (p: Post) => {
        posts.push(p);
        return p;
      }),
      findOne: vi.fn(async ({ where }: { where: { id: string } }) => {
        const found = posts.find((p) => p.id === where.id);
        return found ? hydratePost(found) : null;
      }),
    };

    const mediaRepo = {
      find: vi.fn(async () => []),
      save: vi.fn(async (m: PostMedia[]) => m),
    };

    const likeRepo = {
      createQueryBuilder: vi.fn(() => ({
        select: vi.fn().mockReturnThis(),
        addSelect: vi.fn().mockReturnThis(),
        where: vi.fn().mockReturnThis(),
        groupBy: vi.fn().mockReturnThis(),
        getRawMany: vi.fn().mockResolvedValue([]),
      })),
      find: vi.fn().mockResolvedValue([]),
    };

    const commentRepo = {
      createQueryBuilder: vi.fn(() => ({
        select: vi.fn().mockReturnThis(),
        addSelect: vi.fn().mockReturnThis(),
        where: vi.fn().mockReturnThis(),
        andWhere: vi.fn().mockReturnThis(),
        groupBy: vi.fn().mockReturnThis(),
        getRawMany: vi.fn().mockResolvedValue([]),
      })),
    };

    const bookmarkRepo = {
      find: vi.fn().mockResolvedValue([]),
    };

    const followRepo = {
      findOne: vi.fn(
        async ({
          where,
        }: {
          where: { followerId: string; followingId: string; status: string };
        }) =>
          follows.find(
            (f) =>
              f.followerId === where.followerId &&
              f.followingId === where.followingId &&
              f.status === where.status,
          ) ?? null,
      ),
    };

    const notificationRepo = {
      create: vi.fn((d: Partial<Notification>) =>
        Object.assign(new Notification(), {
          id: randomUUID(),
          createdAt: new Date(),
          isRead: false,
          ...d,
        }),
      ),
      save: vi.fn(async (n: Notification) => {
        notifications.push(n);
        return n;
      }),
      findOne: vi.fn().mockResolvedValue(null),
      update: vi.fn(async (criteria: Record<string, unknown>, patch: Partial<Notification>) => {
        let affected = 0;
        for (const n of notifications) {
          const matches = Object.entries(criteria).every(
            ([k, v]) => (n as unknown as Record<string, unknown>)[k] === v,
          );
          if (matches) {
            Object.assign(n, patch);
            affected++;
          }
        }
        return { affected };
      }),
      count: vi.fn(
        async ({ where }: { where: { recipientId: string; isRead: boolean } }) =>
          notifications.filter(
            (n) => n.recipientId === where.recipientId && n.isRead === where.isRead,
          ).length,
      ),
      createQueryBuilder: vi.fn(() => {
        let targetUserId = '';
        const qb = {
          leftJoinAndSelect: vi.fn().mockReturnThis(),
          where: vi.fn((_q: string, p: { userId: string }) => {
            targetUserId = p.userId;
            return qb;
          }),
          orderBy: vi.fn().mockReturnThis(),
          skip: vi.fn().mockReturnThis(),
          take: vi.fn().mockReturnThis(),
          getManyAndCount: vi.fn(async () => {
            const list = notifications
              .filter((n) => n.recipientId === targetUserId)
              .map((n) => {
                const actor = users.find((u) => u.id === n.actorId);
                return Object.assign(new Notification(), n, {
                  actor: actor ? hydrateUser(actor) : undefined,
                });
              });
            return [list, list.length];
          }),
        };
        return qb;
      }),
    };

    const conversationRepo = {
      findOne: vi.fn(
        async ({ where }: { where: { id?: string; directKey?: string } }) => {
          const found = conversations.find(
            (c) =>
              (where.id ? c.id === where.id : true) &&
              (where.directKey ? c.directKey === where.directKey : true),
          );
          return found ? hydrateConversation(found) : null;
        },
      ),
      exists: vi.fn(async ({ where }: { where: { id: string } }) =>
        conversations.some((c) => c.id === where.id),
      ),
      update: vi.fn(
        async ({ id }: { id: string }, patch: Partial<Conversation>) => {
          const conv = conversations.find((c) => c.id === id);
          if (conv) Object.assign(conv, patch);
          return { affected: conv ? 1 : 0 };
        },
      ),
      createQueryBuilder: vi.fn(() => {
        let viewerId = '';
        let archived = false;
        let searchPattern = '';
        const qb = {
          innerJoin: vi.fn(
            (
              _rel: string,
              _alias: string,
              _cond: string,
              params: { userId: string; archived: boolean },
            ) => {
              viewerId = params.userId;
              archived = params.archived;
              return qb;
            },
          ),
          leftJoinAndSelect: vi.fn().mockReturnThis(),
          andWhere: vi.fn((_cond: string, params: { pattern?: string }) => {
            if (params?.pattern) {
              searchPattern = params.pattern.replace(/%/g, '').toLowerCase();
            }
            return qb;
          }),
          orderBy: vi.fn().mockReturnThis(),
          skip: vi.fn().mockReturnThis(),
          take: vi.fn().mockReturnThis(),
          getManyAndCount: vi.fn(async () => {
            const matching = conversations
              .filter((c) =>
                participants.some(
                  (p) =>
                    p.conversationId === c.id &&
                    p.userId === viewerId &&
                    !p.isDeleted &&
                    p.isArchived === archived,
                ),
              )
              .map(hydrateConversation)
              .filter((c) => {
                if (!searchPattern) return true;
                const peerMatch = (c.participants ?? []).some(
                  (p) =>
                    p.userId !== viewerId &&
                    ((p.user?.username ?? '').toLowerCase().includes(searchPattern) ||
                      (p.user?.profile?.fullName ?? '')
                        .toLowerCase()
                        .includes(searchPattern)),
                );
                const msgMatch = (c.lastMessage?.content ?? '')
                  .toLowerCase()
                  .includes(searchPattern);
                return peerMatch || msgMatch;
              })
              .sort((a, b) => b.updatedAt.getTime() - a.updatedAt.getTime());
            return [matching, matching.length];
          }),
        };
        return qb;
      }),
    };

    const participantRepo = {
      findOne: vi.fn(
        async ({
          where,
        }: {
          where: { conversationId: string; userId: string };
        }) =>
          participants.find(
            (p) =>
              p.conversationId === where.conversationId &&
              p.userId === where.userId,
          ) ?? null,
      ),
      find: vi.fn(
        async ({
          where,
        }: {
          where: Record<string, unknown>;
        }) => {
          return participants.filter((p) =>
            Object.entries(where).every(([k, v]) => {
              if (
                v &&
                typeof v === 'object' &&
                '_type' in (v as Record<string, unknown>)
              ) {
                // Handle TypeORM Not(senderId)
                const val = (v as { _value?: unknown })._value;
                return (p as unknown as Record<string, unknown>)[k] !== val;
              }
              return (p as unknown as Record<string, unknown>)[k] === v;
            }),
          );
        },
      ),
      save: vi.fn(async (entity: ConversationParticipant) => {
        const idx = participants.findIndex((p) => p.id === entity.id);
        if (idx >= 0) participants[idx] = entity;
        else participants.push(entity);
        return entity;
      }),
      update: vi.fn(
        async (
          where: Record<string, unknown>,
          patch: Partial<ConversationParticipant>,
        ) => {
          let affected = 0;
          for (const p of participants) {
            const matches = Object.entries(where).every(
              ([k, v]) => (p as unknown as Record<string, unknown>)[k] === v,
            );
            if (matches) {
              Object.assign(p, patch);
              affected++;
            }
          }
          return { affected };
        },
      ),
    };

    const messageRepo = {
      findOne: vi.fn(
        async ({ where }: { where: Record<string, unknown> }) => {
          const found = messages.find((m) =>
            Object.entries(where).every(
              ([k, v]) => (m as unknown as Record<string, unknown>)[k] === v,
            ),
          );
          return found ? hydrateMessage(found) : null;
        },
      ),
      save: vi.fn(async (m: Message) => {
        const idx = messages.findIndex((x) => x.id === m.id);
        if (idx >= 0) messages[idx] = m;
        else messages.push(m);
        return m;
      }),
      update: vi.fn(
        async (
          criteria: { id?: { _value?: string[] } },
          patch: Partial<Message>,
        ) => {
          const ids = criteria.id?._value ?? [];
          for (const m of messages) {
            if (ids.includes(m.id)) {
              Object.assign(m, patch);
            }
          }
          return { affected: ids.length };
        },
      ),
      createQueryBuilder: vi.fn(() => {
        let convId = '';
        let excludedSenderId = '';
        let statusEq: string | null = null;
        let statusNeq: string | null = null;
        let onlyNotDeleted = false;
        let lastReadAt: Date | null = null;
        let cutoffDate: Date | null = null;
        let searchPattern = '';
        let updateSet: Record<string, unknown> | null = null;
        let updateIds: string[] = [];

        const qb = {
          withDeleted: vi.fn().mockReturnThis(),
          leftJoinAndSelect: vi.fn().mockReturnThis(),
          where: vi.fn(
            (cond: string, params: Record<string, unknown> = {}) => {
              if (params.conversationId) {
                convId = params.conversationId as string;
              }
              if (cond.includes('IN (:...ids)') && Array.isArray(params.ids)) {
                updateIds = params.ids as string[];
              }
              return qb;
            },
          ),
          andWhere: vi.fn(
            (cond: string, params: Record<string, unknown> = {}) => {
              if (params.viewerId) excludedSenderId = params.viewerId as string;
              if (params.recipientId)
                excludedSenderId = params.recipientId as string;
              if (params.readerId) excludedSenderId = params.readerId as string;
              if (params.sentStatus) statusEq = params.sentStatus as string;
              if (params.readStatus) statusNeq = params.readStatus as string;
              if (cond.includes('deletedAt IS NULL')) onlyNotDeleted = true;
              if (params.lastReadAt) lastReadAt = params.lastReadAt as Date;
              if (params.cutoffDate) cutoffDate = params.cutoffDate as Date;
              if (params.pattern) {
                searchPattern = (params.pattern as string)
                  .replace(/%/g, '')
                  .toLowerCase();
              }
              return qb;
            },
          ),
          orderBy: vi.fn().mockReturnThis(),
          addOrderBy: vi.fn().mockReturnThis(),
          take: vi.fn().mockReturnThis(),
          select: vi.fn().mockReturnThis(),
          update: vi.fn().mockReturnThis(),
          set: vi.fn((patch: Record<string, unknown>) => {
            updateSet = patch;
            return qb;
          }),
          execute: vi.fn(async () => {
            if (updateSet) {
              for (const m of messages) {
                if (updateIds.includes(m.id)) {
                  m.status = MessageDeliveryStatus.READ;
                  m.readAt = updateSet.readAt as Date;
                  m.deliveredAt = m.deliveredAt ?? new Date();
                }
              }
            }
            return { affected: updateIds.length };
          }),
          getCount: vi.fn(async () => {
            return messages.filter(
              (m) =>
                m.conversationId === convId &&
                m.senderId !== excludedSenderId &&
                m.deletedAt === null &&
                (lastReadAt ? m.createdAt > lastReadAt : true),
            ).length;
          }),
          getMany: vi.fn(async () => {
            return messages
              .filter((m) => {
                if (convId && m.conversationId !== convId) return false;
                if (excludedSenderId && m.senderId === excludedSenderId)
                  return false;
                if (statusEq && m.status !== statusEq) return false;
                if (statusNeq && m.status === statusNeq) return false;
                if (onlyNotDeleted && m.deletedAt !== null) return false;
                if (cutoffDate && m.createdAt > cutoffDate) return false;
                if (
                  searchPattern &&
                  !(m.content ?? '').toLowerCase().includes(searchPattern)
                ) {
                  return false;
                }
                return true;
              })
              .sort((a, b) => b.createdAt.getTime() - a.createdAt.getTime())
              .map(hydrateMessage);
          }),
        };
        return qb;
      }),
    };

    const attachmentRepo = {
      create: vi.fn((d: Partial<MessageAttachment>) =>
        Object.assign(new MessageAttachment(), {
          id: randomUUID(),
          createdAt: new Date(),
          ...d,
        }),
      ),
      save: vi.fn(async (a: MessageAttachment) => {
        chatAttachments.push(a);
        return a;
      }),
      findOne: vi.fn(async ({ where }: { where: { id: string } }) => {
        const found = chatAttachments.find((a) => a.id === where.id);
        if (!found) return null;
        const msg = found.messageId
          ? messages.find((m) => m.id === found.messageId)
          : undefined;
        return Object.assign(new MessageAttachment(), found, {
          message: msg ?? null,
        });
      }),
    };

    const reactionRepo = {
      findOne: vi.fn(
        async ({
          where,
        }: {
          where: { messageId: string; userId: string; emoji: string };
        }) =>
          reactions.find(
            (r) =>
              r.messageId === where.messageId &&
              r.userId === where.userId &&
              r.emoji === where.emoji,
          ) ?? null,
      ),
      find: vi.fn(async ({ where }: { where: { messageId: string } }) =>
        reactions.filter((r) => r.messageId === where.messageId),
      ),
      create: vi.fn((d: Partial<MessageReaction>) =>
        Object.assign(new MessageReaction(), {
          id: randomUUID(),
          createdAt: new Date(),
          ...d,
        }),
      ),
      save: vi.fn(async (r: MessageReaction) => {
        reactions.push(r);
        return r;
      }),
      delete: vi.fn(
        async (where: { messageId: string; userId: string; emoji: string }) => {
          const idx = reactions.findIndex(
            (r) =>
              r.messageId === where.messageId &&
              r.userId === where.userId &&
              r.emoji === where.emoji,
          );
          if (idx >= 0) reactions.splice(idx, 1);
          return { affected: idx >= 0 ? 1 : 0 };
        },
      ),
    };

    const dataSource = {
      transaction: vi.fn(async (cb: (manager: unknown) => Promise<unknown>) => {
        const manager = {
          getRepository: vi.fn((entity: unknown) => {
            if (entity === User) return userRepo;
            if (entity === Profile) return profileRepo;
            if (entity === RefreshToken) return tokenRepo;
            if (entity === Post) return postRepo;
            if (entity === PostMedia) return mediaRepo;
            if (entity === Conversation) {
              return {
                create: vi.fn((d: Partial<Conversation>) =>
                  Object.assign(new Conversation(), {
                    id: randomUUID(),
                    type: ConversationType.DIRECT,
                    createdAt: new Date(),
                    updatedAt: new Date(),
                    ...d,
                  }),
                ),
                save: vi.fn(async (c: Conversation) => {
                  conversations.push(c);
                  return c;
                }),
                update: conversationRepo.update,
              };
            }
            if (entity === ConversationParticipant) {
              return {
                create: vi.fn((d: Partial<ConversationParticipant>) =>
                  Object.assign(new ConversationParticipant(), {
                    id: randomUUID(),
                    joinedAt: new Date(),
                    isMuted: false,
                    isArchived: false,
                    isDeleted: false,
                    lastReadAt: null,
                    lastReadMessageId: null,
                    lastDeliveredAt: null,
                    ...d,
                  }),
                ),
                save: vi.fn(async (list: ConversationParticipant[]) => {
                  participants.push(...list);
                  return list;
                }),
                update: participantRepo.update,
              };
            }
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
                save: messageRepo.save,
              };
            }
            if (entity === MessageAttachment) {
              return {
                find: vi.fn(async ({ where }: { where: { id: { _value: string[] } } }) => {
                  const ids = where.id._value;
                  return chatAttachments.filter((a) => ids.includes(a.id));
                }),
                update: vi.fn(
                  async (
                    where: { id: { _value: string[] } },
                    patch: Partial<MessageAttachment>,
                  ) => {
                    const ids = where.id._value;
                    for (const a of chatAttachments) {
                      if (ids.includes(a.id)) Object.assign(a, patch);
                    }
                    return { affected: ids.length };
                  },
                ),
              };
            }
            return {};
          }),
        };
        return cb(manager);
      }),
    };

    const storageMock = {
      upload: vi.fn(async (input: { key: string }) => ({
        url: `http://localhost:3000/uploads/${input.key}`,
        thumbnailUrl: null,
        storageKey: input.key,
      })),
      delete: vi.fn(),
    };

    const moduleRef = await Test.createTestingModule({
      imports: [
        ConfigModule.forRoot({
          isGlobal: true,
          load: [authConfig, mediaConfig],
        }),
        PassportModule.register({ defaultStrategy: 'jwt' }),
        JwtModule.registerAsync({
          inject: [ConfigService],
          useFactory: (configService: ConfigService) => ({
            secret: configService.getOrThrow<string>('auth.jwtAccessSecret'),
          }),
        }),
      ],
      controllers: [
        AuthController,
        PostsController,
        NotificationsController,
        ChatController,
      ],
      providers: [
        AuthService,
        UsersService,
        JwtStrategy,
        MediaService,
        PostsService,
        PostPresenterService,
        NotificationsService,
        PresenceService,
        ChatService,
        MessageService,
        ChatGateway,
        { provide: MEDIA_STORAGE_PROVIDER, useValue: storageMock },
        { provide: DataSource, useValue: dataSource },
        { provide: getRepositoryToken(User), useValue: userRepo },
        { provide: getRepositoryToken(Profile), useValue: profileRepo },
        { provide: getRepositoryToken(RefreshToken), useValue: tokenRepo },
        { provide: getRepositoryToken(Post), useValue: postRepo },
        { provide: getRepositoryToken(PostMedia), useValue: mediaRepo },
        { provide: getRepositoryToken(Like), useValue: likeRepo },
        { provide: getRepositoryToken(Comment), useValue: commentRepo },
        { provide: getRepositoryToken(Bookmark), useValue: bookmarkRepo },
        { provide: getRepositoryToken(Follow), useValue: followRepo },
        { provide: getRepositoryToken(Notification), useValue: notificationRepo },
        {
          provide: getRepositoryToken(Conversation),
          useValue: conversationRepo,
        },
        {
          provide: getRepositoryToken(ConversationParticipant),
          useValue: participantRepo,
        },
        { provide: getRepositoryToken(Message), useValue: messageRepo },
        {
          provide: getRepositoryToken(MessageAttachment),
          useValue: attachmentRepo,
        },
        {
          provide: getRepositoryToken(MessageReaction),
          useValue: reactionRepo,
        },
      ],
    }).compile();

    app = moduleRef.createNestApplication();
    app.setGlobalPrefix('api');
    app.enableVersioning({ type: VersioningType.URI, defaultVersion: '1' });
    app.useGlobalPipes(
      new ValidationPipe({
        whitelist: true,
        forbidNonWhitelisted: true,
        transform: true,
      }),
    );
    app.useGlobalInterceptors(new TransformResponseInterceptor());
    app.useGlobalFilters(new AllExceptionsFilter());

    await app.init();
    jwtService = moduleRef.get(JwtService);
    await app.listen(0);
    const address = app.getHttpServer().address();
    const port =
      typeof address === 'object' && address !== null ? address.port : 0;
    baseUrl = `http://127.0.0.1:${port}`;
  });

  afterEach(async () => {
    for (const sock of openSockets) {
      sock.disconnect();
    }
    openSockets.length = 0;
    await app.close();
  });

  async function registerUser(username: string) {
    const res = await request(app.getHttpServer())
      .post('/api/v1/auth/register')
      .send({
        email: `${username}@example.com`,
        username,
        password: 'Password123!',
        confirmPassword: 'Password123!',
        fullName: username.toUpperCase(),
      })
      .expect(201);
    return {
      userId: res.body.data.user.id as string,
      accessToken: res.body.data.accessToken as string,
    };
  }

  function connectSocket(token?: string): Promise<ClientSocket> {
    return new Promise((resolve, reject) => {
      const sock = ioClient(baseUrl, {
        transports: ['websocket'],
        auth: token ? { token } : undefined,
        reconnection: false,
      });
      openSockets.push(sock);
      sock.once('connection:ready', () => resolve(sock));
      sock.once('connect_error', (err) => reject(err));
      sock.once('disconnect', (reason) => {
        if (!sock.connected) {
          reject(new Error(`Disconnected: ${reason}`));
        }
      });
    });
  }

  it('covers real-time messaging, receipts, typing, edit/delete, reactions, attachments, post sharing, and security', async () => {
    const alice = await registerUser('alice_chat');
    const bob = await registerUser('bob_chat');
    const charlie = await registerUser('charlie_outsider');

    // 1. Unauthenticated socket is rejected
    const badSocket = ioClient(baseUrl, {
      transports: ['websocket'],
      auth: { token: 'invalid.jwt.token' },
      reconnection: false,
    });
    openSockets.push(badSocket);
    await expect(waitForEvent(badSocket, 'error')).resolves.toMatchObject({
      code: 'UNAUTHORIZED',
    });

    // 2. Self-chat is rejected
    await request(app.getHttpServer())
      .post('/api/v1/chat/conversations/direct')
      .set('Authorization', `Bearer ${alice.accessToken}`)
      .send({ targetUserId: alice.userId })
      .expect(400);

    // 3. Create direct conversation & prevent duplicate
    const convRes1 = await request(app.getHttpServer())
      .post('/api/v1/chat/conversations/direct')
      .set('Authorization', `Bearer ${alice.accessToken}`)
      .send({ targetUserId: bob.userId })
      .expect(201);
    const convId = convRes1.body.data.id as string;

    const convRes2 = await request(app.getHttpServer())
      .post('/api/v1/chat/conversations/direct')
      .set('Authorization', `Bearer ${bob.accessToken}`)
      .send({ targetUserId: alice.userId })
      .expect(201);
    expect(convRes2.body.data.id).toBe(convId);

    // 4. Connect Alice & Bob via Socket.IO; Bob receives user:online when Alice connects after him
    const bobSocket = await connectSocket(bob.accessToken);
    const aliceOnlinePromise = waitForEvent<{ userId: string; isOnline: boolean }>(
      bobSocket,
      'user:online',
    );
    const aliceSocket = await connectSocket(alice.accessToken);
    const onlineEvt = await aliceOnlinePromise;
    expect(onlineEvt).toMatchObject({ userId: alice.userId, isOnline: true });

    // Join conversation on Alice's socket only (Bob is NOT actively viewing -> notification should be created)
    await emitWithAck(aliceSocket, 'conversation:join', {
      conversationId: convId,
    });

    // 5. Real-time message send with ack + idempotency + NEW_MESSAGE notification
    const bobNewMsgPromise = waitForEvent<{
      id: string;
      content: string;
      status: string;
    }>(bobSocket, 'message:new');

    const sendAck = await emitWithAck<{ id: string; content: string }>(
      aliceSocket,
      'message:send',
      {
        conversationId: convId,
        type: MessageType.TEXT,
        content: 'Hey Bob, real-time hello!',
        clientMessageId: 'idem-001',
      },
    );
    expect(sendAck.success).toBe(true);
    const msgId = sendAck.data!.id;

    const receivedMsg = await bobNewMsgPromise;
    expect(receivedMsg.id).toBe(msgId);
    expect(receivedMsg.content).toBe('Hey Bob, real-time hello!');

    // Idempotent duplicate clientMessageId returns existing message without creating duplicate
    const dupAck = await emitWithAck<{ id: string }>(
      aliceSocket,
      'message:send',
      {
        conversationId: convId,
        type: MessageType.TEXT,
        content: 'Hey Bob, real-time hello!',
        clientMessageId: 'idem-001',
      },
    );
    expect(dupAck.data!.id).toBe(msgId);

    // Check Bob received NEW_MESSAGE notification & unread count is 1
    const bobUnread = await request(app.getHttpServer())
      .get('/api/v1/chat/unread-count')
      .set('Authorization', `Bearer ${bob.accessToken}`)
      .expect(200);
    expect(bobUnread.body.data.unreadCount).toBe(1);

    const bobNotifs = await request(app.getHttpServer())
      .get('/api/v1/notifications')
      .set('Authorization', `Bearer ${bob.accessToken}`)
      .expect(200);
    expect(bobNotifs.body.data.items[0].type).toBe('NEW_MESSAGE');

    // 6. Typing indicators
    const typingPromise = waitForEvent<{ conversationId: string; userId: string }>(
      bobSocket,
      'typing:start',
    );
    await emitWithAck(aliceSocket, 'typing:start', { conversationId: convId });
    expect(await typingPromise).toMatchObject({
      conversationId: convId,
      userId: alice.userId,
    });

    // 7. Delivery & read receipts
    const deliveredPromise = waitForEvent<{ updatedMessageIds: string[] }>(
      aliceSocket,
      'message:delivered',
    );
    await emitWithAck(bobSocket, 'message:delivered', {
      conversationId: convId,
      messageIds: [msgId],
    });
    expect((await deliveredPromise).updatedMessageIds).toContain(msgId);

    const readPromise = waitForEvent<{ readerId: string; updatedMessageIds: string[] }>(
      aliceSocket,
      'message:read',
    );
    await emitWithAck(bobSocket, 'message:read', {
      conversationId: convId,
      lastReadMessageId: msgId,
    });
    const readEvt = await readPromise;
    expect(readEvt.readerId).toBe(bob.userId);
    expect(readEvt.updatedMessageIds).toContain(msgId);

    // 8. Edit & non-owner forbidden + soft-delete
    const updatedPromise = waitForEvent<{ id: string; content: string }>(
      bobSocket,
      'message:updated',
    );
    await request(app.getHttpServer())
      .patch(`/api/v1/chat/messages/${msgId}`)
      .set('Authorization', `Bearer ${alice.accessToken}`)
      .send({ content: 'Edited hello!' })
      .expect(200);
    expect((await updatedPromise).content).toBe('Edited hello!');

    // Bob cannot edit Alice's message
    await request(app.getHttpServer())
      .patch(`/api/v1/chat/messages/${msgId}`)
      .set('Authorization', `Bearer ${bob.accessToken}`)
      .send({ content: 'Unauthorized edit' })
      .expect(403);

    // 9. Emoji reaction
    const reactionPromise = waitForEvent<{
      messageId: string;
      reactions: Array<{ emoji: string; count: number }>;
    }>(aliceSocket, 'message:reaction:updated');
    await emitWithAck(bobSocket, 'message:reaction:add', {
      messageId: msgId,
      emoji: '🔥',
    });
    const reactionEvt = await reactionPromise;
    expect(reactionEvt.reactions[0]).toMatchObject({ emoji: '🔥', count: 1 });

    // Soft-delete Alice's message
    const deletedPromise = waitForEvent<{ id: string }>(
      bobSocket,
      'message:deleted',
    );
    await request(app.getHttpServer())
      .delete(`/api/v1/chat/messages/${msgId}`)
      .set('Authorization', `Bearer ${alice.accessToken}`)
      .expect(200);
    expect((await deletedPromise).id).toBe(msgId);

    // 10. Upload chat attachment (PDF) & verify outsider Charlie is blocked (403)
    const uploadRes = await request(app.getHttpServer())
      .post('/api/v1/chat/attachments/upload')
      .set('Authorization', `Bearer ${alice.accessToken}`)
      .attach('file', Buffer.from('%PDF-1.7 test document'), {
        filename: 'report.pdf',
        contentType: 'application/pdf',
      })
      .expect(201);
    const attachmentId = uploadRes.body.data.id as string;

    await emitWithAck(aliceSocket, 'message:send', {
      conversationId: convId,
      type: MessageType.FILE,
      content: 'Report attached',
      attachmentIds: [attachmentId],
    });

    await request(app.getHttpServer())
      .get(`/api/v1/chat/attachments/${attachmentId}`)
      .set('Authorization', `Bearer ${bob.accessToken}`)
      .expect(200);

    await request(app.getHttpServer())
      .get(`/api/v1/chat/attachments/${attachmentId}`)
      .set('Authorization', `Bearer ${charlie.accessToken}`)
      .expect(403);

    await request(app.getHttpServer())
      .get(`/api/v1/chat/conversations/${convId}/messages`)
      .set('Authorization', `Bearer ${charlie.accessToken}`)
      .expect(403);

    // 11. Share public post vs private post
    const publicPostRes = await request(app.getHttpServer())
      .post('/api/v1/posts')
      .set('Authorization', `Bearer ${alice.accessToken}`)
      .send({ caption: 'Public post to share', visibility: PostVisibility.PUBLIC })
      .expect(201);
    const publicPostId = publicPostRes.body.data.id as string;

    const shareAck = await emitWithAck<{
      sharedPost: { id: string; available: boolean; caption: string };
    }>(aliceSocket, 'message:send', {
      conversationId: convId,
      type: MessageType.POST_SHARE,
      sharedPostId: publicPostId,
    });
    expect(shareAck.success).toBe(true);
    expect(shareAck.data!.sharedPost).toMatchObject({
      id: publicPostId,
      available: true,
      caption: 'Public post to share',
    });

    // Conversation list search works
    const listRes = await request(app.getHttpServer())
      .get('/api/v1/chat/conversations?search=bob_chat')
      .set('Authorization', `Bearer ${alice.accessToken}`)
      .expect(200);
    expect(listRes.body.data.items).toHaveLength(1);

    // 12. Disconnect emits user:offline
    const offlinePromise = waitForEvent<{ userId: string; isOnline: boolean }>(
      bobSocket,
      'user:offline',
    );
    aliceSocket.disconnect();
    const offlineEvt = await offlinePromise;
    expect(offlineEvt).toMatchObject({ userId: alice.userId, isOnline: false });
  });

  it('enforces expired JWT rejection, multi-device presence, reconnect catch-up, private post sharing privacy, and WS rate limiting', async () => {
    const alice = await registerUser('alice_sec');
    const bob = await registerUser('bob_sec');

    const expiredToken = jwtService.sign(
      {
        sub: alice.userId,
        username: 'alice_sec',
        email: 'alice_sec@example.com',
        type: 'access',
      },
      { expiresIn: '-10s' },
    );

    // 1. Expired JWT rejected on REST and Socket.IO
    await request(app.getHttpServer())
      .get('/api/v1/chat/conversations')
      .set('Authorization', `Bearer ${expiredToken}`)
      .expect(401);

    const expiredSocket = ioClient(baseUrl, {
      transports: ['websocket'],
      auth: { token: expiredToken },
      reconnection: false,
    });
    openSockets.push(expiredSocket);
    await expect(waitForEvent(expiredSocket, 'error')).resolves.toMatchObject({
      code: 'UNAUTHORIZED',
    });

    // 2. Direct conversation + multi-device presence (Alice connects 2 devices)
    const convRes = await request(app.getHttpServer())
      .post('/api/v1/chat/conversations/direct')
      .set('Authorization', `Bearer ${alice.accessToken}`)
      .send({ targetUserId: bob.userId })
      .expect(201);
    const convId = convRes.body.data.id as string;

    let bobSocket = await connectSocket(bob.accessToken);
    const onlinePromise = waitForEvent<{ userId: string; isOnline: boolean }>(
      bobSocket,
      'user:online',
    );
    const aliceSock1 = await connectSocket(alice.accessToken);
    expect(await onlinePromise).toMatchObject({
      userId: alice.userId,
      isOnline: true,
    });

    let extraOnlineOrOffline = false;
    bobSocket.on('user:online', () => {
      extraOnlineOrOffline = true;
    });
    bobSocket.on('user:offline', () => {
      extraOnlineOrOffline = true;
    });

    const aliceSock2 = await connectSocket(alice.accessToken);
    aliceSock1.disconnect();
    await new Promise((r) => setTimeout(r, 120));
    expect(extraOnlineOrOffline).toBe(false);

    bobSocket.removeAllListeners('user:online');
    bobSocket.removeAllListeners('user:offline');

    const finalOfflinePromise = waitForEvent<{
      userId: string;
      isOnline: boolean;
    }>(bobSocket, 'user:offline');
    aliceSock2.disconnect();
    expect(await finalOfflinePromise).toMatchObject({
      userId: alice.userId,
      isOnline: false,
    });

    // 3. Reconnect + missed-message recovery via REST history
    const aliceSock3 = await connectSocket(alice.accessToken);
    bobSocket.disconnect();
    await emitWithAck(aliceSock3, 'message:send', {
      conversationId: convId,
      type: MessageType.TEXT,
      content: 'Message sent while Bob was offline',
      clientMessageId: 'offline-catchup-1',
    });

    bobSocket = await connectSocket(bob.accessToken);
    const historyRes = await request(app.getHttpServer())
      .get(`/api/v1/chat/conversations/${convId}/messages`)
      .set('Authorization', `Bearer ${bob.accessToken}`)
      .expect(200);
    expect(historyRes.body.data.items[0].content).toBe(
      'Message sent while Bob was offline',
    );

    // 4. Private & followers-only post sharing enforcement
    const bobPrivatePost = await request(app.getHttpServer())
      .post('/api/v1/posts')
      .set('Authorization', `Bearer ${bob.accessToken}`)
      .send({ caption: 'Top secret post', visibility: PostVisibility.PRIVATE })
      .expect(201);
    const bobPrivatePostId = bobPrivatePost.body.data.id as string;

    // Alice cannot share Bob's PRIVATE post (over REST or WS)
    await request(app.getHttpServer())
      .post(`/api/v1/chat/conversations/${convId}/messages`)
      .set('Authorization', `Bearer ${alice.accessToken}`)
      .send({
        type: MessageType.POST_SHARE,
        sharedPostId: bobPrivatePostId,
      })
      .expect(403);

    const badShareAck = await emitWithAck(aliceSock3, 'message:send', {
      conversationId: convId,
      type: MessageType.POST_SHARE,
      sharedPostId: bobPrivatePostId,
    });
    expect(badShareAck.success).toBe(false);

    // Alice shares her own FOLLOWERS-only post; non-follower Bob sees redacted preview (available: false)
    const aliceFollowersPost = await request(app.getHttpServer())
      .post('/api/v1/posts')
      .set('Authorization', `Bearer ${alice.accessToken}`)
      .send({
        caption: 'Followers only snapshot',
        visibility: PostVisibility.FOLLOWERS,
      })
      .expect(201);
    const followersPostId = aliceFollowersPost.body.data.id as string;

    const bobRedactedMsgPromise = waitForEvent<{
      sharedPost: { id: string; available: boolean; caption: string | null };
    }>(bobSocket, 'message:new');

    const shareAck = await emitWithAck<{
      sharedPost: { id: string; available: boolean; caption: string };
    }>(aliceSock3, 'message:send', {
      conversationId: convId,
      type: MessageType.POST_SHARE,
      sharedPostId: followersPostId,
    });
    expect(shareAck.success).toBe(true);
    expect(shareAck.data!.sharedPost.available).toBe(true);

    const bobReceivedShare = await bobRedactedMsgPromise;
    expect(bobReceivedShare.sharedPost).toMatchObject({
      id: followersPostId,
      available: false,
      caption: null,
    });

    // 5. WebSocket rapid-event rate limit triggers RATE_LIMITED after 40 events
    let rateLimitedAck: { success: boolean; error?: { code?: string } } | null =
      null;
    for (let i = 0; i < 45; i++) {
      const ack = await emitWithAck(aliceSock3, 'typing:start', {
        conversationId: convId,
      });
      if (!ack.success && ack.error && 'code' in ack.error) {
        rateLimitedAck = ack as { success: boolean; error?: { code?: string } };
        break;
      }
    }
    expect(rateLimitedAck).not.toBeNull();
    expect(rateLimitedAck!.error?.code).toBe('RATE_LIMITED');
  });
});

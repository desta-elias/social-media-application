import {
  BadRequestException,
  ForbiddenException,
  NotFoundException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { randomUUID } from 'node:crypto';
import type { DataSource, Repository } from 'typeorm';
import type { MediaStorageProvider } from '../media/storage/media-storage.interface.js';
import { validateChatAttachmentBuffer } from '../media/utils/file-validator.js';
import { User } from '../users/entities/user.entity.js';
import { ConversationParticipant } from './entities/conversation-participant.entity.js';
import {
  Conversation,
  ConversationType,
} from './entities/conversation.entity.js';
import {
  ChatAttachmentMediaType,
  MessageAttachment,
} from './entities/message-attachment.entity.js';
import type { Message } from './entities/message.entity.js';
import {
  buildDirectConversationKey,
  ChatService,
} from './services/chat.service.js';
import { PresenceService } from './services/presence.service.js';

describe('ChatService', () => {
  let service: ChatService;
  let conversationsRepo: Record<string, ReturnType<typeof vi.fn>>;
  let participantsRepo: Record<string, ReturnType<typeof vi.fn>>;
  let messagesRepo: Record<string, ReturnType<typeof vi.fn>>;
  let attachmentsRepo: Record<string, ReturnType<typeof vi.fn>>;
  let usersRepo: Record<string, ReturnType<typeof vi.fn>>;
  let storageProvider: Record<string, ReturnType<typeof vi.fn>>;
  let presenceService: PresenceService;

  const userA = randomUUID();
  const userB = randomUUID();
  const convId = randomUUID();

  beforeEach(() => {
    conversationsRepo = {
      findOne: vi.fn(),
      exists: vi.fn(),
      update: vi.fn(),
      createQueryBuilder: vi.fn(),
    };
    participantsRepo = {
      findOne: vi.fn(),
      find: vi.fn(),
      save: vi.fn(),
      update: vi.fn(),
    };
    messagesRepo = {
      createQueryBuilder: vi.fn(),
    };
    attachmentsRepo = {
      create: vi.fn((d: Partial<MessageAttachment>) =>
        Object.assign(new MessageAttachment(), {
          id: randomUUID(),
          createdAt: new Date(),
          ...d,
        }),
      ),
      save: vi.fn(async (a: MessageAttachment) => a),
      findOne: vi.fn(),
    };
    usersRepo = {
      findOne: vi.fn(),
    };
    storageProvider = {
      upload: vi.fn(async (input: { key: string }) => ({
        url: `http://localhost:3000/uploads/${input.key}`,
        thumbnailUrl: null,
        storageKey: input.key,
      })),
      delete: vi.fn(),
    };
    const configService = {
      get: vi.fn((_k: string, def: number) => def),
    } as unknown as ConfigService;

    const dataSource = {
      transaction: vi.fn(async (cb: (m: unknown) => Promise<unknown>) => {
        const createdConv = Object.assign(new Conversation(), {
          id: convId,
          type: ConversationType.DIRECT,
          directKey: buildDirectConversationKey(userA, userB),
          createdBy: userA,
          createdAt: new Date(),
          updatedAt: new Date(),
        });
        const manager = {
          getRepository: vi.fn((entity: unknown) => {
            if (entity === Conversation) {
              return {
                create: vi.fn((d: Partial<Conversation>) =>
                  Object.assign(createdConv, d),
                ),
                save: vi.fn(async (c: Conversation) => c),
              };
            }
            return {
              create: vi.fn((d: Partial<ConversationParticipant>) =>
                Object.assign(new ConversationParticipant(), {
                  id: randomUUID(),
                  ...d,
                }),
              ),
              save: vi.fn(async (p: ConversationParticipant[]) => p),
            };
          }),
        };
        return cb(manager);
      }),
    } as unknown as DataSource;

    presenceService = new PresenceService();

    service = new ChatService(
      conversationsRepo as unknown as Repository<Conversation>,
      participantsRepo as unknown as Repository<ConversationParticipant>,
      messagesRepo as unknown as Repository<Message>,
      attachmentsRepo as unknown as Repository<MessageAttachment>,
      usersRepo as unknown as Repository<User>,
      storageProvider as unknown as MediaStorageProvider,
      configService,
      dataSource,
      presenceService,
    );
  });

  it('rejects starting a direct conversation with self', async () => {
    await expect(
      service.startOrGetDirectConversation(userA, userA),
    ).rejects.toThrow(BadRequestException);
  });

  it('creates a direct conversation when none exists and prevents duplicates via canonical key', async () => {
    usersRepo.findOne.mockResolvedValue(
      Object.assign(new User(), { id: userB, username: 'bob', isActive: true }),
    );
    const convEntity = Object.assign(new Conversation(), {
      id: convId,
      type: ConversationType.DIRECT,
      directKey: buildDirectConversationKey(userA, userB),
      createdAt: new Date(),
      updatedAt: new Date(),
      participants: [
        Object.assign(new ConversationParticipant(), {
          conversationId: convId,
          userId: userA,
          isMuted: false,
          isArchived: false,
          isDeleted: false,
          user: Object.assign(new User(), { id: userA, username: 'alice' }),
        }),
        Object.assign(new ConversationParticipant(), {
          conversationId: convId,
          userId: userB,
          isMuted: false,
          isArchived: false,
          isDeleted: false,
          user: Object.assign(new User(), { id: userB, username: 'bob' }),
        }),
      ],
      lastMessage: null,
    });

    // First call findOne returns null (not created yet), second call returns full conversation
    conversationsRepo.findOne
      .mockResolvedValueOnce(null)
      .mockResolvedValue(convEntity);
    participantsRepo.findOne.mockResolvedValue(convEntity.participants![0]);

    const qb = {
      where: vi.fn().mockReturnThis(),
      andWhere: vi.fn().mockReturnThis(),
      getCount: vi.fn().mockResolvedValue(0),
    };
    messagesRepo.createQueryBuilder.mockReturnValue(qb);

    const first = await service.startOrGetDirectConversation(userA, userB);
    expect(first.id).toBe(convId);
    expect(first.otherParticipant?.id).toBe(userB);

    // Calling again finds existing conversation without inserting a duplicate
    conversationsRepo.findOne.mockResolvedValue(convEntity);
    const second = await service.startOrGetDirectConversation(userB, userA);
    expect(second.id).toBe(convId);
    expect(buildDirectConversationKey(userA, userB)).toBe(
      buildDirectConversationKey(userB, userA),
    );
  });

  it('throws ForbiddenException when non-participant accesses an existing conversation', async () => {
    participantsRepo.findOne.mockResolvedValue(null);
    conversationsRepo.exists.mockResolvedValue(true);

    await expect(
      service.assertParticipant(convId, randomUUID()),
    ).rejects.toThrow(ForbiddenException);
  });

  it('throws NotFoundException when conversation does not exist', async () => {
    participantsRepo.findOne.mockResolvedValue(null);
    conversationsRepo.exists.mockResolvedValue(false);

    await expect(service.assertParticipant(convId, userA)).rejects.toThrow(
      NotFoundException,
    );
  });

  it('enforces attachment authorization for participants vs outsiders', async () => {
    const outsider = randomUUID();
    const attachment = Object.assign(new MessageAttachment(), {
      id: randomUUID(),
      uploaderId: userA,
      messageId: randomUUID(),
      mediaType: ChatAttachmentMediaType.FILE,
      mediaUrl: 'http://localhost:3000/uploads/chat/doc.pdf',
      storageKey: 'chat/doc.pdf',
      fileName: 'doc.pdf',
      fileSize: '128',
      mimeType: 'application/pdf',
      createdAt: new Date(),
      message: { conversationId: convId } as Message,
    });
    attachmentsRepo.findOne.mockResolvedValue(attachment);
    participantsRepo.findOne.mockResolvedValueOnce(null);
    conversationsRepo.exists.mockResolvedValue(true);

    await expect(
      service.getAuthorizedAttachment(attachment.id, outsider),
    ).rejects.toThrow(ForbiddenException);

    participantsRepo.findOne.mockResolvedValueOnce(
      Object.assign(new ConversationParticipant(), {
        conversationId: convId,
        userId: userB,
      }),
    );
    const allowed = await service.getAuthorizedAttachment(attachment.id, userB);
    expect(allowed.fileName).toBe('doc.pdf');
  });

  it('validates chat attachment magic bytes and blocks unsafe HTML/SVG/EXE payloads', () => {
    const pdfBuf = Buffer.from('%PDF-1.7 sample pdf content');
    const validatedPdf = validateChatAttachmentBuffer(
      pdfBuf,
      'application/pdf',
      'notes.pdf',
      {
        maxImageSizeBytes: 1024 * 1024,
        maxVideoSizeBytes: 1024 * 1024,
        maxDocumentSizeBytes: 1024 * 1024,
      },
    );
    expect(validatedPdf.mediaType).toBe('FILE');
    expect(validatedPdf.extension).toBe('pdf');

    const exeBuf = Buffer.from([0x4d, 0x5a, 0x90, 0x00]);
    expect(() =>
      validateChatAttachmentBuffer(
        exeBuf,
        'application/octet-stream',
        'evil.exe',
        {
          maxImageSizeBytes: 1024 * 1024,
          maxVideoSizeBytes: 1024 * 1024,
          maxDocumentSizeBytes: 1024 * 1024,
        },
      ),
    ).toThrow(BadRequestException);

    const svgBuf = Buffer.from('<svg onload="alert(1)"></svg>');
    expect(() =>
      validateChatAttachmentBuffer(svgBuf, 'image/svg+xml', 'xss.svg', {
        maxImageSizeBytes: 1024 * 1024,
        maxVideoSizeBytes: 1024 * 1024,
        maxDocumentSizeBytes: 1024 * 1024,
      }),
    ).toThrow(BadRequestException);
  });
});

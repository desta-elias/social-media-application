import { Logger } from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtService } from '@nestjs/jwt';
import { InjectRepository } from '@nestjs/typeorm';
import {
  ConnectedSocket,
  MessageBody,
  OnGatewayConnection,
  OnGatewayDisconnect,
  SubscribeMessage,
  WebSocketGateway,
  WebSocketServer,
} from '@nestjs/websockets';
import { plainToInstance } from 'class-transformer';
import { validate } from 'class-validator';
import type { Server, Socket } from 'socket.io';
import type { Repository } from 'typeorm';
import { User } from '../../users/entities/user.entity.js';
import type {
  MessageReactionItemDto,
  MessageResponseDto,
} from '../dto/chat-response.dto.js';
import { CreateMessageDto } from '../dto/create-message.dto.js';
import { MessageReactionDto } from '../dto/reaction.dto.js';
import { UpdateMessageDto } from '../dto/update-message.dto.js';
import { ChatService } from '../services/chat.service.js';
import { MessageService } from '../services/message.service.js';
import { PresenceService } from '../services/presence.service.js';

interface SocketAck<T = unknown> {
  success: boolean;
  data?: T;
  error?: { code: string; message: string };
}

interface JwtAccessPayload {
  sub: string;
  username: string;
  email: string;
  type?: string;
}

const UUID_REGEX =
  /^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/i;

@WebSocketGateway({
  cors: {
    origin: (
      origin: string | undefined,
      callback: (err: Error | null, allow?: boolean) => void,
    ) => {
      if (!origin) {
        callback(null, true);
        return;
      }
      const allowedOrigins = (
        process.env.CORS_ORIGINS ?? 'http://localhost:3000'
      )
        .split(',')
        .map((item) => item.trim())
        .filter(Boolean);
      if (allowedOrigins.includes('*') || allowedOrigins.includes(origin)) {
        callback(null, true);
        return;
      }
      callback(new Error(`Origin ${origin} not allowed by CORS`), false);
    },
    credentials: true,
  },
  transports: ['websocket', 'polling'],
})
export class ChatGateway implements OnGatewayConnection, OnGatewayDisconnect {
  private readonly logger = new Logger(ChatGateway.name);

  @WebSocketServer()
  server!: Server;

  constructor(
    private readonly jwtService: JwtService,
    private readonly configService: ConfigService,
    @InjectRepository(User)
    private readonly usersRepository: Repository<User>,
    private readonly chatService: ChatService,
    private readonly messageService: MessageService,
    private readonly presenceService: PresenceService,
  ) {}

  async handleConnection(client: Socket): Promise<void> {
    try {
      const token = extractTokenFromSocket(client);
      if (!token) {
        this.rejectConnection(client, 'Missing authentication token');
        return;
      }

      const secret = this.configService.getOrThrow<string>(
        'auth.jwtAccessSecret',
      );
      const payload = await this.jwtService.verifyAsync<JwtAccessPayload>(
        token,
        { secret },
      );

      if (!payload?.sub || (payload.type && payload.type !== 'access')) {
        this.rejectConnection(client, 'Invalid authentication token');
        return;
      }

      const user = await this.usersRepository.findOne({
        where: { id: payload.sub },
        select: { id: true, username: true, isActive: true },
      });

      if (!user || !user.isActive) {
        this.rejectConnection(client, 'User account inactive or missing');
        return;
      }

      client.data.userId = user.id;
      client.data.username = user.username;

      await client.join(userRoom(user.id));

      const conversationIds = await this.chatService.getUserConversationIds(
        user.id,
      );
      for (const convId of conversationIds) {
        await client.join(conversationRoom(convId));
      }

      const transition = this.presenceService.registerConnection(
        user.id,
        client.id,
      );

      client.emit('connection:ready', { userId: user.id });

      if (transition.transitionedToOnline) {
        await this.broadcastPresenceUpdate(user.id, 'user:online', {
          userId: user.id,
          isOnline: true,
          lastSeenAt: null,
        });
      }
    } catch (error) {
      this.logger.debug(
        `WebSocket auth failed for socket ${client.id}: ${(error as Error).message}`,
      );
      this.rejectConnection(client, 'Authentication failed');
    }
  }

  async handleDisconnect(client: Socket): Promise<void> {
    const transition = this.presenceService.unregisterConnection(client.id);
    if (transition?.transitionedToOffline) {
      await this.broadcastPresenceUpdate(transition.userId, 'user:offline', {
        userId: transition.userId,
        isOnline: false,
        lastSeenAt: transition.lastSeenAt,
      });
    }
  }

  @SubscribeMessage('conversation:join')
  async handleJoinConversation(
    @ConnectedSocket() client: Socket,
    @MessageBody() payload: { conversationId?: string },
  ): Promise<SocketAck<{ conversationId: string }>> {
    return this.runGuarded(client, async (userId) => {
      const conversationId = assertUuid(
        payload?.conversationId,
        'conversationId',
      );
      await this.chatService.assertParticipant(conversationId, userId);
      await client.join(conversationRoom(conversationId));
      this.presenceService.setActiveConversation(client.id, conversationId);

      // Mark any pending sent messages from other participants as delivered
      const delivered = await this.messageService.markDelivered(
        conversationId,
        userId,
      );
      if (delivered.updatedMessageIds.length > 0) {
        await this.broadcastMessagesDelivered(delivered);
      }

      client.emit('conversation:joined', { conversationId });
      return { conversationId };
    });
  }

  @SubscribeMessage('conversation:leave')
  async handleLeaveConversation(
    @ConnectedSocket() client: Socket,
    @MessageBody() payload: { conversationId?: string },
  ): Promise<SocketAck<{ conversationId: string }>> {
    return this.runGuarded(client, async () => {
      const conversationId = assertUuid(
        payload?.conversationId,
        'conversationId',
      );
      this.presenceService.setActiveConversation(client.id, null);
      client.emit('conversation:left', { conversationId });
      return { conversationId };
    });
  }

  @SubscribeMessage('message:send')
  async handleSendMessage(
    @ConnectedSocket() client: Socket,
    @MessageBody()
    payload: CreateMessageDto & { conversationId?: string },
  ): Promise<SocketAck<MessageResponseDto>> {
    return this.runGuarded(client, async (userId) => {
      const conversationId = assertUuid(
        payload?.conversationId,
        'conversationId',
      );
      const { conversationId: _ignored, ...rawDto } = payload ?? {};
      const dto = await validateDto(CreateMessageDto, rawDto);

      const { message, isDuplicate } = await this.messageService.sendMessage(
        conversationId,
        userId,
        dto,
      );

      if (!isDuplicate) {
        await this.broadcastNewMessage(message);
      }

      return message;
    });
  }

  @SubscribeMessage('message:edit')
  async handleEditMessage(
    @ConnectedSocket() client: Socket,
    @MessageBody() payload: { messageId?: string; content?: string },
  ): Promise<SocketAck<MessageResponseDto>> {
    return this.runGuarded(client, async (userId) => {
      const messageId = assertUuid(payload?.messageId, 'messageId');
      const dto = await validateDto(UpdateMessageDto, {
        content: payload?.content,
      });

      const updated = await this.messageService.editMessage(
        messageId,
        userId,
        dto,
      );
      await this.broadcastMessageUpdated(updated);
      return updated;
    });
  }

  @SubscribeMessage('message:delete')
  async handleDeleteMessage(
    @ConnectedSocket() client: Socket,
    @MessageBody() payload: { messageId?: string },
  ): Promise<SocketAck<MessageResponseDto>> {
    return this.runGuarded(client, async (userId) => {
      const messageId = assertUuid(payload?.messageId, 'messageId');
      const deleted = await this.messageService.deleteMessage(
        messageId,
        userId,
      );
      await this.broadcastMessageDeleted(deleted);
      return deleted;
    });
  }

  @SubscribeMessage('message:delivered')
  async handleMessageDelivered(
    @ConnectedSocket() client: Socket,
    @MessageBody()
    payload: { conversationId?: string; messageIds?: string[] },
  ): Promise<
    SocketAck<{
      conversationId: string;
      recipientId: string;
      deliveredAt: Date;
      updatedMessageIds: string[];
    }>
  > {
    return this.runGuarded(client, async (userId) => {
      const conversationId = assertUuid(
        payload?.conversationId,
        'conversationId',
      );
      const validIds = Array.isArray(payload?.messageIds)
        ? payload.messageIds.filter((id) => UUID_REGEX.test(id))
        : undefined;
      const result = await this.messageService.markDelivered(
        conversationId,
        userId,
        validIds,
      );
      if (result.updatedMessageIds.length > 0) {
        await this.broadcastMessagesDelivered(result);
      }
      return result;
    });
  }

  @SubscribeMessage('message:read')
  async handleMessageRead(
    @ConnectedSocket() client: Socket,
    @MessageBody()
    payload: { conversationId?: string; lastReadMessageId?: string },
  ): Promise<
    SocketAck<{
      conversationId: string;
      readerId: string;
      lastReadMessageId: string | null;
      readAt: Date;
      updatedMessageIds: string[];
    }>
  > {
    return this.runGuarded(client, async (userId) => {
      const conversationId = assertUuid(
        payload?.conversationId,
        'conversationId',
      );
      const lastReadMessageId = payload?.lastReadMessageId
        ? assertUuid(payload.lastReadMessageId, 'lastReadMessageId')
        : undefined;
      const result = await this.messageService.markRead(
        conversationId,
        userId,
        lastReadMessageId,
      );
      await this.broadcastMessagesRead(result);
      return result;
    });
  }

  @SubscribeMessage('typing:start')
  async handleTypingStart(
    @ConnectedSocket() client: Socket,
    @MessageBody() payload: { conversationId?: string },
  ): Promise<SocketAck<{ ok: true }>> {
    return this.runGuarded(client, async (userId) => {
      const conversationId = assertUuid(
        payload?.conversationId,
        'conversationId',
      );
      await this.chatService.assertParticipant(conversationId, userId);
      const participants =
        await this.chatService.getParticipantUserIds(conversationId);
      for (const participantId of participants) {
        if (participantId !== userId) {
          this.server?.to(userRoom(participantId)).emit('typing:start', {
            conversationId,
            userId,
          });
        }
      }
      return { ok: true };
    });
  }

  @SubscribeMessage('typing:stop')
  async handleTypingStop(
    @ConnectedSocket() client: Socket,
    @MessageBody() payload: { conversationId?: string },
  ): Promise<SocketAck<{ ok: true }>> {
    return this.runGuarded(client, async (userId) => {
      const conversationId = assertUuid(
        payload?.conversationId,
        'conversationId',
      );
      await this.chatService.assertParticipant(conversationId, userId);
      const participants =
        await this.chatService.getParticipantUserIds(conversationId);
      for (const participantId of participants) {
        if (participantId !== userId) {
          this.server?.to(userRoom(participantId)).emit('typing:stop', {
            conversationId,
            userId,
          });
        }
      }
      return { ok: true };
    });
  }

  @SubscribeMessage('message:reaction:add')
  async handleAddReaction(
    @ConnectedSocket() client: Socket,
    @MessageBody() payload: { messageId?: string; emoji?: string },
  ): Promise<
    SocketAck<{
      conversationId: string;
      messageId: string;
      reactions: MessageReactionItemDto[];
    }>
  > {
    return this.runGuarded(client, async (userId) => {
      const messageId = assertUuid(payload?.messageId, 'messageId');
      const dto = await validateDto(MessageReactionDto, {
        emoji: payload?.emoji,
      });
      const result = await this.messageService.addReaction(
        messageId,
        userId,
        dto.emoji,
      );
      await this.broadcastReactionUpdated(result);
      return result;
    });
  }

  @SubscribeMessage('message:reaction:remove')
  async handleRemoveReaction(
    @ConnectedSocket() client: Socket,
    @MessageBody() payload: { messageId?: string; emoji?: string },
  ): Promise<
    SocketAck<{
      conversationId: string;
      messageId: string;
      reactions: MessageReactionItemDto[];
    }>
  > {
    return this.runGuarded(client, async (userId) => {
      const messageId = assertUuid(payload?.messageId, 'messageId');
      const dto = await validateDto(MessageReactionDto, {
        emoji: payload?.emoji,
      });
      const result = await this.messageService.removeReaction(
        messageId,
        userId,
        dto.emoji,
      );
      await this.broadcastReactionUpdated(result);
      return result;
    });
  }

  // ---- Shared broadcast helpers used by both ChatGateway & ChatController ----

  async broadcastNewMessage(message: MessageResponseDto): Promise<void> {
    if (!this.server) return;

    const participantIds = await this.chatService.getParticipantUserIds(
      message.conversationId,
    );

    await Promise.all(
      participantIds.map(async (participantId) => {
        // Ensure shared posts obey recipient-specific visibility rules
        const payload =
          message.sharedPostId && participantId !== message.senderId
            ? await this.messageService.serializeMessageForViewer(
                message.id,
                participantId,
              )
            : message;
        this.server.to(userRoom(participantId)).emit('message:new', payload);
      }),
    );
  }

  async broadcastMessageUpdated(message: MessageResponseDto): Promise<void> {
    if (!this.server) return;
    const participantIds = await this.chatService.getParticipantUserIds(
      message.conversationId,
    );
    for (const participantId of participantIds) {
      this.server.to(userRoom(participantId)).emit('message:updated', message);
    }
  }

  async broadcastMessageDeleted(message: MessageResponseDto): Promise<void> {
    if (!this.server) return;
    const participantIds = await this.chatService.getParticipantUserIds(
      message.conversationId,
    );
    for (const participantId of participantIds) {
      this.server.to(userRoom(participantId)).emit('message:deleted', {
        id: message.id,
        conversationId: message.conversationId,
        deletedAt: message.deletedAt,
      });
    }
  }

  async broadcastMessagesDelivered(payload: {
    conversationId: string;
    recipientId: string;
    deliveredAt: Date;
    updatedMessageIds: string[];
  }): Promise<void> {
    if (!this.server) return;
    const participantIds = await this.chatService.getParticipantUserIds(
      payload.conversationId,
    );
    for (const participantId of participantIds) {
      this.server
        .to(userRoom(participantId))
        .emit('message:delivered', payload);
    }
  }

  async broadcastMessagesRead(payload: {
    conversationId: string;
    readerId: string;
    lastReadMessageId: string | null;
    readAt: Date;
    updatedMessageIds: string[];
  }): Promise<void> {
    if (!this.server) return;
    const participantIds = await this.chatService.getParticipantUserIds(
      payload.conversationId,
    );
    for (const participantId of participantIds) {
      this.server.to(userRoom(participantId)).emit('message:read', payload);
    }
  }

  async broadcastReactionUpdated(payload: {
    conversationId: string;
    messageId: string;
    reactions: MessageReactionItemDto[];
  }): Promise<void> {
    if (!this.server) return;
    const participantIds = await this.chatService.getParticipantUserIds(
      payload.conversationId,
    );
    for (const participantId of participantIds) {
      this.server
        .to(userRoom(participantId))
        .emit('message:reaction:updated', payload);
    }
  }

  private async broadcastPresenceUpdate(
    userId: string,
    event: 'user:online' | 'user:offline',
    payload: { userId: string; isOnline: boolean; lastSeenAt: string | null },
  ): Promise<void> {
    if (!this.server) return;
    const conversationIds =
      await this.chatService.getUserConversationIds(userId);
    const targetUsers = new Set<string>([userId]);

    for (const convId of conversationIds) {
      const participants =
        await this.chatService.getParticipantUserIds(convId);
      for (const p of participants) {
        targetUsers.add(p);
      }
    }

    for (const targetId of targetUsers) {
      if (targetId !== userId) {
        this.server.to(userRoom(targetId)).emit(event, payload);
      }
    }
  }

  private async runGuarded<T>(
    client: Socket,
    fn: (userId: string) => Promise<T>,
  ): Promise<SocketAck<T>> {
    const userId = client.data?.userId as string | undefined;
    if (!userId) {
      return {
        success: false,
        error: { code: 'UNAUTHORIZED', message: 'Socket is not authenticated' },
      };
    }

    if (!this.presenceService.checkRateLimit(client.id)) {
      return {
        success: false,
        error: {
          code: 'RATE_LIMITED',
          message: 'Too many chat events; please slow down',
        },
      };
    }

    try {
      const data = await fn(userId);
      return { success: true, data };
    } catch (error) {
      const message =
        error instanceof Error ? error.message : 'Chat operation failed';
      return {
        success: false,
        error: { code: 'CHAT_ERROR', message },
      };
    }
  }

  private rejectConnection(client: Socket, message: string): void {
    client.emit('error', { code: 'UNAUTHORIZED', message });
    client.disconnect(true);
  }
}

export function userRoom(userId: string): string {
  return `user:${userId}`;
}

export function conversationRoom(conversationId: string): string {
  return `conversation:${conversationId}`;
}

function extractTokenFromSocket(client: Socket): string | null {
  const authToken = client.handshake.auth?.token;
  if (typeof authToken === 'string' && authToken.trim()) {
    return stripBearer(authToken);
  }

  const headerAuth = client.handshake.headers?.authorization;
  if (typeof headerAuth === 'string' && headerAuth.trim()) {
    return stripBearer(headerAuth);
  }

  const queryToken = client.handshake.query?.token;
  if (typeof queryToken === 'string' && queryToken.trim()) {
    return stripBearer(queryToken);
  }

  return null;
}

function stripBearer(raw: string): string {
  const trimmed = raw.trim();
  if (trimmed.toLowerCase().startsWith('bearer ')) {
    return trimmed.slice(7).trim();
  }
  return trimmed;
}

function assertUuid(value: unknown, fieldName: string): string {
  if (typeof value !== 'string' || !UUID_REGEX.test(value)) {
    throw new Error(`Invalid ${fieldName}`);
  }
  return value;
}

async function validateDto<T extends object>(
  cls: new () => T,
  raw: unknown,
): Promise<T> {
  const instance = plainToInstance(cls, raw ?? {});
  const errors = await validate(instance, {
    whitelist: true,
    forbidNonWhitelisted: true,
  });
  if (errors.length > 0) {
    const firstMsg = Object.values(errors[0].constraints ?? {})[0];
    throw new Error(firstMsg ?? 'Invalid payload');
  }
  return instance;
}

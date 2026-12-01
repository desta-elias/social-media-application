import type { ConfigService } from '@nestjs/config';
import type { JwtService } from '@nestjs/jwt';
import { randomUUID } from 'node:crypto';
import type { Socket } from 'socket.io';
import type { Repository } from 'typeorm';
import { User } from '../users/entities/user.entity.js';
import { ChatGateway } from './gateways/chat.gateway.js';
import type { ChatService } from './services/chat.service.js';
import type { MessageService } from './services/message.service.js';
import { PresenceService } from './services/presence.service.js';

describe('PresenceService & ChatGateway Auth', () => {
  it('tracks multi-device connections and only marks offline when the last socket disconnects', () => {
    const presence = new PresenceService();
    const userId = randomUUID();

    const first = presence.registerConnection(userId, 'sock-1');
    expect(first.transitionedToOnline).toBe(true);
    expect(presence.isUserOnline(userId)).toBe(true);

    const second = presence.registerConnection(userId, 'sock-2');
    expect(second.transitionedToOnline).toBe(false);
    expect(presence.isUserOnline(userId)).toBe(true);

    const closeFirst = presence.unregisterConnection('sock-1');
    expect(closeFirst?.transitionedToOffline).toBe(false);
    expect(presence.isUserOnline(userId)).toBe(true);

    const closeSecond = presence.unregisterConnection('sock-2');
    expect(closeSecond?.transitionedToOffline).toBe(true);
    expect(closeSecond?.lastSeenAt).toBeTruthy();
    expect(presence.isUserOnline(userId)).toBe(false);
  });

  it('rejects unauthenticated socket handshakes and authenticates valid JWTs', async () => {
    const presence = new PresenceService();
    const userId = randomUUID();
    const jwtService = {
      verifyAsync: vi.fn(),
    } as unknown as JwtService;
    const configService = {
      getOrThrow: vi.fn().mockReturnValue('test-secret'),
    } as unknown as ConfigService;
    const usersRepo = {
      findOne: vi.fn().mockResolvedValue(
        Object.assign(new User(), {
          id: userId,
          username: 'alice',
          isActive: true,
        }),
      ),
    } as unknown as Repository<User>;
    const chatService = {
      getUserConversationIds: vi.fn().mockResolvedValue([]),
    } as unknown as ChatService;
    const messageService = {} as unknown as MessageService;

    const gateway = new ChatGateway(
      jwtService,
      configService,
      usersRepo,
      chatService,
      messageService,
      presence,
    );

    const unauthDisconnect = vi.fn();
    const unauthSocket = {
      id: 'sock-unauth',
      handshake: { auth: {}, headers: {}, query: {} },
      data: {},
      emit: vi.fn(),
      disconnect: unauthDisconnect,
      join: vi.fn(),
    } as unknown as Socket;

    await gateway.handleConnection(unauthSocket);
    expect(unauthDisconnect).toHaveBeenCalledWith(true);

    (jwtService.verifyAsync as ReturnType<typeof vi.fn>).mockResolvedValue({
      sub: userId,
      username: 'alice',
      email: 'alice@example.com',
      type: 'access',
    });

    const validDisconnect = vi.fn();
    const validJoin = vi.fn();
    const validSocket = {
      id: 'sock-valid',
      handshake: { auth: { token: 'valid.jwt.token' }, headers: {}, query: {} },
      data: {},
      emit: vi.fn(),
      disconnect: validDisconnect,
      join: validJoin,
    } as unknown as Socket;

    await gateway.handleConnection(validSocket);
    expect(validDisconnect).not.toHaveBeenCalled();
    expect(validSocket.data.userId).toBe(userId);
    expect(validJoin).toHaveBeenCalledWith(`user:${userId}`);
    expect(presence.isUserOnline(userId)).toBe(true);
  });
});

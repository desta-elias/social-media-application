import { Injectable } from '@nestjs/common';

export interface PresenceTransition {
  userId: string;
  transitionedToOnline: boolean;
  transitionedToOffline: boolean;
  lastSeenAt: string | null;
}

/**
 * In-memory presence and active-conversation registry with multi-device socket
 * tracking. Designed behind a single-instance contract that can later be backed
 * by a Redis adapter/hash without changing gateway or service callers.
 */
@Injectable()
export class PresenceService {
  private readonly userSockets = new Map<string, Set<string>>();
  private readonly socketUser = new Map<string, string>();
  private readonly socketActiveConversation = new Map<string, string>();
  private readonly lastSeenAt = new Map<string, string>();
  private readonly rateWindows = new Map<string, number[]>();

  registerConnection(userId: string, socketId: string): PresenceTransition {
    const existing = this.userSockets.get(userId) ?? new Set<string>();
    const wasOffline = existing.size === 0;
    existing.add(socketId);
    this.userSockets.set(userId, existing);
    this.socketUser.set(socketId, userId);

    return {
      userId,
      transitionedToOnline: wasOffline,
      transitionedToOffline: false,
      lastSeenAt: null,
    };
  }

  unregisterConnection(socketId: string): PresenceTransition | null {
    const userId = this.socketUser.get(socketId);
    this.socketUser.delete(socketId);
    this.socketActiveConversation.delete(socketId);
    this.rateWindows.delete(socketId);

    if (!userId) {
      return null;
    }

    const sockets = this.userSockets.get(userId);
    if (!sockets) {
      return null;
    }

    sockets.delete(socketId);
    if (sockets.size === 0) {
      this.userSockets.delete(userId);
      const seenAt = new Date().toISOString();
      this.lastSeenAt.set(userId, seenAt);
      return {
        userId,
        transitionedToOnline: false,
        transitionedToOffline: true,
        lastSeenAt: seenAt,
      };
    }

    return {
      userId,
      transitionedToOnline: false,
      transitionedToOffline: false,
      lastSeenAt: null,
    };
  }

  isUserOnline(userId: string): boolean {
    const sockets = this.userSockets.get(userId);
    return sockets !== undefined && sockets.size > 0;
  }

  getLastSeenAt(userId: string): string | null {
    if (this.isUserOnline(userId)) {
      return null;
    }
    return this.lastSeenAt.get(userId) ?? null;
  }

  getSocketIdsForUser(userId: string): string[] {
    return [...(this.userSockets.get(userId) ?? [])];
  }

  setActiveConversation(
    socketId: string,
    conversationId: string | null,
  ): void {
    if (!conversationId) {
      this.socketActiveConversation.delete(socketId);
      return;
    }
    this.socketActiveConversation.set(socketId, conversationId);
  }

  isUserViewingConversation(userId: string, conversationId: string): boolean {
    const sockets = this.userSockets.get(userId);
    if (!sockets || sockets.size === 0) {
      return false;
    }
    for (const socketId of sockets) {
      if (this.socketActiveConversation.get(socketId) === conversationId) {
        return true;
      }
    }
    return false;
  }

  checkRateLimit(
    socketId: string,
    maxEvents = 40,
    windowMs = 10_000,
  ): boolean {
    const now = Date.now();
    const cutoff = now - windowMs;
    const timestamps = (this.rateWindows.get(socketId) ?? []).filter(
      (ts) => ts > cutoff,
    );
    if (timestamps.length >= maxEvents) {
      this.rateWindows.set(socketId, timestamps);
      return false;
    }
    timestamps.push(now);
    this.rateWindows.set(socketId, timestamps);
    return true;
  }

  clear(): void {
    this.userSockets.clear();
    this.socketUser.clear();
    this.socketActiveConversation.clear();
    this.lastSeenAt.clear();
    this.rateWindows.clear();
  }
}

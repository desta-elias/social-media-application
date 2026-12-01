import { Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { ListNotificationsDto } from './dto/list-notifications.dto.js';
import {
  Notification,
  NotificationType,
} from './entities/notification.entity.js';

export interface CreateNotificationInput {
  recipientId: string;
  actorId: string;
  type: NotificationType;
  entityId?: string | null;
  message?: string | null;
}

export interface NotificationItemDto {
  id: string;
  type: NotificationType;
  entityId: string | null;
  message: string | null;
  isRead: boolean;
  createdAt: Date;
  actor: {
    id: string;
    username: string;
    fullName: string;
    avatarUrl: string | null;
  } | null;
}

@Injectable()
export class NotificationsService {
  constructor(
    @InjectRepository(Notification)
    private readonly notificationsRepository: Repository<Notification>,
  ) {}

  async createNotification(
    input: CreateNotificationInput,
  ): Promise<Notification | null> {
    if (input.recipientId === input.actorId) {
      return null;
    }

    // Prevent unnecessary duplicate unread notifications for identical actions
    if (
      input.type === NotificationType.POST_LIKE ||
      input.type === NotificationType.FOLLOW_REQUEST ||
      input.type === NotificationType.NEW_FOLLOW
    ) {
      const existing = await this.notificationsRepository.findOne({
        where: {
          recipientId: input.recipientId,
          actorId: input.actorId,
          type: input.type,
          entityId: input.entityId ?? undefined,
          isRead: false,
        },
      });
      if (existing) {
        return existing;
      }
    }

    const notification = this.notificationsRepository.create({
      recipientId: input.recipientId,
      actorId: input.actorId,
      type: input.type,
      entityId: input.entityId ?? null,
      message: input.message ?? null,
      isRead: false,
    });

    const saved = await this.notificationsRepository.save(notification);
    // Future WebSocket / FCM push hook can emit `saved` here without changing callers.
    return saved;
  }

  async listForUser(userId: string, query: ListNotificationsDto) {
    const page = query.page ?? 1;
    const limit = query.limit ?? 20;

    const [items, total] = await this.notificationsRepository
      .createQueryBuilder('notification')
      .leftJoinAndSelect('notification.actor', 'actor')
      .leftJoinAndSelect('actor.profile', 'actorProfile')
      .where('notification.recipientId = :userId', { userId })
      .orderBy('notification.createdAt', 'DESC')
      .skip((page - 1) * limit)
      .take(limit)
      .getManyAndCount();

    return {
      items: items.map((n): NotificationItemDto => ({
        id: n.id,
        type: n.type,
        entityId: n.entityId,
        message: n.message,
        isRead: n.isRead,
        createdAt: n.createdAt,
        actor: n.actor
          ? {
              id: n.actor.id,
              username: n.actor.username,
              fullName: n.actor.profile?.fullName ?? n.actor.username,
              avatarUrl: n.actor.profile?.avatarUrl ?? null,
            }
          : null,
      })),
      meta: {
        page,
        limit,
        total,
        totalPages: Math.max(1, Math.ceil(total / limit)),
      },
    };
  }

  async markAsRead(
    userId: string,
    notificationId: string,
  ): Promise<{ id: string; isRead: true }> {
    const notification = await this.notificationsRepository.findOne({
      where: { id: notificationId, recipientId: userId },
    });

    if (!notification) {
      throw new NotFoundException('Notification not found');
    }

    if (!notification.isRead) {
      notification.isRead = true;
      await this.notificationsRepository.save(notification);
    }

    return { id: notification.id, isRead: true };
  }

  async markAllAsRead(userId: string): Promise<{ updatedCount: number }> {
    const result = await this.notificationsRepository.update(
      { recipientId: userId, isRead: false },
      { isRead: true },
    );
    return { updatedCount: result.affected ?? 0 };
  }

  async markConversationNotificationsRead(
    userId: string,
    conversationId: string,
  ): Promise<number> {
    const result = await this.notificationsRepository.update(
      {
        recipientId: userId,
        type: NotificationType.NEW_MESSAGE,
        entityId: conversationId,
        isRead: false,
      },
      { isRead: true },
    );
    return result.affected ?? 0;
  }

  async getUnreadCount(userId: string): Promise<{ unreadCount: number }> {
    const unreadCount = await this.notificationsRepository.count({
      where: { recipientId: userId, isRead: false },
    });
    return { unreadCount };
  }
}

import { Module } from '@nestjs/common';
import { TypeOrmModule } from '@nestjs/typeorm';
import { AuthModule } from '../auth/auth.module.js';
import { MediaModule } from '../media/media.module.js';
import { NotificationsModule } from '../notifications/notifications.module.js';
import { Post } from '../posts/entities/post.entity.js';
import { PostsModule } from '../posts/posts.module.js';
import { User } from '../users/entities/user.entity.js';
import { ChatController } from './controllers/chat.controller.js';
import { ConversationParticipant } from './entities/conversation-participant.entity.js';
import { Conversation } from './entities/conversation.entity.js';
import { MessageAttachment } from './entities/message-attachment.entity.js';
import { MessageReaction } from './entities/message-reaction.entity.js';
import { Message } from './entities/message.entity.js';
import { ChatGateway } from './gateways/chat.gateway.js';
import { ChatService } from './services/chat.service.js';
import { MessageService } from './services/message.service.js';
import { PresenceService } from './services/presence.service.js';

@Module({
  imports: [
    TypeOrmModule.forFeature([
      Conversation,
      ConversationParticipant,
      Message,
      MessageAttachment,
      MessageReaction,
      User,
      Post,
    ]),
    AuthModule,
    MediaModule,
    PostsModule,
    NotificationsModule,
  ],
  controllers: [ChatController],
  providers: [PresenceService, ChatService, MessageService, ChatGateway],
  exports: [ChatService, MessageService, PresenceService, ChatGateway],
})
export class ChatModule {}

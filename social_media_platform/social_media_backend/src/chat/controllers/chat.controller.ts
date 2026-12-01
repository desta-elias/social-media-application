import {
  Body,
  Controller,
  Delete,
  Get,
  Param,
  ParseUUIDPipe,
  Patch,
  Post,
  Query,
  UploadedFile,
  UseGuards,
  UseInterceptors,
} from '@nestjs/common';
import { FileInterceptor } from '@nestjs/platform-express';
import {
  ApiBearerAuth,
  ApiBody,
  ApiConsumes,
  ApiOperation,
  ApiResponse,
  ApiTags,
} from '@nestjs/swagger';
import { CurrentUser } from '../../common/decorators/current-user.decorator.js';
import { JwtAuthGuard } from '../../common/guards/jwt-auth.guard.js';
import type { AuthenticatedUser } from '../../common/interfaces/authenticated-user.interface.js';
import { CreateMessageDto } from '../dto/create-message.dto.js';
import { ListConversationsQueryDto } from '../dto/list-conversations-query.dto.js';
import { ListMessagesQueryDto } from '../dto/list-messages-query.dto.js';
import { MessageReactionDto } from '../dto/reaction.dto.js';
import { StartDirectConversationDto } from '../dto/start-direct-conversation.dto.js';
import { UpdateConversationPreferencesDto } from '../dto/update-conversation-preferences.dto.js';
import { UpdateMessageDto } from '../dto/update-message.dto.js';
import { ChatGateway } from '../gateways/chat.gateway.js';
import { ChatService } from '../services/chat.service.js';
import { MessageService } from '../services/message.service.js';

@ApiTags('Chat')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('chat')
export class ChatController {
  constructor(
    private readonly chatService: ChatService,
    private readonly messageService: MessageService,
    private readonly chatGateway: ChatGateway,
  ) {}

  @Post('conversations/direct')
  @ApiOperation({ summary: 'Start or get existing 1-to-1 conversation' })
  @ApiResponse({ status: 201, description: 'Direct conversation resolved' })
  async startDirect(
    @CurrentUser() user: AuthenticatedUser,
    @Body() dto: StartDirectConversationDto,
  ) {
    return this.chatService.startOrGetDirectConversation(
      user.userId,
      dto.targetUserId,
    );
  }

  @Get('conversations')
  @ApiOperation({ summary: 'List current user conversations' })
  async listConversations(
    @CurrentUser() user: AuthenticatedUser,
    @Query() query: ListConversationsQueryDto,
  ) {
    return this.chatService.listConversations(user.userId, query);
  }

  @Get('unread-count')
  @ApiOperation({ summary: 'Get total unread messages count across chats' })
  async getUnreadCount(@CurrentUser() user: AuthenticatedUser) {
    return this.chatService.getTotalUnreadCount(user.userId);
  }

  @Get('conversations/:id')
  @ApiOperation({ summary: 'Get a single conversation by ID' })
  async getConversation(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.chatService.getConversationById(id, user.userId);
  }

  @Patch('conversations/:id/preferences')
  @ApiOperation({
    summary: 'Update mute, archive, or soft-delete preference for self',
  })
  async updatePreferences(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdateConversationPreferencesDto,
  ) {
    return this.chatService.updatePreferences(id, user.userId, dto);
  }

  @Get('conversations/:id/messages')
  @ApiOperation({ summary: 'Get cursor-paginated messages for a conversation' })
  async listMessages(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
    @Query() query: ListMessagesQueryDto,
  ) {
    return this.messageService.listMessages(id, user.userId, query);
  }

  @Post('conversations/:id/messages')
  @ApiOperation({ summary: 'Send a message over REST (and broadcast via WS)' })
  async sendMessage(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: CreateMessageDto,
  ) {
    const { message, isDuplicate } = await this.messageService.sendMessage(
      id,
      user.userId,
      dto,
    );
    if (!isDuplicate) {
      await this.chatGateway.broadcastNewMessage(message);
    }
    return message;
  }

  @Post('conversations/:id/read')
  @ApiOperation({ summary: 'Mark messages in a conversation as read' })
  async markRead(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() body?: { lastReadMessageId?: string },
  ) {
    const result = await this.messageService.markRead(
      id,
      user.userId,
      body?.lastReadMessageId,
    );
    await this.chatGateway.broadcastMessagesRead(result);
    return result;
  }

  @Patch('messages/:id')
  @ApiOperation({ summary: 'Edit your own message' })
  async editMessage(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: UpdateMessageDto,
  ) {
    const updated = await this.messageService.editMessage(id, user.userId, dto);
    await this.chatGateway.broadcastMessageUpdated(updated);
    return updated;
  }

  @Delete('messages/:id')
  @ApiOperation({ summary: 'Soft-delete your own message' })
  async deleteMessage(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    const deleted = await this.messageService.deleteMessage(id, user.userId);
    await this.chatGateway.broadcastMessageDeleted(deleted);
    return deleted;
  }

  @Post('messages/:id/reactions')
  @ApiOperation({ summary: 'Add an emoji reaction to a message' })
  async addReaction(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: MessageReactionDto,
  ) {
    const result = await this.messageService.addReaction(
      id,
      user.userId,
      dto.emoji,
    );
    await this.chatGateway.broadcastReactionUpdated(result);
    return result;
  }

  @Delete('messages/:id/reactions')
  @ApiOperation({ summary: 'Remove an emoji reaction from a message' })
  async removeReaction(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
    @Body() dto: MessageReactionDto,
  ) {
    const result = await this.messageService.removeReaction(
      id,
      user.userId,
      dto.emoji,
    );
    await this.chatGateway.broadcastReactionUpdated(result);
    return result;
  }

  @Post('attachments/upload')
  @UseInterceptors(
    FileInterceptor('file', {
      limits: {
        fileSize: 55 * 1024 * 1024,
      },
    }),
  )
  @ApiConsumes('multipart/form-data')
  @ApiBody({
    schema: {
      type: 'object',
      required: ['file'],
      properties: {
        file: { type: 'string', format: 'binary' },
      },
    },
  })
  @ApiOperation({ summary: 'Upload an image, video, or safe document for chat' })
  async uploadAttachment(
    @CurrentUser() user: AuthenticatedUser,
    @UploadedFile() file: Express.Multer.File,
  ) {
    return this.chatService.uploadAttachment(user.userId, file);
  }

  @Get('attachments/:id')
  @ApiOperation({
    summary: 'Get authorized attachment metadata for a chat participant',
  })
  async getAttachment(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    const { storageKey: _storageKey, ...safeAttachment } =
      await this.chatService.getAuthorizedAttachment(id, user.userId);
    return safeAttachment;
  }
}

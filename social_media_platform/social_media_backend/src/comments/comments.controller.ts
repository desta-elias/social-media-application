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
  UseGuards,
} from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiOperation,
  ApiResponse,
  ApiTags,
} from '@nestjs/swagger';
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import type { AuthenticatedUser } from '../common/interfaces/authenticated-user.interface.js';
import { PostPaginationDto } from '../posts/dto/post-query.dto.js';
import { CommentsService } from './comments.service.js';
import { CreateCommentDto } from './dto/create-comment.dto.js';
import { UpdateCommentDto } from './dto/update-comment.dto.js';

@ApiTags('Comments')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller()
export class CommentsController {
  constructor(private readonly commentsService: CommentsService) {}

  @Post('posts/:id/comments')
  @ApiOperation({ summary: 'Create a comment on a post' })
  @ApiResponse({ status: 201, description: 'Comment created' })
  async create(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) postId: string,
    @Body() dto: CreateCommentDto,
  ) {
    return this.commentsService.createComment(postId, user.userId, dto);
  }

  @Get('posts/:id/comments')
  @ApiOperation({ summary: 'List paginated comments and replies for a post' })
  @ApiResponse({ status: 200, description: 'Paginated comments' })
  async list(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) postId: string,
    @Query() query: PostPaginationDto,
  ) {
    return this.commentsService.listPostComments(postId, user.userId, query);
  }

  @Patch('comments/:id')
  @ApiOperation({ summary: 'Edit own comment' })
  @ApiResponse({ status: 200, description: 'Comment updated' })
  async update(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) commentId: string,
    @Body() dto: UpdateCommentDto,
  ) {
    return this.commentsService.updateComment(commentId, user.userId, dto);
  }

  @Delete('comments/:id')
  @ApiOperation({ summary: 'Delete own comment' })
  @ApiResponse({ status: 200, description: 'Comment deleted' })
  async remove(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) commentId: string,
  ) {
    return this.commentsService.deleteComment(commentId, user.userId);
  }

  @Post('comments/:id/replies')
  @ApiOperation({ summary: 'Reply to an existing comment' })
  @ApiResponse({ status: 201, description: 'Reply created' })
  async reply(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) commentId: string,
    @Body() dto: CreateCommentDto,
  ) {
    return this.commentsService.createReply(commentId, user.userId, dto);
  }
}

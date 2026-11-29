import {
  Controller,
  Delete,
  Get,
  HttpCode,
  HttpStatus,
  Param,
  ParseUUIDPipe,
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
import { LikesService } from './likes.service.js';

@ApiTags('Likes')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('posts/:id')
export class LikesController {
  constructor(private readonly likesService: LikesService) {}

  @Post('like')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Like a visible post' })
  @ApiResponse({ status: 200, description: 'Post liked' })
  async like(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) postId: string,
  ) {
    return this.likesService.likePost(postId, user.userId);
  }

  @Delete('like')
  @ApiOperation({ summary: 'Unlike a post' })
  @ApiResponse({ status: 200, description: 'Post unliked' })
  async unlike(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) postId: string,
  ) {
    return this.likesService.unlikePost(postId, user.userId);
  }

  @Get('likes')
  @ApiOperation({ summary: 'List users who liked a visible post' })
  @ApiResponse({ status: 200, description: 'Paginated likes' })
  async listLikes(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) postId: string,
    @Query() query: PostPaginationDto,
  ) {
    return this.likesService.listLikes(postId, user.userId, query);
  }
}

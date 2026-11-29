import { Controller, Get, Query, UseGuards } from '@nestjs/common';
import {
  ApiBearerAuth,
  ApiOperation,
  ApiResponse,
  ApiTags,
} from '@nestjs/swagger';
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import type { AuthenticatedUser } from '../common/interfaces/authenticated-user.interface.js';
import { FeedCursorQueryDto } from '../posts/dto/post-query.dto.js';
import { FeedService } from './feed.service.js';

@ApiTags('Feed')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('feed')
export class FeedController {
  constructor(private readonly feedService: FeedService) {}

  @Get()
  @ApiOperation({ summary: 'Get cursor-paginated home feed for current user' })
  @ApiResponse({ status: 200, description: 'Paginated feed posts' })
  async getFeed(
    @CurrentUser() user: AuthenticatedUser,
    @Query() query: FeedCursorQueryDto,
  ) {
    return this.feedService.getFeed(user.userId, query);
  }
}

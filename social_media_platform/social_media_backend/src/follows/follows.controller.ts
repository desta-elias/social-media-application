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
import { FollowsService } from './follows.service.js';

@ApiTags('Follows')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('users')
export class FollowsController {
  constructor(private readonly followsService: FollowsService) {}

  @Get('me/follow-requests')
  @ApiOperation({ summary: 'List pending incoming follow requests' })
  @ApiResponse({ status: 200, description: 'Paginated follow requests' })
  async listRequests(
    @CurrentUser() user: AuthenticatedUser,
    @Query() query: PostPaginationDto,
  ) {
    return this.followsService.listIncomingRequests(user.userId, query);
  }

  @Post('me/follow-requests/:id/accept')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Accept a pending incoming follow request' })
  @ApiResponse({ status: 200, description: 'Follow request accepted' })
  async acceptRequest(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) requestId: string,
  ) {
    return this.followsService.acceptFollowRequest(user.userId, requestId);
  }

  @Post('me/follow-requests/:id/reject')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Reject a pending incoming follow request' })
  @ApiResponse({ status: 200, description: 'Follow request rejected' })
  async rejectRequest(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) requestId: string,
  ) {
    return this.followsService.rejectFollowRequest(user.userId, requestId);
  }

  @Post(':id/follow')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Follow a user or send a follow request' })
  @ApiResponse({ status: 200, description: 'Follow created or requested' })
  async follow(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) targetUserId: string,
  ) {
    return this.followsService.followUser(user.userId, targetUserId);
  }

  @Delete(':id/follow')
  @ApiOperation({ summary: 'Unfollow a user or cancel pending follow request' })
  @ApiResponse({ status: 200, description: 'Unfollowed user' })
  async unfollow(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) targetUserId: string,
  ) {
    return this.followsService.unfollowUser(user.userId, targetUserId);
  }

  @Get(':id/followers')
  @ApiOperation({ summary: 'List accepted followers for a user' })
  @ApiResponse({ status: 200, description: 'Paginated followers' })
  async followers(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) targetUserId: string,
    @Query() query: PostPaginationDto,
  ) {
    return this.followsService.listFollowers(targetUserId, user.userId, query);
  }

  @Get(':id/following')
  @ApiOperation({ summary: 'List accounts followed by a user' })
  @ApiResponse({ status: 200, description: 'Paginated following list' })
  async following(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) targetUserId: string,
    @Query() query: PostPaginationDto,
  ) {
    return this.followsService.listFollowing(targetUserId, user.userId, query);
  }
}

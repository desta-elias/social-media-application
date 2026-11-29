import {
  Controller,
  Get,
  Param,
  ParseUUIDPipe,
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
import { PostPaginationDto } from './dto/post-query.dto.js';
import { PostsService } from './posts.service.js';

@ApiTags('Posts')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('users')
export class UserPostsController {
  constructor(private readonly postsService: PostsService) {}

  @Get(':id/posts')
  @ApiOperation({ summary: 'List visible posts authored by a specific user' })
  @ApiResponse({ status: 200, description: 'Paginated user posts' })
  async listUserPosts(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) targetUserId: string,
    @Query() query: PostPaginationDto,
  ) {
    return this.postsService.listUserPosts(targetUserId, user.userId, query);
  }
}

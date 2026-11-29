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
import { BookmarksService } from './bookmarks.service.js';

@ApiTags('Bookmarks')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller()
export class BookmarksController {
  constructor(private readonly bookmarksService: BookmarksService) {}

  @Post('posts/:id/bookmark')
  @HttpCode(HttpStatus.OK)
  @ApiOperation({ summary: 'Save a post to authenticated user private bookmarks' })
  @ApiResponse({ status: 200, description: 'Post bookmarked' })
  async bookmark(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) postId: string,
  ) {
    return this.bookmarksService.bookmarkPost(postId, user.userId);
  }

  @Delete('posts/:id/bookmark')
  @ApiOperation({ summary: 'Remove a post from authenticated user bookmarks' })
  @ApiResponse({ status: 200, description: 'Bookmark removed' })
  async removeBookmark(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) postId: string,
  ) {
    return this.bookmarksService.removeBookmark(postId, user.userId);
  }

  @Get('users/me/bookmarks')
  @ApiOperation({ summary: 'List authenticated user private bookmarked posts' })
  @ApiResponse({ status: 200, description: 'Paginated saved posts' })
  async myBookmarks(
    @CurrentUser() user: AuthenticatedUser,
    @Query() query: PostPaginationDto,
  ) {
    return this.bookmarksService.listMyBookmarks(user.userId, query);
  }
}

import {
  Body,
  Controller,
  Delete,
  Param,
  ParseUUIDPipe,
  Post,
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
import { CurrentUser } from '../common/decorators/current-user.decorator.js';
import { JwtAuthGuard } from '../common/guards/jwt-auth.guard.js';
import type { AuthenticatedUser } from '../common/interfaces/authenticated-user.interface.js';
import { PresignMediaDto } from './dto/presign-media.dto.js';
import { MediaService } from './media.service.js';

@ApiTags('Media')
@ApiBearerAuth()
@UseGuards(JwtAuthGuard)
@Controller('media')
export class MediaController {
  constructor(private readonly mediaService: MediaService) {}

  @Post('upload')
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
  @ApiOperation({ summary: 'Upload an image or video attachment' })
  @ApiResponse({ status: 201, description: 'Media uploaded successfully' })
  async upload(
    @CurrentUser() user: AuthenticatedUser,
    @UploadedFile() file: Express.Multer.File,
  ) {
    return this.mediaService.uploadFile(user.userId, file);
  }

  @Post('presign')
  @ApiOperation({
    summary: 'Generate signed direct upload URL (when S3 provider is active)',
  })
  @ApiResponse({ status: 201, description: 'Presigned upload URL created' })
  async presign(
    @CurrentUser() user: AuthenticatedUser,
    @Body() dto: PresignMediaDto,
  ) {
    return this.mediaService.createPresignedUpload(user.userId, dto);
  }

  @Delete(':id')
  @ApiOperation({ summary: 'Delete an uploaded media attachment owned by user' })
  @ApiResponse({ status: 200, description: 'Media deleted successfully' })
  @ApiResponse({ status: 403, description: 'Not owner of media' })
  async remove(
    @CurrentUser() user: AuthenticatedUser,
    @Param('id', ParseUUIDPipe) id: string,
  ) {
    return this.mediaService.deleteMedia(user.userId, id);
  }
}

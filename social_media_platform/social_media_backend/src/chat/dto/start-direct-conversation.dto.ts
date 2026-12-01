import { ApiProperty } from '@nestjs/swagger';
import { IsUUID } from 'class-validator';

export class StartDirectConversationDto {
  @ApiProperty({
    description: 'UUID of the target user to open a direct conversation with',
  })
  @IsUUID()
  targetUserId: string;
}

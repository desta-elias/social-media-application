import { Injectable, NotFoundException } from '@nestjs/common';
import { InjectRepository } from '@nestjs/typeorm';
import { Repository } from 'typeorm';
import { SearchUsersDto } from './dto/search-users.dto.js';
import {
  type PrivateUserDto,
  type PublicUserDto,
  serializePrivateUser,
  serializePublicUser,
} from './dto/user-response.dto.js';
import { User } from './entities/user.entity.js';

export interface PaginatedUsersResult {
  items: PublicUserDto[];
  meta: {
    page: number;
    limit: number;
    total: number;
    totalPages: number;
  };
}

@Injectable()
export class UsersService {
  constructor(
    @InjectRepository(User)
    private readonly usersRepository: Repository<User>,
  ) {}

  async getCurrentUser(userId: string): Promise<PrivateUserDto> {
    const user = await this.usersRepository.findOne({
      where: { id: userId },
      relations: { profile: true },
    });

    if (!user) {
      throw new NotFoundException('User not found');
    }

    return serializePrivateUser(user);
  }

  async findPublicById(id: string): Promise<PublicUserDto> {
    const user = await this.usersRepository.findOne({
      where: { id, isActive: true },
      relations: { profile: true },
    });

    if (!user) {
      throw new NotFoundException('User not found');
    }

    return serializePublicUser(user);
  }

  async search(queryDto: SearchUsersDto): Promise<PaginatedUsersResult> {
    const page = queryDto.page ?? 1;
    const limit = queryDto.limit ?? 20;
    const rawQuery = queryDto.q?.trim() ?? '';

    const qb = this.usersRepository
      .createQueryBuilder('user')
      .leftJoinAndSelect('user.profile', 'profile')
      .where('user.isActive = :isActive', { isActive: true });

    if (rawQuery.length > 0) {
      const escaped = rawQuery.replace(/[\\%_]/g, '\\$&');
      const pattern = `%${escaped}%`;
      qb.andWhere(
        '(user.username ILIKE :pattern OR profile.fullName ILIKE :pattern)',
        { pattern },
      );
    }

    qb.orderBy('user.createdAt', 'DESC')
      .skip((page - 1) * limit)
      .take(limit);

    const [users, total] = await qb.getManyAndCount();

    return {
      items: users.map(serializePublicUser),
      meta: {
        page,
        limit,
        total,
        totalPages: Math.max(1, Math.ceil(total / limit)),
      },
    };
  }
}

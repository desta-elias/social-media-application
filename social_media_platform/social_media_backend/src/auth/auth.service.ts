import { createHash, randomBytes } from 'node:crypto';
import {
  BadRequestException,
  ConflictException,
  ForbiddenException,
  Injectable,
  UnauthorizedException,
} from '@nestjs/common';
import { ConfigService } from '@nestjs/config';
import { JwtService } from '@nestjs/jwt';
import { InjectRepository } from '@nestjs/typeorm';
import * as argon2 from 'argon2';
import { DataSource, IsNull, Repository } from 'typeorm';
import { Profile } from '../profiles/entities/profile.entity.js';
import {
  type PrivateUserDto,
  serializePrivateUser,
} from '../users/dto/user-response.dto.js';
import { User } from '../users/entities/user.entity.js';
import { UsersService } from '../users/users.service.js';
import { LoginDto } from './dto/login.dto.js';
import { LogoutDto } from './dto/logout.dto.js';
import { RefreshTokenDto } from './dto/refresh-token.dto.js';
import { RegisterDto } from './dto/register.dto.js';
import { RefreshToken } from './entities/refresh-token.entity.js';

export interface AuthSessionResponse {
  accessToken: string;
  refreshToken: string;
  tokenType: 'Bearer';
  expiresIn: number;
  user: PrivateUserDto;
}

@Injectable()
export class AuthService {
  constructor(
    private readonly dataSource: DataSource,
    private readonly jwtService: JwtService,
    private readonly configService: ConfigService,
    private readonly usersService: UsersService,
    @InjectRepository(User)
    private readonly usersRepository: Repository<User>,
    @InjectRepository(RefreshToken)
    private readonly refreshTokensRepository: Repository<RefreshToken>,
  ) {}

  async register(dto: RegisterDto): Promise<AuthSessionResponse> {
    if (dto.password !== dto.confirmPassword) {
      throw new BadRequestException('Passwords do not match');
    }

    const email = dto.email.trim().toLowerCase();
    const username = dto.username.trim().toLowerCase();
    const fullName = dto.fullName.trim();

    const passwordHash = await argon2.hash(dto.password, {
      type: argon2.argon2id,
    });

    const { savedUser, rawRefreshToken } = await this.dataSource.transaction(
      async (manager) => {
        const userRepo = manager.getRepository(User);
        const profileRepo = manager.getRepository(Profile);
        const tokenRepo = manager.getRepository(RefreshToken);

        const existingByEmail = await userRepo.findOne({ where: { email } });
        if (existingByEmail) {
          throw new ConflictException('Email address is already registered');
        }

        const existingByUsername = await userRepo.findOne({
          where: { username },
        });
        if (existingByUsername) {
          throw new ConflictException('Username is already taken');
        }

        const user = userRepo.create({
          email,
          username,
          passwordHash,
          isActive: true,
          emailVerified: false,
        });
        const createdUser = await userRepo.save(user);

        const profile = profileRepo.create({
          userId: createdUser.id,
          fullName,
        });
        const createdProfile = await profileRepo.save(profile);
        createdUser.profile = createdProfile;

        const rawToken = this.generateOpaqueRefreshToken();
        const tokenEntity = tokenRepo.create({
          userId: createdUser.id,
          tokenHash: this.hashRefreshToken(rawToken),
          expiresAt: this.computeRefreshExpiryDate(),
          revokedAt: null,
          replacedByTokenId: null,
        });
        await tokenRepo.save(tokenEntity);

        return { savedUser: createdUser, rawRefreshToken: rawToken };
      },
    );

    return this.buildSessionResponse(savedUser, rawRefreshToken);
  }

  async login(dto: LoginDto): Promise<AuthSessionResponse> {
    const identifier = dto.identifier.trim().toLowerCase();

    const user = await this.usersRepository
      .createQueryBuilder('user')
      .addSelect('user.passwordHash')
      .leftJoinAndSelect('user.profile', 'profile')
      .where('user.email = :identifier OR user.username = :identifier', {
        identifier,
      })
      .getOne();

    if (!user) {
      throw new UnauthorizedException('Invalid credentials');
    }

    const passwordValid = await argon2.verify(user.passwordHash, dto.password);
    if (!passwordValid) {
      throw new UnauthorizedException('Invalid credentials');
    }

    if (!user.isActive) {
      throw new ForbiddenException('Account is inactive');
    }

    const rawRefreshToken = this.generateOpaqueRefreshToken();
    const tokenEntity = this.refreshTokensRepository.create({
      userId: user.id,
      tokenHash: this.hashRefreshToken(rawRefreshToken),
      expiresAt: this.computeRefreshExpiryDate(),
      revokedAt: null,
      replacedByTokenId: null,
    });
    await this.refreshTokensRepository.save(tokenEntity);

    return this.buildSessionResponse(user, rawRefreshToken);
  }

  async refresh(dto: RefreshTokenDto): Promise<AuthSessionResponse> {
    const incomingHash = this.hashRefreshToken(dto.refreshToken);

    const existingToken = await this.refreshTokensRepository.findOne({
      where: { tokenHash: incomingHash },
      relations: {
        user: {
          profile: true,
        },
      },
    });

    if (!existingToken || !existingToken.user) {
      throw new UnauthorizedException('Invalid refresh token');
    }

    // Reuse detection: a previously rotated or revoked token was replayed
    if (existingToken.revokedAt !== null) {
      await this.revokeAllUserTokens(existingToken.userId);
      throw new UnauthorizedException(
        'Refresh token reuse detected. All sessions revoked.',
      );
    }

    if (existingToken.expiresAt.getTime() <= Date.now()) {
      existingToken.revokedAt = new Date();
      await this.refreshTokensRepository.save(existingToken);
      throw new UnauthorizedException('Refresh token has expired');
    }

    if (!existingToken.user.isActive) {
      await this.revokeAllUserTokens(existingToken.userId);
      throw new ForbiddenException('Account is inactive');
    }

    const newRawToken = this.generateOpaqueRefreshToken();

    await this.dataSource.transaction(async (manager) => {
      const tokenRepo = manager.getRepository(RefreshToken);

      const replacement = tokenRepo.create({
        userId: existingToken.userId,
        tokenHash: this.hashRefreshToken(newRawToken),
        expiresAt: this.computeRefreshExpiryDate(),
        revokedAt: null,
        replacedByTokenId: null,
      });
      const savedReplacement = await tokenRepo.save(replacement);

      await tokenRepo.update(
        { id: existingToken.id },
        {
          revokedAt: new Date(),
          replacedByTokenId: savedReplacement.id,
        },
      );
    });

    return this.buildSessionResponse(existingToken.user, newRawToken);
  }

  async logout(userId: string, dto: LogoutDto): Promise<{ loggedOut: true }> {
    if (dto.refreshToken) {
      const tokenHash = this.hashRefreshToken(dto.refreshToken);
      await this.refreshTokensRepository.update(
        { userId, tokenHash, revokedAt: IsNull() },
        { revokedAt: new Date() },
      );
    } else {
      await this.revokeAllUserTokens(userId);
    }

    return { loggedOut: true };
  }

  async logoutAll(userId: string): Promise<{ loggedOutAll: true }> {
    await this.revokeAllUserTokens(userId);
    return { loggedOutAll: true };
  }

  async getMe(userId: string): Promise<PrivateUserDto> {
    return this.usersService.getCurrentUser(userId);
  }

  private async revokeAllUserTokens(userId: string): Promise<void> {
    await this.refreshTokensRepository.update(
      { userId, revokedAt: IsNull() },
      { revokedAt: new Date() },
    );
  }

  private async buildSessionResponse(
    user: User,
    rawRefreshToken: string,
  ): Promise<AuthSessionResponse> {
    const expiresInSeconds = this.parseDurationToSeconds(
      this.configService.get<string>('auth.jwtAccessExpiresIn', '15m'),
    );

    const accessToken = await this.jwtService.signAsync(
      {
        sub: user.id,
        email: user.email,
        username: user.username,
      },
      {
        expiresIn: expiresInSeconds,
      },
    );

    return {
      accessToken,
      refreshToken: rawRefreshToken,
      tokenType: 'Bearer',
      expiresIn: expiresInSeconds,
      user: serializePrivateUser(user),
    };
  }

  private generateOpaqueRefreshToken(): string {
    return randomBytes(48).toString('base64url');
  }

  private hashRefreshToken(rawToken: string): string {
    return createHash('sha256').update(rawToken).digest('hex');
  }

  private computeRefreshExpiryDate(): Date {
    const days = this.configService.get<number>(
      'auth.jwtRefreshExpiresInDays',
      7,
    );
    const expiresAt = new Date();
    expiresAt.setDate(expiresAt.getDate() + days);
    return expiresAt;
  }

  private parseDurationToSeconds(duration: string): number {
    const match = /^(\d+)([smhd])$/i.exec(duration.trim());
    if (!match) {
      const numeric = Number(duration);
      return Number.isFinite(numeric) && numeric > 0 ? numeric : 900;
    }

    const value = parseInt(match[1], 10);
    const unit = match[2].toLowerCase();
    switch (unit) {
      case 's':
        return value;
      case 'm':
        return value * 60;
      case 'h':
        return value * 3600;
      case 'd':
        return value * 86400;
      default:
        return 900;
    }
  }
}

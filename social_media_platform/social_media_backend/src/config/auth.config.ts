import { randomBytes } from 'node:crypto';
import { registerAs } from '@nestjs/config';

const ephemeralDevAccessSecret = randomBytes(32).toString('hex');

export default registerAs('auth', () => {
  const nodeEnv = process.env.NODE_ENV ?? 'development';
  const configuredAccessSecret = process.env.JWT_ACCESS_SECRET;

  if (nodeEnv === 'production' && !configuredAccessSecret) {
    throw new Error(
      'JWT_ACCESS_SECRET environment variable must be set in production',
    );
  }

  return {
    jwtAccessSecret: configuredAccessSecret || ephemeralDevAccessSecret,
    jwtAccessExpiresIn: process.env.JWT_ACCESS_EXPIRES_IN ?? '15m',
    jwtRefreshExpiresIn: process.env.JWT_REFRESH_EXPIRES_IN ?? '7d',
    jwtRefreshExpiresInDays: parseInt(
      process.env.JWT_REFRESH_EXPIRES_DAYS ??
        (process.env.JWT_REFRESH_EXPIRES_IN?.replace(/d$/i, '') || '7'),
      10,
    ),
  };
});

import { registerAs } from '@nestjs/config';

export default registerAs('media', () => ({
  provider: (process.env.MEDIA_STORAGE_PROVIDER ?? 'local').toLowerCase(),
  maxFileSizeBytes: parseInt(
    process.env.MEDIA_MAX_FILE_SIZE_BYTES ?? String(50 * 1024 * 1024),
    10,
  ),
  maxImageSizeBytes: parseInt(
    process.env.MEDIA_MAX_IMAGE_SIZE_BYTES ?? String(10 * 1024 * 1024),
    10,
  ),
  maxVideoSizeBytes: parseInt(
    process.env.MEDIA_MAX_VIDEO_SIZE_BYTES ?? String(50 * 1024 * 1024),
    10,
  ),
  maxAttachmentsPerPost: parseInt(
    process.env.MEDIA_MAX_ATTACHMENTS_PER_POST ?? '10',
    10,
  ),
  localUploadDir: process.env.MEDIA_LOCAL_UPLOAD_DIR ?? 'uploads',
  publicBaseUrl: process.env.MEDIA_PUBLIC_BASE_URL ?? 'http://localhost:3000',
  s3: {
    endpoint: process.env.S3_ENDPOINT ?? '',
    region: process.env.S3_REGION ?? 'us-east-1',
    bucket: process.env.S3_BUCKET ?? '',
    accessKeyId: process.env.S3_ACCESS_KEY_ID ?? '',
    secretAccessKey: process.env.S3_SECRET_ACCESS_KEY ?? '',
    publicUrlBase: process.env.S3_PUBLIC_URL_BASE ?? '',
    forcePathStyle: process.env.S3_FORCE_PATH_STYLE === 'true',
  },
  cloudinary: {
    cloudName: process.env.CLOUDINARY_CLOUD_NAME ?? '',
    apiKey: process.env.CLOUDINARY_API_KEY ?? '',
    apiSecret: process.env.CLOUDINARY_API_SECRET ?? '',
    folder: process.env.CLOUDINARY_FOLDER ?? 'social_media_platform',
  },
}));

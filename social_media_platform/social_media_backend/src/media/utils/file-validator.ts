import { BadRequestException } from '@nestjs/common';
import { MediaType } from '../entities/post-media.entity.js';

export interface ValidatedMediaFile {
  mediaType: MediaType;
  mimeType: string;
  extension: string;
}

const IMAGE_MIMES: Record<string, string> = {
  'image/jpeg': 'jpg',
  'image/png': 'png',
  'image/webp': 'webp',
  'image/gif': 'gif',
};

const VIDEO_MIMES: Record<string, string> = {
  'video/mp4': 'mp4',
  'video/quicktime': 'mov',
  'video/webm': 'webm',
};

export function validateMediaBuffer(
  buffer: Buffer,
  declaredMimeType: string,
  limits: { maxImageSizeBytes: number; maxVideoSizeBytes: number },
): ValidatedMediaFile {
  if (!buffer || buffer.length === 0) {
    throw new BadRequestException('Uploaded file is empty');
  }

  const normalizedMime = declaredMimeType.trim().toLowerCase();
  const detectedMime = detectMimeFromMagicBytes(buffer);

  if (!detectedMime) {
    throw new BadRequestException('Unsupported or unrecognized media format');
  }

  // Require declared MIME (when present) to agree with actual file signature category
  if (
    normalizedMime &&
    normalizedMime !== 'application/octet-stream' &&
    normalizedMime !== detectedMime
  ) {
    const bothQuicktimeMp4 =
      (normalizedMime === 'video/quicktime' && detectedMime === 'video/mp4') ||
      (normalizedMime === 'video/mp4' && detectedMime === 'video/quicktime');
    if (!bothQuicktimeMp4) {
      throw new BadRequestException(
        'File contents do not match declared MIME type',
      );
    }
  }

  if (detectedMime in IMAGE_MIMES) {
    if (buffer.length > limits.maxImageSizeBytes) {
      throw new BadRequestException(
        `Image exceeds maximum size of ${limits.maxImageSizeBytes} bytes`,
      );
    }
    return {
      mediaType: MediaType.IMAGE,
      mimeType: detectedMime,
      extension: IMAGE_MIMES[detectedMime],
    };
  }

  if (detectedMime in VIDEO_MIMES) {
    if (buffer.length > limits.maxVideoSizeBytes) {
      throw new BadRequestException(
        `Video exceeds maximum size of ${limits.maxVideoSizeBytes} bytes`,
      );
    }
    return {
      mediaType: MediaType.VIDEO,
      mimeType: detectedMime,
      extension: VIDEO_MIMES[detectedMime],
    };
  }

  throw new BadRequestException('Unsupported media type');
}

export function validateAllowedMimeType(mimeType: string): ValidatedMediaFile {
  const normalized = mimeType.trim().toLowerCase();
  if (normalized in IMAGE_MIMES) {
    return {
      mediaType: MediaType.IMAGE,
      mimeType: normalized,
      extension: IMAGE_MIMES[normalized],
    };
  }
  if (normalized in VIDEO_MIMES) {
    return {
      mediaType: MediaType.VIDEO,
      mimeType: normalized,
      extension: VIDEO_MIMES[normalized],
    };
  }
  throw new BadRequestException(`Unsupported MIME type: ${mimeType}`);
}

export function detectMimeFromMagicBytes(buffer: Buffer): string | null {
  if (buffer.length >= 3 && buffer[0] === 0xff && buffer[1] === 0xd8 && buffer[2] === 0xff) {
    return 'image/jpeg';
  }
  if (
    buffer.length >= 8 &&
    buffer[0] === 0x89 &&
    buffer[1] === 0x50 &&
    buffer[2] === 0x4e &&
    buffer[3] === 0x47
  ) {
    return 'image/png';
  }
  if (
    buffer.length >= 12 &&
    buffer.subarray(0, 4).toString('ascii') === 'RIFF' &&
    buffer.subarray(8, 12).toString('ascii') === 'WEBP'
  ) {
    return 'image/webp';
  }
  if (
    buffer.length >= 6 &&
    (buffer.subarray(0, 6).toString('ascii') === 'GIF87a' ||
      buffer.subarray(0, 6).toString('ascii') === 'GIF89a')
  ) {
    return 'image/gif';
  }
  if (
    buffer.length >= 12 &&
    buffer.subarray(4, 8).toString('ascii') === 'ftyp'
  ) {
    const brand = buffer.subarray(8, 12).toString('ascii');
    if (brand === 'qt  ') {
      return 'video/quicktime';
    }
    return 'video/mp4';
  }
  if (
    buffer.length >= 4 &&
    buffer[0] === 0x1a &&
    buffer[1] === 0x45 &&
    buffer[2] === 0xdf &&
    buffer[3] === 0xa3
  ) {
    return 'video/webm';
  }

  return null;
}

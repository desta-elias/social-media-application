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

export type ChatValidatedMediaType = 'IMAGE' | 'VIDEO' | 'FILE';

export interface ValidatedChatAttachment {
  mediaType: ChatValidatedMediaType;
  mimeType: string;
  extension: string;
}

const OOXML_MIMES: Record<string, string> = {
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document':
    'docx',
  'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet': 'xlsx',
  'application/vnd.openxmlformats-officedocument.presentationml.presentation':
    'pptx',
  'application/zip': 'zip',
  'application/x-zip-compressed': 'zip',
};

const TEXT_FILE_MIMES: Record<string, string> = {
  'text/plain': 'txt',
  'text/csv': 'csv',
  'application/json': 'json',
};

const AUDIO_FILE_MIMES: Record<string, string> = {
  'audio/mpeg': 'mp3',
  'audio/mp3': 'mp3',
  'audio/wav': 'wav',
  'audio/x-wav': 'wav',
  'audio/ogg': 'ogg',
  'audio/mp4': 'm4a',
};

export function validateChatAttachmentBuffer(
  buffer: Buffer,
  declaredMimeType: string,
  originalName: string,
  limits: {
    maxImageSizeBytes: number;
    maxVideoSizeBytes: number;
    maxDocumentSizeBytes: number;
  },
): ValidatedChatAttachment {
  if (!buffer || buffer.length === 0) {
    throw new BadRequestException('Uploaded file is empty');
  }

  const normalizedMime = declaredMimeType.trim().toLowerCase();

  // Block dangerous SVG / HTML / script MIME types upfront
  if (
    normalizedMime === 'image/svg+xml' ||
    normalizedMime === 'text/html' ||
    normalizedMime === 'application/javascript' ||
    normalizedMime === 'text/javascript' ||
    normalizedMime === 'application/x-msdownload' ||
    normalizedMime === 'application/x-executable'
  ) {
    throw new BadRequestException('Unsupported or unsafe file type');
  }

  // First try image/video magic byte detection
  const imageOrVideoMime = detectMimeFromMagicBytes(buffer);
  if (imageOrVideoMime) {
    const validated = validateMediaBuffer(buffer, declaredMimeType, {
      maxImageSizeBytes: limits.maxImageSizeBytes,
      maxVideoSizeBytes: limits.maxVideoSizeBytes,
    });
    return {
      mediaType: validated.mediaType === MediaType.IMAGE ? 'IMAGE' : 'VIDEO',
      mimeType: validated.mimeType,
      extension: validated.extension,
    };
  }

  if (buffer.length > limits.maxDocumentSizeBytes) {
    throw new BadRequestException(
      `File exceeds maximum size of ${limits.maxDocumentSizeBytes} bytes`,
    );
  }

  // Reject executable binaries (PE/MZ, ELF, Mach-O, shell shebang)
  if (isDangerousBinaryHeader(buffer)) {
    throw new BadRequestException('Executable files are not permitted');
  }

  // PDF magic bytes: %PDF-
  if (
    buffer.length >= 5 &&
    buffer.subarray(0, 5).toString('ascii') === '%PDF-'
  ) {
    if (
      normalizedMime &&
      normalizedMime !== 'application/octet-stream' &&
      normalizedMime !== 'application/pdf'
    ) {
      throw new BadRequestException(
        'File contents do not match declared MIME type',
      );
    }
    return {
      mediaType: 'FILE',
      mimeType: 'application/pdf',
      extension: 'pdf',
    };
  }

  // ZIP / OOXML magic bytes: PK\x03\x04
  if (
    buffer.length >= 4 &&
    buffer[0] === 0x50 &&
    buffer[1] === 0x4b &&
    buffer[2] === 0x03 &&
    buffer[3] === 0x04
  ) {
    const ext = OOXML_MIMES[normalizedMime] ?? inferOoxmlExtension(originalName);
    const mime =
      normalizedMime in OOXML_MIMES ? normalizedMime : 'application/zip';
    return {
      mediaType: 'FILE',
      mimeType: mime,
      extension: ext,
    };
  }

  // Audio signatures
  const audioMime = detectAudioMimeFromMagicBytes(buffer);
  if (audioMime) {
    const ext = AUDIO_FILE_MIMES[audioMime] ?? 'bin';
    return {
      mediaType: 'FILE',
      mimeType: audioMime,
      extension: ext,
    };
  }

  // Plain UTF-8 text / CSV / JSON (only when explicitly declared or matching extension)
  if (normalizedMime in TEXT_FILE_MIMES) {
    if (buffer.includes(0)) {
      throw new BadRequestException(
        'Binary contents are not valid for text files',
      );
    }
    const textPreview = buffer.subarray(0, 1024).toString('utf8').toLowerCase();
    if (
      textPreview.includes('<html') ||
      textPreview.includes('<!doctype html') ||
      textPreview.includes('<script') ||
      textPreview.includes('<svg')
    ) {
      throw new BadRequestException('HTML/SVG payloads are not allowed');
    }
    if (normalizedMime === 'application/json') {
      try {
        JSON.parse(buffer.toString('utf8'));
      } catch {
        throw new BadRequestException('Invalid JSON file payload');
      }
    }
    return {
      mediaType: 'FILE',
      mimeType: normalizedMime,
      extension: TEXT_FILE_MIMES[normalizedMime],
    };
  }

  throw new BadRequestException('Unsupported or unrecognized file format');
}

function inferOoxmlExtension(originalName: string): string {
  const lower = originalName.toLowerCase();
  if (lower.endsWith('.docx')) return 'docx';
  if (lower.endsWith('.xlsx')) return 'xlsx';
  if (lower.endsWith('.pptx')) return 'pptx';
  return 'zip';
}

function isDangerousBinaryHeader(buffer: Buffer): boolean {
  if (buffer.length >= 2 && buffer[0] === 0x4d && buffer[1] === 0x5a) {
    return true; // MZ (Windows PE)
  }
  if (
    buffer.length >= 4 &&
    buffer[0] === 0x7f &&
    buffer[1] === 0x45 &&
    buffer[2] === 0x4c &&
    buffer[3] === 0x46
  ) {
    return true; // ELF
  }
  if (
    buffer.length >= 4 &&
    ((buffer[0] === 0xfe && buffer[1] === 0xed && buffer[2] === 0xfa) ||
      (buffer[0] === 0xcf && buffer[1] === 0xfa && buffer[2] === 0xed))
  ) {
    return true; // Mach-O
  }
  if (buffer.length >= 2 && buffer[0] === 0x23 && buffer[1] === 0x21) {
    return true; // #! shebang script
  }
  return false;
}

function detectAudioMimeFromMagicBytes(buffer: Buffer): string | null {
  if (
    buffer.length >= 3 &&
    buffer.subarray(0, 3).toString('ascii') === 'ID3'
  ) {
    return 'audio/mpeg';
  }
  if (buffer.length >= 2 && buffer[0] === 0xff && (buffer[1] & 0xe0) === 0xe0) {
    return 'audio/mpeg';
  }
  if (
    buffer.length >= 4 &&
    buffer.subarray(0, 4).toString('ascii') === 'OggS'
  ) {
    return 'audio/ogg';
  }
  if (
    buffer.length >= 12 &&
    buffer.subarray(0, 4).toString('ascii') === 'RIFF' &&
    buffer.subarray(8, 12).toString('ascii') === 'WAVE'
  ) {
    return 'audio/wav';
  }
  return null;
}

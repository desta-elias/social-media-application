import type { MediaType } from '../entities/post-media.entity.js';

export const MEDIA_STORAGE_PROVIDER = Symbol('MEDIA_STORAGE_PROVIDER');

export interface UploadObjectInput {
  key: string;
  buffer: Buffer;
  mimeType: string;
  mediaType: MediaType;
}

export interface UploadObjectResult {
  url: string;
  thumbnailUrl?: string | null;
  storageKey: string;
}

export interface SignedUploadResult {
  uploadUrl: string;
  storageKey: string;
  publicUrl: string;
  expiresInSeconds: number;
}

export interface MediaStorageProvider {
  upload(input: UploadObjectInput): Promise<UploadObjectResult>;
  delete(storageKey: string, mediaType?: MediaType): Promise<void>;
  createSignedUploadUrl?(
    key: string,
    mimeType: string,
  ): Promise<SignedUploadResult>;
}

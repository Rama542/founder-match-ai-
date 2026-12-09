import crypto from 'node:crypto';
import fs from 'node:fs/promises';
import path from 'node:path';
import { env } from '../config/env';
import { Errors } from '../utilities/http';

/**
 * Local-disk storage adapter. Public files are served statically from /media/public.
 * Private files are only reachable through short-lived HMAC-signed URLs that the API
 * issues after an authorization check. Swap this module for Cloudinary/S3 in production.
 */
const root = path.resolve(env.STORAGE_DIR);

export const ALLOWED: Record<string, { ext: string; maxBytes: number }> = {
  'image/jpeg': { ext: 'jpg', maxBytes: 8 * 1024 * 1024 },
  'image/png': { ext: 'png', maxBytes: 8 * 1024 * 1024 },
  'image/webp': { ext: 'webp', maxBytes: 8 * 1024 * 1024 },
  'image/gif': { ext: 'gif', maxBytes: 8 * 1024 * 1024 },
  'application/pdf': { ext: 'pdf', maxBytes: 25 * 1024 * 1024 },
};

/** Detects the real file type from magic bytes — the client-declared MIME type is ignored. */
export function sniffMime(buf: Buffer): string | null {
  if (buf.length < 12) return null;
  if (buf[0] === 0xff && buf[1] === 0xd8 && buf[2] === 0xff) return 'image/jpeg';
  if (buf.subarray(0, 8).equals(Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]))) return 'image/png';
  if (buf.subarray(0, 4).toString('ascii') === 'RIFF' && buf.subarray(8, 12).toString('ascii') === 'WEBP') return 'image/webp';
  if (buf.subarray(0, 6).toString('ascii') === 'GIF87a' || buf.subarray(0, 6).toString('ascii') === 'GIF89a') return 'image/gif';
  if (buf.subarray(0, 5).toString('ascii') === '%PDF-') return 'application/pdf';
  return null;
}

export async function saveFile(buf: Buffer, visibility: 'PUBLIC' | 'PRIVATE'): Promise<{ key: string; mime: string }> {
  const mime = sniffMime(buf);
  if (!mime || !ALLOWED[mime]) throw Errors.badRequest('Unsupported file type. Allowed: JPEG, PNG, WebP, GIF, PDF');
  if (buf.length > ALLOWED[mime].maxBytes) throw Errors.badRequest('File is too large');
  const dir = visibility === 'PUBLIC' ? 'public' : 'private';
  const key = `${dir}/${crypto.randomUUID()}.${ALLOWED[mime].ext}`;
  await fs.mkdir(path.join(root, dir), { recursive: true });
  await fs.writeFile(path.join(root, key), buf, { flag: 'wx' });
  return { key, mime };
}

export async function deleteFile(key: string) {
  await fs.rm(path.join(root, key), { force: true });
}

export function absolutePath(key: string): string {
  const p = path.resolve(root, key);
  if (!p.startsWith(root)) throw Errors.forbidden();
  return p;
}

export function publicUrl(key: string): string {
  return `${env.PUBLIC_BASE_URL}/media/${key}`;
}

function sign(key: string, exp: number) {
  return crypto.createHmac('sha256', env.FILE_SIGNING_SECRET).update(`${key}:${exp}`).digest('base64url');
}

/** Issues a signed URL valid for `ttlSeconds`. Call only after authorizing the requester. */
export function signedUrl(key: string, ttlSeconds = 600): string {
  const exp = Math.floor(Date.now() / 1000) + ttlSeconds;
  return `${env.PUBLIC_BASE_URL}/media/signed?k=${encodeURIComponent(key)}&e=${exp}&s=${sign(key, exp)}`;
}

export function verifySignature(key: string, exp: number, sig: string): boolean {
  if (!key || !exp || !sig || exp < Date.now() / 1000) return false;
  const expected = Buffer.from(sign(key, exp));
  const got = Buffer.from(sig);
  return expected.length === got.length && crypto.timingSafeEqual(expected, got);
}

export function urlFor(upload: { storageKey: string; visibility: string }): string {
  return upload.visibility === 'PUBLIC' ? publicUrl(upload.storageKey) : signedUrl(upload.storageKey);
}

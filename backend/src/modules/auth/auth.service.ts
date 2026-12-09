import crypto from 'node:crypto';
import bcrypt from 'bcryptjs';
import type { Request, Response } from 'express';
import type { Role, User } from '@prisma/client';
import { env } from '../../config/env';
import { prisma } from '../../services/prisma';
import { randomCode, randomToken, sha256, signAccessToken } from '../../services/tokens';
import { AppError } from '../../utilities/http';

export const REFRESH_COOKIE = 'fm_rt';
const BCRYPT_COST = env.isTest ? 4 : 12;
const MAX_FAILED = 5;
const LOCK_MINUTES = 15;

export const hashPassword = (pw: string) => bcrypt.hash(pw, BCRYPT_COST);
export const verifyPassword = (pw: string, hash: string) => bcrypt.compare(pw, hash);

// Used to equalise timing when the account does not exist (enumeration protection).
const DUMMY_HASH = bcrypt.hashSync('timing-equaliser-password', 4);

export function isWebClient(req: Request) {
  return req.headers['x-fm-client'] === 'web';
}

export async function createSession(user: Pick<User, 'id' | 'role'>, req: Request, familyId?: string) {
  const refreshToken = randomToken();
  const session = await prisma.userSession.create({
    data: {
      userId: user.id,
      refreshTokenHash: sha256(refreshToken),
      familyId: familyId ?? crypto.randomUUID(),
      userAgent: req.headers['user-agent']?.slice(0, 255),
      ipAddress: req.ip,
      platform: (req.headers['x-fm-platform'] as string | undefined)?.slice(0, 32) ?? (isWebClient(req) ? 'web' : 'mobile'),
      expiresAt: new Date(Date.now() + env.REFRESH_TTL_DAYS * 86400_000),
    },
  });
  const accessToken = signAccessToken({ sub: user.id, role: user.role, sid: session.id });
  return { accessToken, refreshToken, expiresIn: env.JWT_ACCESS_TTL_SECONDS, sessionId: session.id };
}

/**
 * Web clients receive the refresh token in an HttpOnly cookie (never readable by JS);
 * mobile clients receive it in the body and keep it in flutter_secure_storage.
 */
export function deliverTokens(req: Request, res: Response, tokens: { accessToken: string; refreshToken: string; expiresIn: number }) {
  if (isWebClient(req)) {
    res.cookie(REFRESH_COOKIE, tokens.refreshToken, {
      httpOnly: true,
      secure: env.COOKIE_SECURE || env.isProd,
      sameSite: 'lax',
      path: '/api/v1/auth',
      maxAge: env.REFRESH_TTL_DAYS * 86400_000,
    });
    return { accessToken: tokens.accessToken, expiresIn: tokens.expiresIn };
  }
  return tokens;
}

export function clearRefreshCookie(res: Response) {
  res.clearCookie(REFRESH_COOKIE, { path: '/api/v1/auth' });
}

/**
 * Refresh-token rotation with reuse detection: each refresh token works once.
 * Presenting an already-rotated token revokes the whole session family.
 */
export async function rotateRefreshToken(refreshToken: string, req: Request) {
  const session = await prisma.userSession.findUnique({
    where: { refreshTokenHash: sha256(refreshToken) },
    include: { user: true },
  });
  if (!session) throw new AppError(401, 'REFRESH_INVALID', 'Session expired. Please sign in again.');
  if (session.rotatedAt || session.revokedAt) {
    if (session.rotatedAt) {
      await prisma.userSession.updateMany({ where: { familyId: session.familyId, revokedAt: null }, data: { revokedAt: new Date() } });
    }
    throw new AppError(401, 'REFRESH_REUSED', 'Session expired. Please sign in again.');
  }
  if (session.expiresAt < new Date() || session.user.status !== 'ACTIVE') {
    throw new AppError(401, 'REFRESH_INVALID', 'Session expired. Please sign in again.');
  }
  const claimed = await prisma.userSession.updateMany({
    where: { id: session.id, rotatedAt: null },
    data: { rotatedAt: new Date(), revokedAt: new Date() },
  });
  if (claimed.count === 0) throw new AppError(401, 'REFRESH_REUSED', 'Session expired. Please sign in again.');
  const tokens = await createSession(session.user, req, session.familyId);
  return { tokens, user: session.user };
}

export async function checkLogin(email: string, password: string) {
  const user = await prisma.user.findUnique({ where: { email: email.toLowerCase() } });
  const invalid = new AppError(401, 'INVALID_CREDENTIALS', 'Invalid email or password');
  if (!user || !user.passwordHash || user.status === 'DELETED') {
    await bcrypt.compare(password, DUMMY_HASH);
    throw invalid;
  }
  if (user.lockedUntil && user.lockedUntil > new Date()) {
    throw new AppError(429, 'ACCOUNT_LOCKED', 'Too many failed attempts. Try again in a few minutes or reset your password.');
  }
  if (!(await verifyPassword(password, user.passwordHash))) {
    const failed = user.failedLoginCount + 1;
    await prisma.user.update({
      where: { id: user.id },
      data: {
        failedLoginCount: failed >= MAX_FAILED ? 0 : failed,
        lockedUntil: failed >= MAX_FAILED ? new Date(Date.now() + LOCK_MINUTES * 60_000) : null,
      },
    });
    throw invalid;
  }
  if (user.status === 'SUSPENDED') throw new AppError(403, 'ACCOUNT_SUSPENDED', 'This account has been suspended');
  await prisma.user.update({ where: { id: user.id }, data: { failedLoginCount: 0, lockedUntil: null, lastActiveAt: new Date() } });
  return user;
}

/** Creates an email verification: a link token and a 6-digit code (both hashed, 30 min expiry). */
export async function issueEmailVerification(userId: string) {
  const token = randomToken(32);
  const code = randomCode(6);
  await prisma.emailVerification.updateMany({ where: { userId, usedAt: null }, data: { usedAt: new Date() } });
  await prisma.emailVerification.create({
    data: { userId, tokenHash: sha256(token), codeHash: sha256(`${userId}:${code}`), expiresAt: new Date(Date.now() + 30 * 60_000) },
  });
  return { token, code };
}

export function meDto(u: User & { founderProfile?: any; investorProfile?: any }) {
  return {
    id: u.id,
    email: u.email,
    fullName: u.fullName,
    role: u.role as Role | null,
    emailVerified: Boolean(u.emailVerifiedAt),
    avatarUrl: u.avatarUrl,
    coverUrl: u.coverUrl,
    headline: u.headline,
    bio: u.bio,
    location: u.location,
    linkedinUrl: u.linkedinUrl,
    website: u.website,
    profileCompleted: u.profileCompleted,
    privacy: {
      discoverable: u.discoverable,
      showOnlineStatus: u.showOnlineStatus,
      showReadReceipts: u.showReadReceipts,
      aiProcessingConsent: u.aiProcessingConsent,
    },
    hasPassword: Boolean(u.passwordHash),
    isDemo: u.isDemo,
    createdAt: u.createdAt,
  };
}

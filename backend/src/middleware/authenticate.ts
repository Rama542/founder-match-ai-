import type { NextFunction, Request, Response } from 'express';
import type { Role } from '@prisma/client';
import { prisma } from '../services/prisma';
import { verifyAccessToken } from '../services/tokens';
import { AppError, Errors } from '../utilities/http';

export interface AuthUser {
  id: string;
  role: Role | null;
  sessionId: string;
}

declare global {
  // eslint-disable-next-line @typescript-eslint/no-namespace
  namespace Express {
    interface Request {
      user?: AuthUser;
    }
  }
}

/**
 * Resolves an AuthUser from a bearer access token. The role is always read from
 * the database (never trusted from the client), and revoked sessions are rejected
 * immediately so logout takes effect before the access token expires.
 */
export async function resolveAccessToken(token: string): Promise<AuthUser> {
  let claims;
  try {
    claims = verifyAccessToken(token);
  } catch {
    throw new AppError(401, 'TOKEN_INVALID', 'Session expired or invalid');
  }
  const session = await prisma.userSession.findUnique({
    where: { id: claims.sid },
    select: { revokedAt: true, expiresAt: true, user: { select: { id: true, role: true, status: true } } },
  });
  if (!session || session.revokedAt || session.expiresAt < new Date() || session.user.id !== claims.sub) {
    throw new AppError(401, 'SESSION_REVOKED', 'Session is no longer valid');
  }
  if (session.user.status !== 'ACTIVE') throw new AppError(403, 'ACCOUNT_INACTIVE', 'Account is not active');
  return { id: session.user.id, role: session.user.role, sessionId: claims.sid };
}

export async function authenticate(req: Request, _res: Response, next: NextFunction) {
  try {
    const header = req.headers.authorization;
    if (!header?.startsWith('Bearer ')) throw Errors.unauthorized();
    req.user = await resolveAccessToken(header.slice(7));
    next();
  } catch (e) {
    next(e);
  }
}

export function requireRole(...roles: Role[]) {
  return (req: Request, _res: Response, next: NextFunction) => {
    if (!req.user) return next(Errors.unauthorized());
    if (!req.user.role || !roles.includes(req.user.role)) return next(Errors.forbidden());
    next();
  };
}

export function me(req: Request): AuthUser {
  if (!req.user) throw Errors.unauthorized();
  return req.user;
}

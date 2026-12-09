import { Router } from 'express';
import { z } from 'zod';
import { OAuth2Client } from 'google-auth-library';
import { env } from '../../config/env';
import { authenticate, me } from '../../middleware/authenticate';
import { authLimiter } from '../../middleware/rateLimit';
import { body, idParam } from '../../middleware/validate';
import { mailConfigured, sendMail } from '../../services/mailer';
import { prisma } from '../../services/prisma';
import { audit } from '../../services/safety';
import { randomToken, sha256 } from '../../services/tokens';
import { AppError, Errors, ah, ok } from '../../utilities/http';
import {
  REFRESH_COOKIE,
  checkLogin,
  clearRefreshCookie,
  createSession,
  deliverTokens,
  hashPassword,
  isWebClient,
  issueEmailVerification,
  meDto,
  rotateRefreshToken,
  verifyPassword,
} from './auth.service';

export const authRouter = Router();

const email = z.string().trim().toLowerCase().email('Enter a valid email address').max(191);
export const password = z
  .string()
  .min(8, 'Password must be at least 8 characters')
  .max(128)
  .regex(/[A-Za-z]/, 'Password must contain a letter')
  .regex(/[0-9]/, 'Password must contain a number');
const role = z.enum(['FOUNDER', 'INVESTOR', 'MENTOR']);

const devTokens = (t: object) => (env.DEV_EXPOSE_TOKENS && !mailConfigured && !env.isProd ? { dev: t } : {});

async function sendVerification(userId: string, to: string) {
  const { token, code } = await issueEmailVerification(userId);
  await sendMail(
    to,
    'Verify your FounderMatch AI email',
    `Your verification code is ${code}. It expires in 30 minutes.\n\nOr open: ${env.APP_WEB_URL}/verify-email?token=${token}`,
  );
  return { token, code };
}

authRouter.post(
  '/register',
  authLimiter,
  ah(async (req, res) => {
    const input = body(
      req,
      z.object({
        fullName: z.string().trim().min(2, 'Enter your full name').max(120),
        email,
        password,
        role: role.optional(),
        acceptTerms: z.literal(true, { message: 'You must accept the Terms and Privacy Policy' }),
      }),
    );
    const exists = await prisma.user.findUnique({ where: { email: input.email }, select: { id: true } });
    if (exists) {
      // Rate-limited; message avoids confirming account details beyond what sign-in requires.
      throw Errors.conflict('Unable to register with this email. Try signing in or resetting your password.', 'EMAIL_UNAVAILABLE');
    }
    const user = await prisma.user.create({
      data: {
        fullName: input.fullName,
        email: input.email,
        passwordHash: await hashPassword(input.password),
        role: input.role,
        lastActiveAt: new Date(),
        notificationPrefs: { create: {} },
      },
    });
    const v = await sendVerification(user.id, user.email);
    await audit(user.id, 'auth.register', 'user', user.id, undefined, req.ip);
    const tokens = await createSession(user, req);
    return ok(res, { user: meDto(user), tokens: deliverTokens(req, res, tokens), ...devTokens({ verificationCode: v.code }) }, 'Account created', 201);
  }),
);

authRouter.post(
  '/login',
  authLimiter,
  ah(async (req, res) => {
    const input = body(req, z.object({ email, password: z.string().min(1).max(128) }));
    const user = await checkLogin(input.email, input.password);
    const tokens = await createSession(user, req);
    await audit(user.id, 'auth.login', 'user', user.id, undefined, req.ip);
    return ok(res, { user: meDto(user), tokens: deliverTokens(req, res, tokens) }, 'Signed in');
  }),
);

// ── External identity providers. Tokens are verified server-side; nothing is simulated. ──
async function linkExternal(provider: string, providerUserId: string, mail: string | undefined, emailVerified: boolean, name: string) {
  const link = await prisma.externalAuthAccount.findUnique({
    where: { provider_providerUserId: { provider, providerUserId } },
    include: { user: true },
  });
  if (link) return link.user;
  if (!mail) throw new AppError(400, 'EMAIL_REQUIRED', 'The provider did not return an email address');
  const existing = await prisma.user.findUnique({ where: { email: mail.toLowerCase() } });
  if (existing) {
    if (!emailVerified) throw new AppError(409, 'LINK_REQUIRES_VERIFIED_EMAIL', 'Sign in with your password to link this account');
    await prisma.externalAuthAccount.create({ data: { provider, providerUserId, email: mail, userId: existing.id } });
    return existing;
  }
  return prisma.user.create({
    data: {
      email: mail.toLowerCase(),
      fullName: name || mail.split('@')[0],
      emailVerifiedAt: emailVerified ? new Date() : null,
      externalAccounts: { create: { provider, providerUserId, email: mail } },
      notificationPrefs: { create: {} },
    },
  });
}

authRouter.post(
  '/google',
  authLimiter,
  ah(async (req, res) => {
    if (!env.googleClientIds.length) throw Errors.notConfigured('Google Sign-In');
    const { idToken } = body(req, z.object({ idToken: z.string().min(10) }));
    const client = new OAuth2Client();
    const ticket = await client.verifyIdToken({ idToken, audience: env.googleClientIds }).catch(() => {
      throw new AppError(401, 'PROVIDER_TOKEN_INVALID', 'Google sign-in could not be verified');
    });
    const p = ticket.getPayload();
    if (!p?.sub) throw new AppError(401, 'PROVIDER_TOKEN_INVALID', 'Google sign-in could not be verified');
    const user = await linkExternal('google', p.sub, p.email, Boolean(p.email_verified), p.name ?? '');
    if (user.status !== 'ACTIVE') throw new AppError(403, 'ACCOUNT_INACTIVE', 'Account is not active');
    const tokens = await createSession(user, req);
    return ok(res, { user: meDto(user), tokens: deliverTokens(req, res, tokens) }, 'Signed in with Google');
  }),
);

authRouter.post(
  '/apple',
  authLimiter,
  ah(async (req, res) => {
    if (!env.appleClientIds.length) throw Errors.notConfigured('Sign in with Apple');
    const { identityToken, fullName } = body(req, z.object({ identityToken: z.string().min(10), fullName: z.string().max(120).optional() }));
    // Verify against Apple's JWKS.
    const { createRemoteJWKSet, jwtVerify } = await import('jose' as any).catch(() => {
      throw Errors.notConfigured('Sign in with Apple (install the "jose" package)');
    });
    const jwks = createRemoteJWKSet(new URL('https://appleid.apple.com/auth/keys'));
    const { payload } = await jwtVerify(identityToken, jwks, { issuer: 'https://appleid.apple.com', audience: env.appleClientIds }).catch(() => {
      throw new AppError(401, 'PROVIDER_TOKEN_INVALID', 'Apple sign-in could not be verified');
    });
    const user = await linkExternal('apple', String(payload.sub), payload.email as string | undefined, payload.email_verified === true || payload.email_verified === 'true', fullName ?? '');
    const tokens = await createSession(user, req);
    return ok(res, { user: meDto(user), tokens: deliverTokens(req, res, tokens) }, 'Signed in with Apple');
  }),
);

authRouter.post('/phone/request-otp', authLimiter, () => {
  throw Errors.notConfigured('Phone OTP (an SMS provider such as Twilio or Firebase Phone Auth)');
});

authRouter.post(
  '/refresh',
  authLimiter,
  ah(async (req, res) => {
    let token: string | undefined;
    if (isWebClient(req)) {
      // Cookie-based refresh requires the custom X-FM-Client header, which forces a CORS
      // preflight restricted to allowed origins — this is the CSRF defence.
      token = req.cookies?.[REFRESH_COOKIE];
    } else {
      token = body(req, z.object({ refreshToken: z.string().min(20).max(200) })).refreshToken;
    }
    if (!token) throw new AppError(401, 'REFRESH_INVALID', 'Session expired. Please sign in again.');
    try {
      const { tokens, user } = await rotateRefreshToken(token, req);
      return ok(res, { user: meDto(user), tokens: deliverTokens(req, res, tokens) }, 'Session refreshed');
    } catch (e) {
      if (isWebClient(req)) clearRefreshCookie(res);
      throw e;
    }
  }),
);

authRouter.post(
  '/logout',
  authenticate,
  ah(async (req, res) => {
    await prisma.userSession.update({ where: { id: me(req).sessionId }, data: { revokedAt: new Date() } });
    clearRefreshCookie(res);
    return ok(res, null, 'Signed out');
  }),
);

authRouter.post(
  '/logout-all',
  authenticate,
  ah(async (req, res) => {
    const r = await prisma.userSession.updateMany({ where: { userId: me(req).id, revokedAt: null }, data: { revokedAt: new Date() } });
    clearRefreshCookie(res);
    await audit(me(req).id, 'auth.logout_all', 'user', me(req).id, { sessions: r.count }, req.ip);
    return ok(res, { revoked: r.count }, 'Signed out of all devices');
  }),
);

authRouter.post(
  '/verify-email',
  authLimiter,
  ah(async (req, res) => {
    const input = body(req, z.union([z.object({ token: z.string().min(10) }), z.object({ email, code: z.string().regex(/^\d{6}$/, 'Enter the 6-digit code') })]));
    let rec;
    if ('token' in input) {
      rec = await prisma.emailVerification.findUnique({ where: { tokenHash: sha256(input.token) } });
    } else {
      const user = await prisma.user.findUnique({ where: { email: input.email } });
      rec = user
        ? await prisma.emailVerification.findFirst({ where: { userId: user.id, codeHash: sha256(`${user.id}:${input.code}`) } })
        : null;
    }
    if (!rec || rec.usedAt || rec.expiresAt < new Date()) throw new AppError(400, 'CODE_INVALID', 'This code is invalid or has expired');
    await prisma.$transaction([
      prisma.emailVerification.update({ where: { id: rec.id }, data: { usedAt: new Date() } }),
      prisma.user.update({ where: { id: rec.userId }, data: { emailVerifiedAt: new Date() } }),
    ]);
    return ok(res, { verified: true }, 'Email verified');
  }),
);

authRouter.post(
  '/resend-verification',
  authLimiter,
  authenticate,
  ah(async (req, res) => {
    const user = await prisma.user.findUniqueOrThrow({ where: { id: me(req).id } });
    if (user.emailVerifiedAt) return ok(res, { alreadyVerified: true }, 'Email already verified');
    const v = await sendVerification(user.id, user.email);
    return ok(res, { sent: true, emailDelivery: mailConfigured ? 'smtp' : 'dev-log', ...devTokens({ verificationCode: v.code }) }, 'Verification code sent');
  }),
);

authRouter.post(
  '/forgot-password',
  authLimiter,
  ah(async (req, res) => {
    const input = body(req, z.object({ email }));
    const user = await prisma.user.findUnique({ where: { email: input.email } });
    let dev: object = {};
    if (user && user.status === 'ACTIVE') {
      const token = randomToken(32);
      await prisma.passwordResetToken.create({ data: { userId: user.id, tokenHash: sha256(token), expiresAt: new Date(Date.now() + 30 * 60_000) } });
      await sendMail(user.email, 'Reset your FounderMatch AI password', `Use this reset code: ${token}\n\nOr open ${env.APP_WEB_URL}/reset-password?token=${token}\nIt expires in 30 minutes.`);
      dev = devTokens({ resetToken: token });
    }
    // Same response whether or not the account exists (enumeration protection).
    return ok(res, { ...dev }, 'If an account exists for this email, reset instructions have been sent.');
  }),
);

authRouter.post(
  '/reset-password',
  authLimiter,
  ah(async (req, res) => {
    const input = body(req, z.object({ token: z.string().min(10).max(200), password }));
    const rec = await prisma.passwordResetToken.findUnique({ where: { tokenHash: sha256(input.token) } });
    if (!rec || rec.usedAt || rec.expiresAt < new Date()) throw new AppError(400, 'TOKEN_INVALID', 'This reset link is invalid or has expired');
    await prisma.$transaction([
      prisma.passwordResetToken.update({ where: { id: rec.id }, data: { usedAt: new Date() } }),
      prisma.user.update({ where: { id: rec.userId }, data: { passwordHash: await hashPassword(input.password), failedLoginCount: 0, lockedUntil: null } }),
      prisma.userSession.updateMany({ where: { userId: rec.userId, revokedAt: null }, data: { revokedAt: new Date() } }),
    ]);
    await audit(rec.userId, 'auth.password_reset', 'user', rec.userId, undefined, req.ip);
    return ok(res, null, 'Password updated. Please sign in.');
  }),
);

authRouter.post(
  '/change-password',
  authenticate,
  ah(async (req, res) => {
    const input = body(req, z.object({ currentPassword: z.string().max(128).optional(), newPassword: password }));
    const user = await prisma.user.findUniqueOrThrow({ where: { id: me(req).id } });
    if (user.passwordHash && !(input.currentPassword && (await verifyPassword(input.currentPassword, user.passwordHash)))) {
      throw new AppError(400, 'INVALID_CREDENTIALS', 'Current password is incorrect');
    }
    await prisma.$transaction([
      prisma.user.update({ where: { id: user.id }, data: { passwordHash: await hashPassword(input.newPassword) } }),
      prisma.userSession.updateMany({ where: { userId: user.id, revokedAt: null, id: { not: me(req).sessionId } }, data: { revokedAt: new Date() } }),
    ]);
    await audit(user.id, 'auth.password_change', 'user', user.id, undefined, req.ip);
    return ok(res, null, 'Password changed. Other devices were signed out.');
  }),
);

authRouter.get(
  '/sessions',
  authenticate,
  ah(async (req, res) => {
    const sessions = await prisma.userSession.findMany({
      where: { userId: me(req).id, revokedAt: null, expiresAt: { gt: new Date() } },
      orderBy: { lastUsedAt: 'desc' },
      select: { id: true, platform: true, userAgent: true, ipAddress: true, createdAt: true, lastUsedAt: true },
    });
    return ok(res, sessions.map((s) => ({ ...s, current: s.id === me(req).sessionId })));
  }),
);

authRouter.delete(
  '/sessions/:id',
  authenticate,
  ah(async (req, res) => {
    const r = await prisma.userSession.updateMany({ where: { id: idParam(req), userId: me(req).id, revokedAt: null }, data: { revokedAt: new Date() } });
    if (!r.count) throw Errors.notFound('Session');
    return ok(res, null, 'Session revoked');
  }),
);

authRouter.get(
  '/providers',
  ah(async (_req, res) =>
    ok(res, {
      emailPassword: true,
      google: env.googleClientIds.length > 0,
      apple: env.appleClientIds.length > 0,
      phoneOtp: false,
      emailDelivery: mailConfigured ? 'smtp' : 'dev-log',
    }),
  ),
);

authRouter.delete(
  '/account',
  authenticate,
  ah(async (req, res) => {
    const input = body(req, z.object({ password: z.string().max(128).optional(), confirm: z.literal('DELETE') }));
    const user = await prisma.user.findUniqueOrThrow({ where: { id: me(req).id } });
    if (user.passwordHash && !(input.password && (await verifyPassword(input.password, user.passwordHash)))) {
      throw new AppError(400, 'INVALID_CREDENTIALS', 'Password is incorrect');
    }
    await audit(user.id, 'account.delete', 'user', user.id, undefined, req.ip);
    // Hard delete cascades personal data (profiles, startups, messages, posts...). Audit rows are kept with actorId=null.
    await prisma.user.delete({ where: { id: user.id } });
    clearRefreshCookie(res);
    return ok(res, null, 'Your account and associated data were deleted');
  }),
);

import rateLimit, { ipKeyGenerator } from 'express-rate-limit';
import { env } from '../config/env';

// In-memory stores are fine for a single instance. For horizontal scaling plug in
// a Redis store (rate-limit-redis) using REDIS_URL — see docs/DEPLOYMENT.md.
const handler = (_req: unknown, res: any) =>
  res.status(429).json({ success: false, error: { code: 'RATE_LIMITED', message: 'Too many requests, please try again later' } });

const skip = () => env.isTest;

export const globalLimiter = rateLimit({ windowMs: 60_000, limit: 600, standardHeaders: 'draft-7', legacyHeaders: false, handler, skip });
export const authLimiter = rateLimit({ windowMs: 15 * 60_000, limit: 30, standardHeaders: 'draft-7', legacyHeaders: false, handler, skip });
export const aiLimiter = rateLimit({
  windowMs: 60 * 60_000,
  limit: 60,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  // Per user when authenticated; otherwise per IP (IPv6 addresses grouped by /56 subnet).
  keyGenerator: (req: any) => req.user?.id ?? ipKeyGenerator(req.ip ?? ''),
  handler,
  skip,
});
/** Founder interview answers: the interviewer runs locally (no paid provider), so allow several interviews an hour. */
export const interviewLimiter = rateLimit({
  windowMs: 60 * 60_000,
  limit: 200,
  standardHeaders: 'draft-7',
  legacyHeaders: false,
  keyGenerator: (req: any) => req.user?.id ?? ipKeyGenerator(req.ip ?? ''),
  handler,
  skip,
});

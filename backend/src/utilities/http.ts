import type { NextFunction, Request, RequestHandler, Response } from 'express';

export class AppError extends Error {
  constructor(
    public status: number,
    public code: string,
    message: string,
    public details?: unknown,
  ) {
    super(message);
  }
}

export const Errors = {
  badRequest: (msg = 'Invalid request', details?: unknown) => new AppError(400, 'VALIDATION_ERROR', msg, details),
  unauthorized: (msg = 'Authentication required') => new AppError(401, 'UNAUTHORIZED', msg),
  forbidden: (msg = 'You do not have permission to perform this action') => new AppError(403, 'FORBIDDEN', msg),
  notFound: (what = 'Resource') => new AppError(404, 'NOT_FOUND', `${what} not found`),
  conflict: (msg: string, code = 'CONFLICT') => new AppError(409, code, msg),
  tooMany: (msg = 'Too many requests, please try again later') => new AppError(429, 'RATE_LIMITED', msg),
  notConfigured: (what: string) =>
    new AppError(503, 'NOT_CONFIGURED', `${what} is not configured on this server`),
  unavailable: (msg: string) => new AppError(503, 'SERVICE_UNAVAILABLE', msg),
};

export function ok<T>(res: Response, data: T, message = 'Operation completed successfully', status = 200) {
  return res.status(status).json({ success: true, data, message });
}

export function okPage<T>(res: Response, items: T[], nextCursor: string | null, extra: Record<string, unknown> = {}) {
  return res.json({ success: true, data: { items, nextCursor, ...extra }, message: 'OK' });
}

/** Wraps async handlers so rejected promises reach the error middleware. */
export const ah =
  (fn: (req: Request, res: Response, next: NextFunction) => Promise<unknown>): RequestHandler =>
  (req, res, next) => {
    fn(req, res, next).catch(next);
  };

/** Cursor pagination helper: fetch limit+1, return slice and next cursor. */
export function paginate<T extends { id: string }>(rows: T[], limit: number) {
  const hasMore = rows.length > limit;
  const items = hasMore ? rows.slice(0, limit) : rows;
  return { items, nextCursor: hasMore ? items[items.length - 1].id : null };
}

export const num = (d: unknown): number | null => (d === null || d === undefined ? null : Number(d));

import type { Request } from 'express';
import { z, type ZodType } from 'zod';
import { Errors } from '../utilities/http';

function parse<T>(schema: ZodType<T>, data: unknown): T {
  const r = schema.safeParse(data);
  if (!r.success) {
    throw Errors.badRequest(
      r.error.issues[0]?.message ? `${r.error.issues[0].path.join('.') || 'input'}: ${r.error.issues[0].message}` : 'Invalid request',
      r.error.issues.map((i) => ({ path: i.path.join('.'), message: i.message })),
    );
  }
  return r.data;
}

export const body = <T>(req: Request, schema: ZodType<T>) => parse(schema, req.body ?? {});
export const query = <T>(req: Request, schema: ZodType<T>) => parse(schema, req.query ?? {});

export const pageQuery = z.object({
  cursor: z.string().max(64).optional(),
  limit: z.coerce.number().int().min(1).max(50).default(20),
});

export const idParam = (req: Request, name = 'id'): string => {
  const v = req.params[name];
  if (typeof v !== 'string' || v.length < 1 || v.length > 64) throw Errors.badRequest(`Invalid ${name}`);
  return v;
};

import 'dotenv/config';
import { z } from 'zod';

const bool = z
  .string()
  .optional()
  .transform((v) => v === 'true' || v === '1');

const schema = z.object({
  NODE_ENV: z.enum(['development', 'test', 'production']).default('development'),
  PORT: z.coerce.number().default(3000),
  DATABASE_URL: z.string().min(1, 'DATABASE_URL is required'),
  JWT_ACCESS_SECRET: z.string().min(32, 'JWT_ACCESS_SECRET must be at least 32 chars'),
  JWT_ACCESS_TTL_SECONDS: z.coerce.number().default(900),
  REFRESH_TTL_DAYS: z.coerce.number().default(30),
  FILE_SIGNING_SECRET: z.string().min(32, 'FILE_SIGNING_SECRET must be at least 32 chars'),
  CORS_ORIGINS: z.string().default('http://localhost:5000,http://localhost:8080'),
  PUBLIC_BASE_URL: z.string().default('http://localhost:3000'),
  APP_WEB_URL: z.string().default('http://localhost:5000'),
  STORAGE_DIR: z.string().default('storage'),
  AI_SERVICE_URL: z.string().default('http://localhost:8000'),
  AI_SERVICE_TOKEN: z.string().min(16, 'AI_SERVICE_TOKEN must be at least 16 chars'),
  AI_TIMEOUT_MS: z.coerce.number().default(30000),
  GOOGLE_CLIENT_IDS: z.string().optional(),
  APPLE_CLIENT_IDS: z.string().optional(),
  SMTP_URL: z.string().optional(),
  MAIL_FROM: z.string().default('FounderMatch AI <no-reply@foundermatch.local>'),
  FIREBASE_SERVICE_ACCOUNT_PATH: z.string().optional(),
  COOKIE_SECURE: bool,
  LOG_LEVEL: z.string().default('info'),
  /** Development helper: include verification / reset tokens in API responses when no SMTP is configured. */
  DEV_EXPOSE_TOKENS: bool,
});

const parsed = schema.safeParse(process.env);
if (!parsed.success) {
  // eslint-disable-next-line no-console
  console.error('Invalid environment configuration:\n', z.prettifyError(parsed.error));
  process.exit(1);
}

export const env = {
  ...parsed.data,
  corsOrigins: parsed.data.CORS_ORIGINS.split(',').map((s) => s.trim()).filter(Boolean),
  googleClientIds: (parsed.data.GOOGLE_CLIENT_IDS ?? '').split(',').map((s) => s.trim()).filter(Boolean),
  appleClientIds: (parsed.data.APPLE_CLIENT_IDS ?? '').split(',').map((s) => s.trim()).filter(Boolean),
  isProd: parsed.data.NODE_ENV === 'production',
  isTest: parsed.data.NODE_ENV === 'test',
};

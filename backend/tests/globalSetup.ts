import { execSync } from 'node:child_process';
import 'dotenv/config';

/**
 * Applies migrations to the dedicated test database once per run (creates it if missing).
 * Tests use unique emails per run, so no destructive reset is required.
 */
export default function setup() {
  const url = process.env.DATABASE_URL_TEST ?? (process.env.DATABASE_URL ?? '').replace(/\/[^/?]+(\?|$)/, '/foundermatch_test$1');
  if (!url.includes('test')) throw new Error(`Refusing to use a non-test database: ${url}`);
  execSync('npx prisma migrate deploy', { stdio: 'inherit', env: { ...process.env, DATABASE_URL: url } });
}

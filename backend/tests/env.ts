// Runs before every test file: point the app at the dedicated test database.
import 'dotenv/config';

process.env.NODE_ENV = 'test';
process.env.DATABASE_URL = process.env.DATABASE_URL_TEST ?? (process.env.DATABASE_URL ?? '').replace(/\/[^/?]+(\?|$)/, '/foundermatch_test$1');
process.env.AI_SERVICE_URL = 'http://127.0.0.1:9'; // unreachable by default; tests stub it explicitly when needed
process.env.DEV_EXPOSE_TOKENS = 'true';
process.env.SMTP_URL = '';
process.env.STORAGE_DIR = 'storage-test';

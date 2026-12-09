import http from 'node:http';
import { env } from './config/env';
import { createApp } from './app';
import { attachSockets } from './sockets';
import { startMeetingReminders } from './modules/meetings/meetings.routes';
import { prisma } from './services/prisma';
import { logger } from './utilities/logger';

import { INDUSTRIES } from './modules/profiles/profile.service';

const app = createApp();
const server = http.createServer(app);
attachSockets(server);
const reminders = startMeetingReminders();

/** Industries are reference data required by every environment (idempotent upsert). */
async function ensureReferenceData() {
  for (const [slug, name] of INDUSTRIES) {
    await prisma.industry.upsert({ where: { slug }, create: { slug, name }, update: {} });
  }
}

ensureReferenceData()
  .catch((err) => logger.error({ err }, 'Failed to ensure reference data (is the database migrated?)'))
  .finally(() => {
    server.listen(env.PORT, '0.0.0.0', () => {
      logger.info(`FounderMatch API listening on :${env.PORT} (${env.NODE_ENV})`);
    });
  });

const shutdown = async () => {
  clearInterval(reminders);
  server.close();
  await prisma.$disconnect();
  process.exit(0);
};
process.on('SIGINT', shutdown);
process.on('SIGTERM', shutdown);

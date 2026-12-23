import path from 'node:path';
import fs from 'node:fs';
import cookieParser from 'cookie-parser';
import cors from 'cors';
import express, { Router } from 'express';
import helmet from 'helmet';
import pinoHttp from 'pino-http';
import swaggerUi from 'swagger-ui-express';
import { env } from './config/env';
import { errorHandler, notFoundHandler } from './middleware/errorHandler';
import { globalLimiter } from './middleware/rateLimit';
import { aiHealthy } from './services/aiClient';
import { prisma } from './services/prisma';
import { absolutePath, verifySignature } from './services/storage';
import { logger } from './utilities/logger';
import { adminRouter } from './modules/admin/admin.routes';
import { aiRouter } from './modules/assessments/assessments.routes';
import { authRouter } from './modules/auth/auth.routes';
import { commentsRouter, followsRouter, postsRouter } from './modules/community/community.routes';
import { discoveryRouter } from './modules/discovery/discovery.routes';
import { connectionsRouter, matchesRouter, shortlistsRouter } from './modules/matches/matches.routes';
import { meetingsRouter } from './modules/meetings/meetings.routes';
import { conversationsRouter } from './modules/messaging/messaging.routes';
import { notificationsRouter } from './modules/notifications/notifications.routes';
import { comparisonRouter, pipelineRouter } from './modules/pipeline/pipeline.routes';
import { industriesRouter, profilesRouter } from './modules/profiles/profiles.routes';
import { blocksRouter, reportsRouter, verificationRouter } from './modules/safety/safety.routes';
import { searchRouter } from './modules/search/search.routes';
import { startupsRouter } from './modules/startups/startups.routes';
import { swipesRouter } from './modules/swipes/swipes.routes';
import { uploadsRouter } from './modules/uploads/uploads.routes';
import { exportRouter } from './modules/users/export.routes';
import { interviewsRouter } from './modules/interviews/interviews.routes';

export function createApp() {
  const app = express();
  app.set('trust proxy', 1);
  app.disable('x-powered-by');
  app.use(helmet({ crossOriginResourcePolicy: { policy: 'cross-origin' } }));
  app.use(
    cors({
      origin: (origin, cb) => {
        // Native mobile apps send no Origin header. Browsers must be on the allowlist.
        if (!origin || env.corsOrigins.includes(origin) || (!env.isProd && /^http:\/\/(localhost|127\.0\.0\.1)(:\d+)?$/.test(origin))) return cb(null, true);
        cb(null, false);
      },
      credentials: true,
      allowedHeaders: ['Content-Type', 'Authorization', 'X-FM-Client', 'X-FM-Platform'],
    }),
  );
  if (!env.isTest) app.use(pinoHttp({ logger, autoLogging: { ignore: (req) => req.url === '/health' } }));
  app.use(express.json({ limit: '1mb' }));
  app.use(cookieParser());

  // ── Media ──
  app.use('/media/public', express.static(path.join(path.resolve(env.STORAGE_DIR), 'public'), { maxAge: '7d', fallthrough: false, index: false }));
  app.get('/media/signed', (req, res) => {
    const key = String(req.query.k ?? '');
    if (!key.startsWith('private/') || !verifySignature(key, Number(req.query.e), String(req.query.s ?? ''))) {
      return res.status(403).json({ success: false, error: { code: 'FORBIDDEN', message: 'Link expired or invalid' } });
    }
    const p = absolutePath(key);
    if (!fs.existsSync(p)) return res.status(404).end();
    res.setHeader('cache-control', 'private, max-age=300');
    res.setHeader('x-content-type-options', 'nosniff');
    return res.sendFile(p);
  });

  // ── Health ──
  const health = async (_req: express.Request, res: express.Response) => {
    let db = false;
    try {
      await prisma.$queryRaw`SELECT 1`;
      db = true;
    } catch {
      db = false;
    }
    const ai = await aiHealthy();
    res.status(db ? 200 : 503).json({ success: db, data: { status: db ? 'ok' : 'degraded', database: db, aiService: ai, time: new Date().toISOString() } });
  };
  app.get('/health', health);

  // ── API v1 ──
  const v1 = Router();
  v1.use(globalLimiter);
  v1.get('/health', health);
  v1.use('/auth', authRouter);
  v1.use('/profiles', profilesRouter);
  v1.use('/industries', industriesRouter);
  v1.use('/startups', startupsRouter);
  v1.use('/uploads', uploadsRouter);
  v1.use('/discovery', discoveryRouter);
  v1.use('/swipes', swipesRouter);
  v1.use('/matches', matchesRouter);
  v1.use('/shortlists', shortlistsRouter);
  v1.use('/connections', connectionsRouter);
  v1.use('/conversations', conversationsRouter);
  v1.use('/posts', postsRouter);
  v1.use('/comments', commentsRouter);
  v1.use('/users', followsRouter);
  v1.use('/meetings', meetingsRouter);
  v1.use('/notifications', notificationsRouter);
  v1.use('/pipeline', pipelineRouter);
  v1.use('/comparison', comparisonRouter);
  v1.use('/search', searchRouter);
  v1.use('/blocks', blocksRouter);
  v1.use('/reports', reportsRouter);
  v1.use('/verification', verificationRouter);
  v1.use('/ai', aiRouter);
  v1.use('/interviews', interviewsRouter);
  v1.use('/admin', adminRouter);
  v1.use('/me/export', exportRouter);
  app.use('/api/v1', v1);

  const specPath = path.resolve(__dirname, '..', 'openapi.json');
  if (fs.existsSync(specPath)) {
    const spec = JSON.parse(fs.readFileSync(specPath, 'utf8'));
    app.use('/docs', swaggerUi.serve, swaggerUi.setup(spec));
    app.get('/openapi.json', (_req, res) => res.json(spec));
  }

  app.use(notFoundHandler);
  app.use(errorHandler);
  return app;
}

import fs from 'node:fs';
import type { Prisma } from '@prisma/client';
import { env } from '../config/env';
import { logger } from '../utilities/logger';
import { emitToUser } from '../sockets/io';
import { prisma } from './prisma';

export type NotificationType =
  | 'MATCH'
  | 'CONNECTION_REQUEST'
  | 'MESSAGE'
  | 'ASSESSMENT_COMPLETE'
  | 'MEETING_REQUEST'
  | 'MEETING_UPDATE'
  | 'MEETING_REMINDER'
  | 'POST_LIKE'
  | 'POST_COMMENT'
  | 'NEW_FOLLOWER'
  | 'VERIFICATION_UPDATE';

const prefKey: Partial<Record<NotificationType, 'matches' | 'messages' | 'meetings' | 'community' | 'assessments'>> = {
  MATCH: 'matches',
  CONNECTION_REQUEST: 'matches',
  MESSAGE: 'messages',
  MEETING_REQUEST: 'meetings',
  MEETING_UPDATE: 'meetings',
  MEETING_REMINDER: 'meetings',
  POST_LIKE: 'community',
  POST_COMMENT: 'community',
  NEW_FOLLOWER: 'community',
  ASSESSMENT_COMPLETE: 'assessments',
};

// ── Firebase Cloud Messaging (optional) ──
let messaging: import('firebase-admin/messaging').Messaging | null = null;
if (env.FIREBASE_SERVICE_ACCOUNT_PATH && fs.existsSync(env.FIREBASE_SERVICE_ACCOUNT_PATH)) {
  try {
    // eslint-disable-next-line @typescript-eslint/no-require-imports
    const { initializeApp, cert } = require('firebase-admin/app');
    // eslint-disable-next-line @typescript-eslint/no-require-imports
    const { getMessaging } = require('firebase-admin/messaging');
    initializeApp({ credential: cert(JSON.parse(fs.readFileSync(env.FIREBASE_SERVICE_ACCOUNT_PATH, 'utf8'))) });
    messaging = getMessaging();
    logger.info('Firebase Cloud Messaging enabled');
  } catch (err) {
    logger.error({ err }, 'Failed to initialise Firebase Admin; push notifications disabled');
  }
}
export const pushConfigured = () => messaging !== null;

async function push(userId: string, title: string, body: string, data: Record<string, string>, hidePreview: boolean) {
  if (!messaging) return;
  const tokens = await prisma.deviceToken.findMany({ where: { userId }, select: { token: true } });
  if (!tokens.length) return;
  const res = await messaging.sendEachForMulticast({
    tokens: tokens.map((t) => t.token),
    // Privacy: lock-screen previews omit content unless the user opted in.
    notification: hidePreview ? { title: 'FounderMatch AI', body: 'You have a new notification' } : { title, body },
    data,
  });
  const invalid = res.responses
    .map((r, i) => (!r.success && /registration-token-not-registered|invalid-argument/.test(r.error?.code ?? '') ? tokens[i].token : null))
    .filter(Boolean) as string[];
  if (invalid.length) await prisma.deviceToken.deleteMany({ where: { token: { in: invalid } } });
}

/**
 * Persists an in-app notification, emits it over Socket.IO and (if configured
 * and allowed by preferences) sends an FCM push.
 */
export async function notify(
  userId: string,
  type: NotificationType,
  title: string,
  body: string,
  data: Record<string, string> = {},
) {
  const prefs = await prisma.notificationPreference.findUnique({ where: { userId } });
  const key = prefKey[type];
  const enabled = !prefs || !key || prefs[key];
  const n = await prisma.notification.create({
    data: { userId, type, title, body, data: data as Prisma.InputJsonValue },
  });
  emitToUser(userId, 'notification:new', n);
  if (enabled) {
    push(userId, title, body, { ...data, type, notificationId: n.id }, prefs?.hidePreviews ?? true).catch((err) =>
      logger.warn({ err }, 'Push delivery failed'),
    );
  }
  return n;
}

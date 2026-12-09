import type { Server as HttpServer } from 'node:http';
import { Server } from 'socket.io';
import { z } from 'zod';
import { env } from '../config/env';
import { resolveAccessToken } from '../middleware/authenticate';
import { prisma } from '../services/prisma';
import { AppError } from '../utilities/http';
import { logger } from '../utilities/logger';
import { authorizeConversation, markDeliveredOnConnect, markRead, sendMessage } from '../modules/messaging/messaging.service';
import { sendSchema } from '../modules/messaging/messaging.routes';
import { emitToUser, markOnline, setIo } from './io';

/**
 * Socket.IO gateway. Every connection is authenticated with the same access token used
 * for REST, and every conversation event is re-authorised on the server.
 */
export function attachSockets(server: HttpServer) {
  const io = new Server(server, { cors: { origin: env.corsOrigins, credentials: true }, pingInterval: 20000 });
  setIo(io);

  io.use(async (socket, next) => {
    try {
      const token = (socket.handshake.auth?.token as string | undefined) ?? '';
      const user = await resolveAccessToken(token);
      socket.data.user = user;
      next();
    } catch {
      next(new Error('UNAUTHORIZED'));
    }
  });

  io.on('connection', async (socket) => {
    const userId: string = socket.data.user.id;
    socket.join(`user:${userId}`);
    const cameOnline = markOnline(userId, 1);
    await prisma.user.update({ where: { id: userId }, data: { lastActiveAt: new Date() } }).catch(() => undefined);
    if (cameOnline) await broadcastPresence(userId, true);
    markDeliveredOnConnect(userId).catch((err) => logger.warn({ err }, 'deliver-on-connect failed'));

    const fail = (ack: unknown, e: unknown) => {
      const err = e instanceof AppError ? { code: e.code, message: e.message } : { code: 'INTERNAL_ERROR', message: 'Something went wrong' };
      if (typeof ack === 'function') ack({ ok: false, error: err });
    };

    socket.on('message:send', async (payload, ack) => {
      try {
        const input = sendSchema.extend({ conversationId: z.string().min(1).max(64) }).parse(payload);
        const r = await sendMessage(userId, input.conversationId, input);
        if (typeof ack === 'function') ack({ ok: true, message: r.message });
      } catch (e) {
        fail(ack, e instanceof Error && e.name === 'ZodError' ? new AppError(400, 'VALIDATION_ERROR', 'Invalid message') : e);
      }
    });

    socket.on('typing', async (payload: { conversationId?: string; isTyping?: boolean }) => {
      try {
        if (!payload?.conversationId) return;
        const { otherId } = await authorizeConversation(userId, payload.conversationId, true);
        emitToUser(otherId, 'typing', { conversationId: payload.conversationId, userId, isTyping: Boolean(payload.isTyping) });
      } catch {
        /* unauthorised typing events are ignored */
      }
    });

    socket.on('conversation:read', async (payload: { conversationId?: string }, ack) => {
      try {
        if (!payload?.conversationId) return;
        await markRead(userId, payload.conversationId);
        if (typeof ack === 'function') ack({ ok: true });
      } catch (e) {
        fail(ack, e);
      }
    });

    socket.on('disconnect', async () => {
      const still = markOnline(userId, -1);
      if (!still) {
        await prisma.user.update({ where: { id: userId }, data: { lastActiveAt: new Date() } }).catch(() => undefined);
        await broadcastPresence(userId, false);
      }
    });
  });
  return io;
}

/** Presence is only shared with active matches and only if the user allows it. */
async function broadcastPresence(userId: string, online: boolean) {
  const user = await prisma.user.findUnique({ where: { id: userId }, select: { showOnlineStatus: true } });
  if (!user?.showOnlineStatus) return;
  const matches = await prisma.match.findMany({
    where: { status: 'ACTIVE', OR: [{ userAId: userId }, { userBId: userId }] },
    select: { userAId: true, userBId: true },
  });
  for (const m of matches) emitToUser(m.userAId === userId ? m.userBId : m.userAId, 'presence', { userId, online });
}

import { Router } from 'express';
import { z } from 'zod';
import { authenticate, me } from '../../middleware/authenticate';
import { body, idParam, query } from '../../middleware/validate';
import { prisma } from '../../services/prisma';
import { blockedIds } from '../../services/safety';
import { isOnline } from '../../sockets/io';
import { ah, ok } from '../../utilities/http';
import { authorizeConversation, markRead, messageDto, messageInclude, sendMessage, unreadCounts } from './messaging.service';

export const conversationsRouter = Router();
conversationsRouter.use(authenticate);

export const sendSchema = z.object({
  clientId: z.string().min(8).max(64),
  body: z.string().max(5000).default(''),
  attachmentUploadIds: z.array(z.string().max(64)).max(5).optional(),
});

conversationsRouter.get(
  '/',
  ah(async (req, res) => {
    const { q } = query(req, z.object({ q: z.string().trim().max(80).optional() }));
    const uid = me(req).id;
    const blocked = await blockedIds(uid);
    const rows = await prisma.conversation.findMany({
      where: { members: { some: { userId: uid } }, match: { status: 'ACTIVE' } },
      include: {
        members: { include: { user: { select: { id: true, fullName: true, avatarUrl: true, headline: true, role: true, showOnlineStatus: true, isDemo: true } } } },
        messages: { orderBy: { createdAt: 'desc' }, take: 1, include: messageInclude },
      },
      orderBy: [{ lastMessageAt: 'desc' }, { createdAt: 'desc' }],
      take: 200,
    });
    const unread = await unreadCounts(uid);
    const items = rows
      .map((c) => {
        const other = c.members.find((m) => m.userId !== uid)!.user;
        return {
          id: c.id,
          matchId: c.matchId,
          user: { id: other.id, fullName: other.fullName, avatarUrl: other.avatarUrl, headline: other.headline, role: other.role, isDemo: other.isDemo, online: other.showOnlineStatus ? isOnline(other.id) : null },
          lastMessage: c.messages[0] ? messageDto(c.messages[0]) : null,
          lastMessageAt: c.lastMessageAt ?? c.createdAt,
          unreadCount: unread[c.id] ?? 0,
        };
      })
      .filter((c) => !blocked.includes(c.user.id))
      .filter((c) => !q || c.user.fullName.toLowerCase().includes(q.toLowerCase()) || (c.lastMessage?.body ?? '').toLowerCase().includes(q.toLowerCase()));
    return ok(res, items);
  }),
);

conversationsRouter.get(
  '/unread-count',
  ah(async (req, res) => {
    const counts = await unreadCounts(me(req).id);
    return ok(res, { total: Object.values(counts).reduce((a, b) => a + b, 0), byConversation: counts });
  }),
);

conversationsRouter.get(
  '/:id/messages',
  ah(async (req, res) => {
    const id = idParam(req);
    const { conversation } = await authorizeConversation(me(req).id, id);
    const { before, limit } = query(req, z.object({ before: z.string().max(64).optional(), limit: z.coerce.number().int().min(1).max(100).default(30) }));
    const rows = await prisma.message.findMany({
      where: { conversationId: id },
      include: messageInclude,
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: limit + 1,
      ...(before ? { cursor: { id: before }, skip: 1 } : {}),
    });
    const hasMore = rows.length > limit;
    const items = (hasMore ? rows.slice(0, limit) : rows).map(messageDto);
    return ok(res, { items, nextCursor: hasMore ? items[items.length - 1].id : null, matchStatus: (conversation as any).match?.status ?? null });
  }),
);

conversationsRouter.post(
  '/:id/messages',
  ah(async (req, res) => {
    const input = body(req, sendSchema);
    const r = await sendMessage(me(req).id, idParam(req), input);
    return ok(res, r.message, r.duplicate ? 'Already sent' : 'Message sent', r.duplicate ? 200 : 201);
  }),
);

conversationsRouter.post(
  '/:id/read',
  ah(async (req, res) => {
    await markRead(me(req).id, idParam(req));
    return ok(res, null, 'Marked as read');
  }),
);

conversationsRouter.get(
  '/:id/search',
  ah(async (req, res) => {
    const id = idParam(req);
    await authorizeConversation(me(req).id, id);
    const { q } = query(req, z.object({ q: z.string().trim().min(1).max(80) }));
    const rows = await prisma.message.findMany({
      where: { conversationId: id, deletedAt: null, body: { contains: q } },
      include: messageInclude,
      orderBy: { createdAt: 'desc' },
      take: 50,
    });
    return ok(res, rows.map(messageDto));
  }),
);

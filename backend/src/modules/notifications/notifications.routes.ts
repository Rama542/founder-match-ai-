import { Router } from 'express';
import { z } from 'zod';
import { authenticate, me } from '../../middleware/authenticate';
import { body, idParam, pageQuery, query } from '../../middleware/validate';
import { pushConfigured } from '../../services/notifier';
import { prisma } from '../../services/prisma';
import { Errors, ah, ok, paginate } from '../../utilities/http';

export const notificationsRouter = Router();
notificationsRouter.use(authenticate);

notificationsRouter.get(
  '/',
  ah(async (req, res) => {
    const { cursor, limit } = query(req, pageQuery);
    const rows = await prisma.notification.findMany({
      where: { userId: me(req).id },
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: limit + 1,
      ...(cursor ? { cursor: { id: cursor }, skip: 1 } : {}),
    });
    const { items, nextCursor } = paginate(rows, limit);
    return ok(res, { items, nextCursor });
  }),
);

notificationsRouter.get(
  '/unread-count',
  ah(async (req, res) => ok(res, { count: await prisma.notification.count({ where: { userId: me(req).id, readAt: null } }) })),
);

notificationsRouter.post(
  '/read-all',
  ah(async (req, res) => {
    const r = await prisma.notification.updateMany({ where: { userId: me(req).id, readAt: null }, data: { readAt: new Date() } });
    return ok(res, { updated: r.count }, 'All notifications marked as read');
  }),
);

notificationsRouter.post(
  '/:id/read',
  ah(async (req, res) => {
    const r = await prisma.notification.updateMany({ where: { id: idParam(req), userId: me(req).id }, data: { readAt: new Date() } });
    if (!r.count) throw Errors.notFound('Notification');
    return ok(res, null, 'Marked as read');
  }),
);

const prefsSchema = z.object({
  matches: z.boolean().optional(),
  messages: z.boolean().optional(),
  meetings: z.boolean().optional(),
  community: z.boolean().optional(),
  assessments: z.boolean().optional(),
  hidePreviews: z.boolean().optional(),
});

notificationsRouter.get(
  '/preferences',
  ah(async (req, res) => {
    const p = await prisma.notificationPreference.upsert({ where: { userId: me(req).id }, create: { userId: me(req).id }, update: {} });
    return ok(res, { ...p, pushConfigured: pushConfigured() });
  }),
);

notificationsRouter.put(
  '/preferences',
  ah(async (req, res) => {
    const input = body(req, prefsSchema);
    const p = await prisma.notificationPreference.upsert({ where: { userId: me(req).id }, create: { userId: me(req).id, ...input }, update: input });
    return ok(res, { ...p, pushConfigured: pushConfigured() }, 'Preferences saved');
  }),
);

notificationsRouter.post(
  '/device-tokens',
  ah(async (req, res) => {
    const input = body(req, z.object({ token: z.string().min(10).max(255), platform: z.enum(['android', 'ios', 'web']) }));
    // A token belongs to exactly one user at a time (re-assigned on account switch).
    await prisma.deviceToken.upsert({ where: { token: input.token }, create: { ...input, userId: me(req).id }, update: { userId: me(req).id, platform: input.platform } });
    return ok(res, { registered: true, pushConfigured: pushConfigured() }, 'Device registered');
  }),
);

notificationsRouter.delete(
  '/device-tokens',
  ah(async (req, res) => {
    const { token } = body(req, z.object({ token: z.string().min(10).max(255) }));
    await prisma.deviceToken.deleteMany({ where: { token, userId: me(req).id } });
    return ok(res, null, 'Device unregistered');
  }),
);

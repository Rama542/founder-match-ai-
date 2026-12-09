import { Router } from 'express';
import { z } from 'zod';
import { authenticate, me } from '../../middleware/authenticate';
import { body, idParam } from '../../middleware/validate';
import { prisma } from '../../services/prisma';
import { audit } from '../../services/safety';
import { AppError, Errors, ah, ok } from '../../utilities/http';

export const blocksRouter = Router();
export const reportsRouter = Router();
export const verificationRouter = Router();
blocksRouter.use(authenticate);
reportsRouter.use(authenticate);
verificationRouter.use(authenticate);

blocksRouter.get(
  '/',
  ah(async (req, res) => {
    const rows = await prisma.blockedUser.findMany({
      where: { blockerId: me(req).id },
      include: { blocked: { select: { id: true, fullName: true, avatarUrl: true, headline: true } } },
      orderBy: { createdAt: 'desc' },
    });
    return ok(res, rows.map((r) => ({ ...r.blocked, blockedAt: r.createdAt })));
  }),
);

/** Blocking hides both users from each other everywhere and stops messaging, meetings and follows. */
blocksRouter.post(
  '/',
  ah(async (req, res) => {
    const { userId } = body(req, z.object({ userId: z.string().max(64) }));
    const uid = me(req).id;
    if (userId === uid) throw Errors.badRequest('You cannot block yourself');
    if (!(await prisma.user.findUnique({ where: { id: userId } }))) throw Errors.notFound('User');
    await prisma.$transaction([
      prisma.blockedUser.upsert({ where: { blockerId_blockedId: { blockerId: uid, blockedId: userId } }, create: { blockerId: uid, blockedId: userId }, update: {} }),
      prisma.follow.deleteMany({ where: { OR: [{ followerId: uid, followingId: userId }, { followerId: userId, followingId: uid }] } }),
      prisma.meeting.updateMany({
        where: { status: { in: ['PENDING', 'ACCEPTED'] }, OR: [{ organizerId: uid, inviteeId: userId }, { organizerId: userId, inviteeId: uid }] },
        data: { status: 'CANCELLED' },
      }),
      prisma.connectionRequest.updateMany({ where: { status: 'PENDING', OR: [{ fromId: uid, toId: userId }, { fromId: userId, toId: uid }] }, data: { status: 'CANCELLED' } }),
    ]);
    await audit(uid, 'user.block', 'user', userId, undefined, req.ip);
    return ok(res, { blocked: true }, 'User blocked');
  }),
);

blocksRouter.delete(
  '/:userId',
  ah(async (req, res) => {
    await prisma.blockedUser.deleteMany({ where: { blockerId: me(req).id, blockedId: idParam(req, 'userId') } });
    return ok(res, { blocked: false }, 'User unblocked');
  }),
);

const AUTO_HIDE_THRESHOLD = 3;

reportsRouter.post(
  '/',
  ah(async (req, res) => {
    const input = body(
      req,
      z.object({
        targetType: z.enum(['USER', 'POST', 'COMMENT', 'MESSAGE']),
        targetId: z.string().max(64),
        reason: z.enum(['SPAM', 'HARASSMENT', 'FRAUD', 'INAPPROPRIATE', 'IMPERSONATION', 'OTHER']),
        details: z.string().trim().max(2000).optional(),
      }),
    );
    const uid = me(req).id;
    const exists =
      input.targetType === 'USER' ? await prisma.user.count({ where: { id: input.targetId } })
      : input.targetType === 'POST' ? await prisma.post.count({ where: { id: input.targetId } })
      : input.targetType === 'COMMENT' ? await prisma.comment.count({ where: { id: input.targetId } })
      : await prisma.message.count({ where: { id: input.targetId, conversation: { members: { some: { userId: uid } } } } });
    if (!exists) throw Errors.notFound('Reported content');
    const dup = await prisma.report.findFirst({ where: { reporterId: uid, targetType: input.targetType, targetId: input.targetId, status: 'OPEN' } });
    if (dup) return ok(res, dup, 'You already reported this');
    const r = await prisma.report.create({ data: { ...input, reporterId: uid } });
    if (input.targetType === 'POST') {
      const open = await prisma.report.count({ where: { targetType: 'POST', targetId: input.targetId, status: 'OPEN' } });
      if (open >= AUTO_HIDE_THRESHOLD) await prisma.post.update({ where: { id: input.targetId }, data: { status: 'HIDDEN' } });
    }
    return ok(res, r, 'Thanks — our team will review this report', 201);
  }),
);

/**
 * Verification requests. Badges are only granted by an admin reviewing the request —
 * never automatically.
 */
verificationRouter.post(
  '/',
  ah(async (req, res) => {
    const input = body(req, z.object({ uploadId: z.string().max(64).optional(), note: z.string().trim().max(2000).optional() }));
    const uid = me(req).id;
    const role = me(req).role;
    if (role !== 'INVESTOR' && role !== 'FOUNDER') throw Errors.forbidden('Verification is available to founders and investors');
    if (input.uploadId) {
      const up = await prisma.upload.findUnique({ where: { id: input.uploadId } });
      if (!up || up.ownerId !== uid || up.visibility !== 'PRIVATE') throw Errors.badRequest('Invalid verification document');
    }
    const pending = await prisma.verificationRequest.findFirst({ where: { userId: uid, status: 'PENDING' } });
    if (pending) throw new AppError(409, 'ALREADY_PENDING', 'You already have a pending verification request');
    const startup = role === 'FOUNDER' ? await prisma.startup.findFirst({ where: { ownerId: uid } }) : null;
    if (role === 'FOUNDER' && !startup) throw Errors.badRequest('Create your startup first');
    const vr = await prisma.$transaction(async (tx) => {
      const r = await tx.verificationRequest.create({ data: { userId: uid, kind: role, startupId: startup?.id, uploadId: input.uploadId, note: input.note } });
      if (role === 'INVESTOR') await tx.investorProfile.update({ where: { userId: uid }, data: { verificationStatus: 'PENDING' } });
      else await tx.startup.update({ where: { id: startup!.id }, data: { verificationStatus: 'PENDING' } });
      return r;
    });
    return ok(res, vr, 'Verification request submitted', 201);
  }),
);

verificationRouter.get(
  '/me',
  ah(async (req, res) => ok(res, await prisma.verificationRequest.findMany({ where: { userId: me(req).id }, orderBy: { createdAt: 'desc' } }))),
);

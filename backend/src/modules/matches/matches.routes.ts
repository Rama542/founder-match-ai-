import { Router } from 'express';
import { z } from 'zod';
import { authenticate, me } from '../../middleware/authenticate';
import { body, idParam, query } from '../../middleware/validate';
import { prisma } from '../../services/prisma';
import { blockedIds, isBlockedBetween } from '../../services/safety';
import { notify } from '../../services/notifier';
import { isOnline } from '../../sockets/io';
import { AppError, Errors, ah, ok } from '../../utilities/http';
import { advancePipeline, announceMatch, compatibilityBetween, createMatchTx, founderAndInvestor } from './match.service';

export const matchesRouter = Router();
export const shortlistsRouter = Router();
export const connectionsRouter = Router();
matchesRouter.use(authenticate);
shortlistsRouter.use(authenticate);
connectionsRouter.use(authenticate);

const userSel = { id: true, fullName: true, avatarUrl: true, headline: true, role: true, isDemo: true, showOnlineStatus: true, startups: { take: 1, select: { id: true, name: true, logoUrl: true } }, investorProfile: { select: { firmName: true } } } as const;

function otherOf<T extends { userAId: string; userBId: string; userA: any; userB: any }>(m: T, uid: string) {
  const o = m.userAId === uid ? m.userB : m.userA;
  return {
    id: o.id, fullName: o.fullName, avatarUrl: o.avatarUrl, headline: o.headline, role: o.role, isDemo: o.isDemo,
    startup: o.startups?.[0] ?? null, firmName: o.investorProfile?.firmName ?? null,
    online: o.showOnlineStatus ? isOnline(o.id) : null,
  };
}

matchesRouter.get(
  '/',
  ah(async (req, res) => {
    const { q } = query(req, z.object({ q: z.string().trim().max(80).optional() }));
    const uid = me(req).id;
    const blocked = await blockedIds(uid);
    const rows = await prisma.match.findMany({
      where: { status: 'ACTIVE', OR: [{ userAId: uid }, { userBId: uid }] },
      include: { userA: { select: userSel }, userB: { select: userSel }, conversation: { select: { id: true, lastMessageAt: true } } },
      orderBy: { createdAt: 'desc' },
      take: 200,
    });
    const items = rows
      .map((m) => ({ id: m.id, createdAt: m.createdAt, compatibility: m.compatibility, reasons: m.reasons, source: m.source, conversationId: m.conversation?.id ?? null, lastMessageAt: m.conversation?.lastMessageAt ?? null, user: otherOf(m, uid) }))
      .filter((m) => !blocked.includes(m.user.id))
      .filter((m) => !q || m.user.fullName.toLowerCase().includes(q.toLowerCase()) || (m.user.startup?.name ?? '').toLowerCase().includes(q.toLowerCase()) || (m.user.firmName ?? '').toLowerCase().includes(q.toLowerCase()));
    return ok(res, items);
  }),
);

matchesRouter.get(
  '/:id',
  ah(async (req, res) => {
    const uid = me(req).id;
    const m = await prisma.match.findUnique({
      where: { id: idParam(req) },
      include: { userA: { select: userSel }, userB: { select: userSel }, conversation: { select: { id: true } } },
    });
    if (!m || (m.userAId !== uid && m.userBId !== uid)) throw Errors.notFound('Match');
    return ok(res, { id: m.id, status: m.status, createdAt: m.createdAt, compatibility: m.compatibility, reasons: m.reasons, conversationId: m.conversation?.id ?? null, user: otherOf(m, uid) });
  }),
);

matchesRouter.delete(
  '/:id',
  ah(async (req, res) => {
    const uid = me(req).id;
    const m = await prisma.match.findUnique({ where: { id: idParam(req) } });
    if (!m || (m.userAId !== uid && m.userBId !== uid) || m.status !== 'ACTIVE') throw Errors.notFound('Match');
    const other = m.userAId === uid ? m.userBId : m.userAId;
    await prisma.$transaction([
      prisma.match.update({ where: { id: m.id }, data: { status: 'UNMATCHED', unmatchedAt: new Date(), unmatchedById: uid } }),
      // Keep both profiles out of each other's discovery after an unmatch.
      prisma.swipe.updateMany({ where: { OR: [{ actorId: uid, targetUserId: other }, { actorId: other, targetUserId: uid }] }, data: { direction: 'PASS' } }),
    ]);
    return ok(res, null, 'Unmatched');
  }),
);

// ── Shortlists ──
shortlistsRouter.get(
  '/',
  ah(async (req, res) => {
    const rows = await prisma.shortlist.findMany({
      where: { ownerId: me(req).id },
      include: { target: { select: userSel } },
      orderBy: { createdAt: 'desc' },
    });
    return ok(res, rows.map((r) => ({ createdAt: r.createdAt, user: { ...r.target, startup: r.target.startups[0] ?? null, firmName: r.target.investorProfile?.firmName ?? null } })));
  }),
);

shortlistsRouter.post(
  '/',
  ah(async (req, res) => {
    const { targetUserId } = body(req, z.object({ targetUserId: z.string().max(64) }));
    const uid = me(req).id;
    if (targetUserId === uid) throw Errors.badRequest('You cannot shortlist yourself');
    const target = await prisma.user.findUnique({ where: { id: targetUserId }, include: { startups: { take: 1 } } });
    if (!target || !target.profileCompleted || (await isBlockedBetween(uid, targetUserId))) throw Errors.notFound('Profile');
    await prisma.$transaction(async (tx) => {
      await tx.shortlist.upsert({ where: { ownerId_targetUserId: { ownerId: uid, targetUserId } }, create: { ownerId: uid, targetUserId }, update: {} });
      if (me(req).role === 'INVESTOR' && target.startups[0]) await advancePipeline(tx, uid, target.startups[0].id, 'SHORTLISTED');
    });
    return ok(res, { shortlisted: true }, 'Added to shortlist', 201);
  }),
);

shortlistsRouter.delete(
  '/:targetUserId',
  ah(async (req, res) => {
    await prisma.shortlist.deleteMany({ where: { ownerId: me(req).id, targetUserId: idParam(req, 'targetUserId') } });
    return ok(res, { shortlisted: false }, 'Removed from shortlist');
  }),
);

// ── Connection requests (an explicit alternative to swiping) ──
connectionsRouter.get(
  '/',
  ah(async (req, res) => {
    const { box } = query(req, z.object({ box: z.enum(['incoming', 'outgoing']).default('incoming') }));
    const uid = me(req).id;
    const rows = await prisma.connectionRequest.findMany({
      where: box === 'incoming' ? { toId: uid, status: 'PENDING' } : { fromId: uid },
      include: { from: { select: userSel }, to: { select: userSel } },
      orderBy: { createdAt: 'desc' },
      take: 100,
    });
    return ok(res, rows.map((r) => ({ id: r.id, status: r.status, message: r.message, createdAt: r.createdAt, user: box === 'incoming' ? r.from : r.to })));
  }),
);

connectionsRouter.post(
  '/',
  ah(async (req, res) => {
    const input = body(req, z.object({ toUserId: z.string().max(64), message: z.string().trim().max(500).optional() }));
    const uid = me(req).id;
    if (input.toUserId === uid) throw Errors.badRequest('You cannot connect with yourself');
    const [from, to] = await Promise.all([prisma.user.findUniqueOrThrow({ where: { id: uid } }), prisma.user.findUnique({ where: { id: input.toUserId } })]);
    if (!from.profileCompleted) throw new AppError(400, 'PROFILE_INCOMPLETE', 'Publish your profile first');
    if (!to || !to.profileCompleted || to.status !== 'ACTIVE' || (await isBlockedBetween(uid, to.id))) throw Errors.notFound('Profile');
    const r = await prisma.connectionRequest.upsert({
      where: { fromId_toId: { fromId: uid, toId: to.id } },
      create: { fromId: uid, toId: to.id, message: input.message },
      update: { message: input.message, status: 'PENDING' },
    });
    await notify(to.id, 'CONNECTION_REQUEST', 'New connection request', `${from.fullName} would like to connect.`, { requestId: r.id, route: '/matches?tab=requests' });
    return ok(res, r, 'Connection request sent', 201);
  }),
);

connectionsRouter.post(
  '/:id/:action',
  ah(async (req, res) => {
    const action = z.enum(['accept', 'decline', 'cancel']).parse(req.params.action);
    const uid = me(req).id;
    const r = await prisma.connectionRequest.findUnique({ where: { id: idParam(req) }, include: { from: true, to: true } });
    if (!r || (action === 'cancel' ? r.fromId !== uid : r.toId !== uid)) throw Errors.notFound('Request');
    if (r.status !== 'PENDING') throw new AppError(409, 'ALREADY_HANDLED', 'This request was already handled');
    if (action !== 'accept') {
      await prisma.connectionRequest.update({ where: { id: r.id }, data: { status: action === 'cancel' ? 'CANCELLED' : 'DECLINED' } });
      return ok(res, null, action === 'cancel' ? 'Request cancelled' : 'Request declined');
    }
    if (await isBlockedBetween(r.fromId, r.toId)) throw Errors.notFound('Request');
    const fi = founderAndInvestor(r.from, r.to);
    const compat = fi ? await compatibilityBetween(fi.founderId, fi.investorId) : null;
    const { match, created } = await prisma.$transaction(async (tx) => {
      await tx.connectionRequest.update({ where: { id: r.id }, data: { status: 'ACCEPTED' } });
      return createMatchTx(tx, r.from, r.to, 'CONNECTION_REQUEST', compat);
    });
    if (created) await announceMatch(match.id, r.from, r.to, match.conversation?.id);
    return ok(res, { matchId: match.id, conversationId: match.conversation?.id }, 'Connection accepted');
  }),
);

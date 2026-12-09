import { Router } from 'express';
import { z } from 'zod';
import { authenticate, me, requireRole } from '../../middleware/authenticate';
import { body, idParam, query } from '../../middleware/validate';
import { aiHealthy } from '../../services/aiClient';
import { notify } from '../../services/notifier';
import { prisma } from '../../services/prisma';
import { audit } from '../../services/safety';
import { Errors, ah, ok } from '../../utilities/http';

/** Administration API — ADMIN role only (role is read from the DB on every request). */
export const adminRouter = Router();
adminRouter.use(authenticate, requireRole('ADMIN'));

adminRouter.get(
  '/stats',
  ah(async (_req, res) => {
    const [users, founders, investors, startups, matches, messages, posts, openReports, pendingVerifications, assessments, aiUp] = await Promise.all([
      prisma.user.count(),
      prisma.user.count({ where: { role: 'FOUNDER' } }),
      prisma.user.count({ where: { role: 'INVESTOR' } }),
      prisma.startup.count({ where: { status: 'PUBLISHED' } }),
      prisma.match.count({ where: { status: 'ACTIVE' } }),
      prisma.message.count(),
      prisma.post.count({ where: { deletedAt: null } }),
      prisma.report.count({ where: { status: 'OPEN' } }),
      prisma.verificationRequest.count({ where: { status: 'PENDING' } }),
      prisma.aiAssessment.count(),
      aiHealthy(),
    ]);
    return ok(res, { users, founders, investors, startups, matches, messages, posts, openReports, pendingVerifications, assessments, aiServiceHealthy: aiUp });
  }),
);

adminRouter.get(
  '/users',
  ah(async (req, res) => {
    const { q } = query(req, z.object({ q: z.string().trim().max(80).optional() }));
    const rows = await prisma.user.findMany({
      where: q ? { OR: [{ email: { contains: q } }, { fullName: { contains: q } }] } : {},
      select: { id: true, email: true, fullName: true, role: true, status: true, createdAt: true, isDemo: true, emailVerifiedAt: true },
      orderBy: { createdAt: 'desc' },
      take: 100,
    });
    return ok(res, rows);
  }),
);

adminRouter.patch(
  '/users/:id/status',
  ah(async (req, res) => {
    const { status } = body(req, z.object({ status: z.enum(['ACTIVE', 'SUSPENDED']) }));
    const id = idParam(req);
    if (id === me(req).id) throw Errors.badRequest('You cannot change your own status');
    await prisma.user.update({ where: { id }, data: { status } });
    if (status === 'SUSPENDED') await prisma.userSession.updateMany({ where: { userId: id, revokedAt: null }, data: { revokedAt: new Date() } });
    await audit(me(req).id, `admin.user_${status.toLowerCase()}`, 'user', id, undefined, req.ip);
    return ok(res, null, 'User status updated');
  }),
);

adminRouter.get(
  '/reports',
  ah(async (req, res) => {
    const { status } = query(req, z.object({ status: z.enum(['OPEN', 'REVIEWED', 'ACTIONED', 'DISMISSED']).default('OPEN') }));
    return ok(res, await prisma.report.findMany({ where: { status }, include: { reporter: { select: { id: true, fullName: true } } }, orderBy: { createdAt: 'desc' }, take: 100 }));
  }),
);

adminRouter.patch(
  '/reports/:id',
  ah(async (req, res) => {
    const input = body(req, z.object({ status: z.enum(['REVIEWED', 'ACTIONED', 'DISMISSED']), hideContent: z.boolean().optional() }));
    const r = await prisma.report.update({ where: { id: idParam(req) }, data: { status: input.status } });
    if (r.targetType === 'POST') {
      await prisma.post.update({ where: { id: r.targetId }, data: { status: input.hideContent ? 'HIDDEN' : 'VISIBLE' } }).catch(() => undefined);
    }
    await audit(me(req).id, 'admin.report_review', 'report', r.id, input, req.ip);
    return ok(res, r, 'Report updated');
  }),
);

adminRouter.get(
  '/verification',
  ah(async (_req, res) =>
    ok(res, await prisma.verificationRequest.findMany({ where: { status: 'PENDING' }, include: { user: { select: { id: true, fullName: true, email: true, role: true } } }, orderBy: { createdAt: 'asc' } })),
  ),
);

adminRouter.post(
  '/verification/:id',
  ah(async (req, res) => {
    const input = body(req, z.object({ decision: z.enum(['VERIFIED', 'REJECTED']), reviewNote: z.string().max(2000).optional() }));
    const vr = await prisma.verificationRequest.findUnique({ where: { id: idParam(req) } });
    if (!vr || vr.status !== 'PENDING') throw Errors.notFound('Verification request');
    await prisma.$transaction(async (tx) => {
      await tx.verificationRequest.update({ where: { id: vr.id }, data: { status: input.decision, reviewNote: input.reviewNote, reviewerId: me(req).id, reviewedAt: new Date() } });
      if (vr.kind === 'INVESTOR') await tx.investorProfile.update({ where: { userId: vr.userId }, data: { verificationStatus: input.decision } });
      else if (vr.startupId) await tx.startup.update({ where: { id: vr.startupId }, data: { verificationStatus: input.decision } });
    });
    await notify(vr.userId, 'VERIFICATION_UPDATE', 'Verification update', input.decision === 'VERIFIED' ? 'Your profile has been verified.' : 'Your verification request was not approved.', { route: '/settings' });
    await audit(me(req).id, 'admin.verification_review', 'verification', vr.id, input, req.ip);
    return ok(res, null, 'Verification reviewed');
  }),
);

adminRouter.get(
  '/audit-logs',
  ah(async (_req, res) => ok(res, await prisma.auditLog.findMany({ orderBy: { createdAt: 'desc' }, take: 200 }))),
);

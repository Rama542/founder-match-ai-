import { Router } from 'express';
import { z } from 'zod';
import { authenticate, me } from '../../middleware/authenticate';
import { body } from '../../middleware/validate';
import { prisma } from '../../services/prisma';
import { isBlockedBetween } from '../../services/safety';
import { AppError, Errors, ah, ok } from '../../utilities/http';
import { advancePipeline, announceMatch, compatibilityBetween, createMatchTx, founderAndInvestor } from '../matches/match.service';

export const swipesRouter = Router();
swipesRouter.use(authenticate);

const UNDO_WINDOW_MS = 10 * 60_000;

/**
 * Records a swipe. Idempotent per (actor, target): repeating the same request returns
 * the same result. A mutual INTERESTED creates exactly one match inside a transaction.
 */
swipesRouter.post(
  '/',
  ah(async (req, res) => {
    const input = body(req, z.object({ targetUserId: z.string().max(64), direction: z.enum(['INTERESTED', 'PASS']) }));
    const actorId = me(req).id;
    if (input.targetUserId === actorId) throw Errors.badRequest('You cannot swipe on yourself');
    const [actor, target] = await Promise.all([
      prisma.user.findUniqueOrThrow({ where: { id: actorId } }),
      prisma.user.findUnique({ where: { id: input.targetUserId }, include: { startups: { take: 1, select: { id: true } } } }),
    ]);
    if (!actor.profileCompleted) throw new AppError(400, 'PROFILE_INCOMPLETE', 'Publish your profile first');
    if (!target || target.status !== 'ACTIVE' || !target.profileCompleted || (await isBlockedBetween(actorId, target.id))) {
      throw Errors.notFound('Profile');
    }
    const fi = founderAndInvestor(actor, target);
    if (!fi && actor.role !== 'MENTOR' && target.role !== 'MENTOR') {
      throw new AppError(400, 'INCOMPATIBLE_ROLES', 'Founders discover investors and investors discover founders');
    }

    const existing = await prisma.swipe.findUnique({ where: { actorId_targetUserId: { actorId, targetUserId: target.id } } });
    if (existing && existing.direction === input.direction) {
      const m = await prisma.match.findFirst({
        where: { OR: [{ userAId: actorId, userBId: target.id }, { userAId: target.id, userBId: actorId }], status: 'ACTIVE' },
        include: { conversation: true },
      });
      return ok(res, { swipe: existing, matched: Boolean(m), match: m, idempotent: true });
    }

    // Compatibility is computed outside the transaction (network call), best-effort.
    const compat = input.direction === 'INTERESTED' && fi ? await compatibilityBetween(fi.founderId, fi.investorId) : null;

    const result = await prisma.$transaction(async (tx) => {
      const swipe = await tx.swipe.upsert({
        where: { actorId_targetUserId: { actorId, targetUserId: target.id } },
        create: { actorId, targetUserId: target.id, direction: input.direction, targetStartupId: target.startups[0]?.id },
        update: { direction: input.direction, createdAt: new Date() },
      });
      if (actor.role === 'INVESTOR' && target.startups[0]) {
        await advancePipeline(tx, actorId, target.startups[0].id, 'DISCOVERED');
      }
      if (input.direction !== 'INTERESTED') return { swipe, match: null, created: false };
      const reciprocal = await tx.swipe.findUnique({ where: { actorId_targetUserId: { actorId: target.id, targetUserId: actorId } } });
      if (reciprocal?.direction !== 'INTERESTED') return { swipe, match: null, created: false };
      const { match, created } = await createMatchTx(tx, actor, target, 'SWIPE', compat);
      return { swipe, match, created };
    });

    if (result.match && result.created) {
      await announceMatch(result.match.id, actor, target, result.match.conversation?.id);
    }
    return ok(
      res,
      {
        swipe: result.swipe,
        matched: Boolean(result.match),
        match: result.match
          ? {
              id: result.match.id,
              conversationId: result.match.conversation?.id ?? null,
              compatibility: result.match.compatibility,
              reasons: result.match.reasons,
              otherUser: { id: target.id, fullName: target.fullName, avatarUrl: target.avatarUrl, headline: target.headline },
            }
          : null,
      },
      result.match ? "It's a match!" : 'Swipe recorded',
      201,
    );
  }),
);

/** Undo the most recent swipe (within 10 minutes) that did not result in a match. */
swipesRouter.post(
  '/undo',
  ah(async (req, res) => {
    const actorId = me(req).id;
    const last = await prisma.swipe.findFirst({ where: { actorId }, orderBy: { createdAt: 'desc' } });
    if (!last || Date.now() - last.createdAt.getTime() > UNDO_WINDOW_MS) throw new AppError(400, 'NOTHING_TO_UNDO', 'There is no recent swipe to undo');
    const matched = await prisma.match.count({
      where: { OR: [{ userAId: actorId, userBId: last.targetUserId }, { userAId: last.targetUserId, userBId: actorId }], status: 'ACTIVE' },
    });
    if (matched) throw new AppError(400, 'CANNOT_UNDO_MATCH', 'This swipe created a match. Unmatch instead.');
    await prisma.swipe.delete({ where: { id: last.id } });
    return ok(res, { targetUserId: last.targetUserId, direction: last.direction }, 'Swipe undone');
  }),
);

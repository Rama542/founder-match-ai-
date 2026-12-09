import { Router } from 'express';
import { z } from 'zod';
import { authenticate, me, requireRole } from '../../middleware/authenticate';
import { body, idParam, query } from '../../middleware/validate';
import { prisma } from '../../services/prisma';
import { blockedIds } from '../../services/safety';
import { Errors, ah, num, ok } from '../../utilities/http';
import { accessLevel, canSee, metricsDto } from '../profiles/profile.service';
import { investorInclude, scorePairs, toInvestorPrefs } from '../matches/match.service';

/**
 * Investor-only deal pipeline. Notes are private to the investor who wrote them: every
 * query is scoped by investorId = the authenticated user, so founders can never read them.
 * Stage changes track discussions only — they do not represent a completed investment.
 */
export const pipelineRouter = Router();
pipelineRouter.use(authenticate, requireRole('INVESTOR'));

const STAGES = ['DISCOVERED', 'SHORTLISTED', 'MATCHED', 'INITIAL_MEETING', 'DUE_DILIGENCE', 'UNDER_EVALUATION', 'INVESTMENT_INTEREST', 'CLOSED', 'PASSED'] as const;

const startupSel = {
  id: true, name: true, logoUrl: true, tagline: true, stage: true, fundingRequired: true, currency: true, ownerId: true,
  owner: { select: { id: true, fullName: true, avatarUrl: true } },
  industries: { include: { industry: true } },
  assessments: { orderBy: { createdAt: 'desc' as const }, take: 1, select: { overallScore: true, stars: true, status: true, createdAt: true } },
} as const;

async function owned(id: string, investorId: string) {
  const p = await prisma.investmentPipeline.findUnique({ where: { id } });
  if (!p || p.investorId !== investorId) throw Errors.notFound('Pipeline entry');
  return p;
}

pipelineRouter.get(
  '/',
  ah(async (req, res) => {
    const uid = me(req).id;
    const blocked = await blockedIds(uid);
    const rows = await prisma.investmentPipeline.findMany({
      where: { investorId: uid, startup: { ownerId: { notIn: blocked } } },
      include: { startup: { select: startupSel }, _count: { select: { notes: true } } },
      orderBy: { updatedAt: 'desc' },
    });
    return ok(
      res,
      rows.map((r) => ({
        id: r.id, stage: r.stage, reminderAt: r.reminderAt, updatedAt: r.updatedAt, noteCount: r._count.notes,
        startup: { ...r.startup, fundingRequired: num(r.startup.fundingRequired), industries: r.startup.industries.map((i) => i.industry.name), latestAssessment: r.startup.assessments[0] ?? null, assessments: undefined },
      })),
    );
  }),
);

pipelineRouter.post(
  '/',
  ah(async (req, res) => {
    const input = body(req, z.object({ startupId: z.string().max(64), stage: z.enum(STAGES).default('DISCOVERED') }));
    const uid = me(req).id;
    const s = await prisma.startup.findUnique({ where: { id: input.startupId } });
    if (!s || s.status !== 'PUBLISHED' || (await blockedIds(uid)).includes(s.ownerId)) throw Errors.notFound('Startup');
    const p = await prisma.investmentPipeline.upsert({
      where: { investorId_startupId: { investorId: uid, startupId: s.id } },
      create: { investorId: uid, startupId: s.id, stage: input.stage },
      update: { stage: input.stage },
    });
    return ok(res, p, 'Added to pipeline', 201);
  }),
);

pipelineRouter.patch(
  '/:id',
  ah(async (req, res) => {
    const p = await owned(idParam(req), me(req).id);
    const input = body(req, z.object({ stage: z.enum(STAGES).optional(), reminderAt: z.coerce.date().nullable().optional() }));
    return ok(res, await prisma.investmentPipeline.update({ where: { id: p.id }, data: input }), 'Pipeline updated');
  }),
);

pipelineRouter.delete(
  '/:id',
  ah(async (req, res) => {
    const p = await owned(idParam(req), me(req).id);
    await prisma.investmentPipeline.delete({ where: { id: p.id } });
    return ok(res, null, 'Removed from pipeline');
  }),
);

pipelineRouter.get(
  '/:id/notes',
  ah(async (req, res) => {
    const p = await owned(idParam(req), me(req).id);
    return ok(res, await prisma.pipelineNote.findMany({ where: { pipelineId: p.id }, orderBy: { createdAt: 'desc' } }));
  }),
);

pipelineRouter.post(
  '/:id/notes',
  ah(async (req, res) => {
    const p = await owned(idParam(req), me(req).id);
    const { body: text } = body(req, z.object({ body: z.string().trim().min(1).max(5000) }));
    const note = await prisma.pipelineNote.create({ data: { pipelineId: p.id, authorId: me(req).id, body: text } });
    await prisma.investmentPipeline.update({ where: { id: p.id }, data: { updatedAt: new Date() } });
    return ok(res, note, 'Note saved', 201);
  }),
);

pipelineRouter.delete(
  '/:id/notes/:noteId',
  ah(async (req, res) => {
    const p = await owned(idParam(req), me(req).id);
    const r = await prisma.pipelineNote.deleteMany({ where: { id: idParam(req, 'noteId'), pipelineId: p.id } });
    if (!r.count) throw Errors.notFound('Note');
    return ok(res, null, 'Note deleted');
  }),
);

/** Side-by-side comparison of up to three startups, respecting confidentiality settings. */
export const comparisonRouter = Router();
comparisonRouter.use(authenticate, requireRole('INVESTOR'));
comparisonRouter.get(
  '/',
  ah(async (req, res) => {
    const { startupIds } = query(req, z.object({ startupIds: z.string().transform((v) => [...new Set(v.split(',').filter(Boolean))]).pipe(z.array(z.string().max(64)).min(2).max(3)) }));
    const uid = me(req).id;
    const blocked = await blockedIds(uid);
    const rows = await prisma.startup.findMany({
      where: { id: { in: startupIds }, status: 'PUBLISHED', ownerId: { notIn: blocked } },
      include: {
        industries: { include: { industry: true } },
        metrics: { orderBy: { recordedAt: 'desc' }, take: 1 },
        assessments: { orderBy: { createdAt: 'desc' }, take: 1 },
      },
    });
    if (rows.length !== startupIds.length) throw Errors.notFound('One or more startups');
    const investor = await prisma.user.findUniqueOrThrow({ where: { id: uid }, include: investorInclude });
    const prefs = toInvestorPrefs(investor);
    const scores = await scorePairs(
      rows.map((s) => ({
        investor: prefs,
        startup: {
          id: s.id, industries: s.industries.map((i) => i.industry.slug), stage: s.stage, fundingRequired: num(s.fundingRequired),
          currency: s.currency, text: [s.tagline, s.description, s.problem, s.solution].filter(Boolean).join('\n'), location: s.headquarters,
        },
      })),
    );
    const items = await Promise.all(
      startupIds.map(async (id) => {
        const s = rows.find((r) => r.id === id)!;
        const access = await accessLevel(uid, s.ownerId);
        const fin = canSee(s.financialsVisibility, access);
        const a = s.assessments[0];
        const c = scores?.get(`${uid}:${s.id}`);
        return {
          id: s.id, name: s.name, logoUrl: s.logoUrl, industries: s.industries.map((i) => i.industry.name), stage: s.stage,
          fundingRequired: num(s.fundingRequired), currency: s.currency, businessModel: s.businessModel, productStatus: s.productStatus,
          teamSize: s.teamSize, metrics: fin ? metricsDto(s.metrics[0]) : null, financialsHidden: !fin,
          assessment: a ? { status: a.status, score: a.overallScore, stars: a.stars, evidenceCompleteness: a.evidenceCompleteness, confidence: a.confidence, risks: fin ? a.risks : null, createdAt: a.createdAt } : null,
          compatibility: c ? { score: c.score, reasons: c.reasons } : null,
        };
      }),
    );
    return ok(res, { items, compatibilityAvailable: scores !== null, disclaimer: 'AI scores are heuristic decision aids, not investment advice.' });
  }),
);

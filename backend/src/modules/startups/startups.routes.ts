import { Router } from 'express';
import { z } from 'zod';
import { authenticate, me, requireRole } from '../../middleware/authenticate';
import { body, idParam } from '../../middleware/validate';
import { prisma } from '../../services/prisma';
import { blockedIds } from '../../services/safety';
import { Errors, ah, ok } from '../../utilities/http';
import { STAGES } from '../profiles/profiles.routes';
import { accessLevel, industryIds, recomputeCompletion, startupDto, startupInclude } from '../profiles/profile.service';

export const startupsRouter = Router();
startupsRouter.use(authenticate);

const text = (max: number) => z.string().trim().max(max).nullable().optional();
const url = z.string().trim().url().max(512).regex(/^https?:\/\//).nullable().optional().or(z.literal('').transform(() => null));
const money = z.number().nonnegative().max(1e15).nullable().optional();
const vis = z.enum(['PUBLIC', 'MATCHES_ONLY', 'PRIVATE']);

const startupSchema = z.object({
  name: z.string().trim().min(1, 'Startup name is required').max(120),
  logoUrl: url,
  coverUrl: url,
  website: url,
  tagline: text(200),
  description: text(5000),
  foundedAt: z.coerce.date().max(new Date(), 'Founding date cannot be in the future').nullable().optional(),
  headquarters: text(120),
  teamSize: z.number().int().min(1).max(100000).nullable().optional(),
  industries: z.array(z.string().max(64)).max(5).optional(),
  problem: text(4000),
  solution: text(4000),
  targetMarket: text(4000),
  targetCustomers: text(2000),
  usp: text(2000),
  competitors: text(2000),
  businessModel: text(2000),
  revenueModel: text(2000),
  stage: z.enum(STAGES).nullable().optional(),
  fundingRequired: money,
  fundingRaised: money,
  currency: z.string().length(3).toUpperCase().optional(),
  productStatus: z.enum(['CONCEPT', 'PROTOTYPE', 'MVP', 'LAUNCHED', 'SCALING']).nullable().optional(),
  demoVideoUrl: url,
  founderIntro: text(2000),
  financialsVisibility: vis.optional(),
  pitchDeckVisibility: vis.optional(),
  wizardStep: z.number().int().min(1).max(6).optional(),
  metrics: z
    .object({
      mrr: money,
      arr: money,
      activeCustomers: z.number().int().min(0).nullable().optional(),
      customerGrowthPct: z.number().min(-100).max(100000).nullable().optional(),
      revenueGrowthPct: z.number().min(-100).max(100000).nullable().optional(),
      monthlyExpenses: money,
      runwayMonths: z.number().int().min(0).max(600).nullable().optional(),
      retentionPct: z.number().min(0).max(100).nullable().optional(),
    })
    .optional(),
});

async function loadOwned(id: string, userId: string) {
  const s = await prisma.startup.findUnique({ where: { id } });
  if (!s) throw Errors.notFound('Startup');
  if (s.ownerId !== userId) throw Errors.forbidden('Only the startup owner can modify it');
  return s;
}

async function writeStartup(startupId: string, input: Partial<z.infer<typeof startupSchema>>) {
  const { industries, metrics, ...data } = input;
  await prisma.$transaction(async (tx) => {
    await tx.startup.update({ where: { id: startupId }, data });
    if (industries) {
      const ids = await industryIds(industries);
      await tx.startupIndustry.deleteMany({ where: { startupId } });
      if (ids.length) await tx.startupIndustry.createMany({ data: ids.map((industryId) => ({ startupId, industryId })) });
    }
    if (metrics && Object.values(metrics).some((v) => v !== null && v !== undefined)) {
      await tx.startupMetrics.create({ data: { startupId, ...metrics } });
    }
  });
}

startupsRouter.post(
  '/',
  requireRole('FOUNDER'),
  ah(async (req, res) => {
    const input = body(req, startupSchema);
    const existing = await prisma.startup.findFirst({ where: { ownerId: me(req).id } });
    if (existing) throw Errors.conflict('You already have a startup. Edit it instead.', 'STARTUP_EXISTS');
    const s = await prisma.startup.create({
      data: { ownerId: me(req).id, name: input.name, members: { create: { userId: me(req).id, title: 'Founder' } } },
    });
    await writeStartup(s.id, input);
    await recomputeCompletion(me(req).id);
    const full = await prisma.startup.findUniqueOrThrow({ where: { id: s.id }, include: startupInclude });
    return ok(res, startupDto(full, 'OWNER'), 'Startup created', 201);
  }),
);

startupsRouter.get(
  '/mine',
  requireRole('FOUNDER'),
  ah(async (req, res) => {
    const s = await prisma.startup.findFirst({ where: { ownerId: me(req).id }, include: startupInclude });
    return ok(res, s ? startupDto(s, 'OWNER') : null);
  }),
);

startupsRouter.get(
  '/:id',
  ah(async (req, res) => {
    const s = await prisma.startup.findUnique({ where: { id: idParam(req) }, include: startupInclude });
    if (!s) throw Errors.notFound('Startup');
    const viewer = me(req).id;
    if (s.ownerId !== viewer && (s.status !== 'PUBLISHED' || (await blockedIds(viewer)).includes(s.ownerId))) throw Errors.notFound('Startup');
    return ok(res, startupDto(s, await accessLevel(viewer, s.ownerId)));
  }),
);

startupsRouter.patch(
  '/:id',
  requireRole('FOUNDER'),
  ah(async (req, res) => {
    const s = await loadOwned(idParam(req), me(req).id);
    const input = body(req, startupSchema.partial());
    await writeStartup(s.id, input);
    await recomputeCompletion(me(req).id);
    const full = await prisma.startup.findUniqueOrThrow({ where: { id: s.id }, include: startupInclude });
    return ok(res, startupDto(full, 'OWNER'), 'Startup saved');
  }),
);

startupsRouter.post(
  '/:id/documents',
  requireRole('FOUNDER'),
  ah(async (req, res) => {
    const s = await loadOwned(idParam(req), me(req).id);
    const input = body(
      req,
      z.object({
        uploadId: z.string().max(64),
        kind: z.enum(['PITCH_DECK', 'PRODUCT_IMAGE', 'SCREENSHOT', 'SUPPORTING']),
        title: z.string().trim().max(160).optional(),
        visibility: vis.default('MATCHES_ONLY'),
      }),
    );
    const upload = await prisma.upload.findUnique({ where: { id: input.uploadId } });
    if (!upload || upload.ownerId !== me(req).id) throw Errors.notFound('Upload');
    if (input.kind === 'PITCH_DECK' && upload.mimeType !== 'application/pdf') throw Errors.badRequest('Pitch deck must be a PDF');
    if (input.kind === 'PITCH_DECK') await prisma.startupDocument.deleteMany({ where: { startupId: s.id, kind: 'PITCH_DECK' } });
    const doc = await prisma.startupDocument.create({ data: { startupId: s.id, ...input } });
    await recomputeCompletion(me(req).id);
    return ok(res, doc, 'Document attached', 201);
  }),
);

startupsRouter.delete(
  '/:id/documents/:docId',
  requireRole('FOUNDER'),
  ah(async (req, res) => {
    const s = await loadOwned(idParam(req), me(req).id);
    const r = await prisma.startupDocument.deleteMany({ where: { id: idParam(req, 'docId'), startupId: s.id } });
    if (!r.count) throw Errors.notFound('Document');
    await recomputeCompletion(me(req).id);
    return ok(res, null, 'Document removed');
  }),
);

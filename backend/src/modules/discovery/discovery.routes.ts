import { Router } from 'express';
import type { Prisma } from '@prisma/client';
import { z } from 'zod';
import { authenticate, me } from '../../middleware/authenticate';
import { body, query } from '../../middleware/validate';
import { prisma } from '../../services/prisma';
import { blockedIds } from '../../services/safety';
import { AppError, ah, num, ok } from '../../utilities/http';
import { STAGES } from '../profiles/profiles.routes';
import {
  type Compatibility,
  founderInclude,
  investorInclude,
  scorePairs,
  toInvestorPrefs,
  toStartupFeatures,
} from '../matches/match.service';

export const discoveryRouter = Router();
discoveryRouter.use(authenticate);

const csv = <T extends z.ZodTypeAny>(item: T) =>
  z.preprocess((v) => (typeof v === 'string' ? v.split(',').filter(Boolean) : v), z.array(item).max(20)).optional();

export const filterSchema = z.object({
  industries: csv(z.string().max(64)),
  stages: csv(z.enum(STAGES)),
  investorTypes: csv(z.enum(['ANGEL', 'VENTURE_CAPITAL', 'MICRO_VC', 'CORPORATE_VC', 'ACCELERATOR', 'INCUBATOR'])),
  productStatus: csv(z.enum(['CONCEPT', 'PROTOTYPE', 'MVP', 'LAUNCHED', 'SCALING'])),
  minAmount: z.coerce.number().nonnegative().optional(),
  maxAmount: z.coerce.number().nonnegative().optional(),
  minRevenue: z.coerce.number().nonnegative().optional(),
  maxRevenue: z.coerce.number().nonnegative().optional(),
  location: z.string().trim().max(80).optional(),
  verifiedOnly: z.preprocess((v) => v === 'true' || v === true, z.boolean()).optional(),
  activeWithinDays: z.coerce.number().int().min(1).max(365).optional(),
  minCompatibility: z.coerce.number().int().min(0).max(100).optional(),
});
type Filters = z.infer<typeof filterSchema>;

const CANDIDATE_POOL = 200;

function investorCard(u: Prisma.UserGetPayload<{ include: typeof investorInclude }>, c: Compatibility | null | undefined) {
  const ip = u.investorProfile;
  return {
    kind: 'INVESTOR' as const,
    userId: u.id,
    fullName: u.fullName,
    avatarUrl: u.avatarUrl,
    coverUrl: u.coverUrl,
    headline: u.headline,
    bio: u.bio,
    location: u.location,
    isDemo: u.isDemo,
    verified: ip?.verificationStatus === 'VERIFIED',
    lastActiveAt: u.showOnlineStatus ? u.lastActiveAt : null,
    investor: {
      firmName: ip?.firmName ?? null,
      investorType: ip?.investorType ?? null,
      yearsExperience: ip?.yearsExperience ?? null,
      minInvestment: num(ip?.minInvestment),
      maxInvestment: num(ip?.maxInvestment),
      currency: ip?.currency ?? 'INR',
      preferredStages: (ip?.preferredStages as string[] | null) ?? [],
      industries: ip?.industries.map((i) => ({ slug: i.industry.slug, name: i.industry.name })) ?? [],
      portfolioCompanies: ((ip?.portfolioCompanies as string[] | null) ?? []).slice(0, 4),
      thesis: ip?.thesis ?? null,
    },
    compatibility: compatDto(c),
  };
}

function startupCard(u: Prisma.UserGetPayload<{ include: typeof founderInclude }>, c: Compatibility | null | undefined) {
  const s = u.startups[0];
  const fin = s.financialsVisibility === 'PUBLIC';
  const m = s.metrics[0];
  return {
    kind: 'STARTUP' as const,
    userId: u.id,
    fullName: u.fullName,
    avatarUrl: u.avatarUrl,
    headline: u.headline,
    location: u.location,
    isDemo: u.isDemo,
    verified: s.verificationStatus === 'VERIFIED',
    lastActiveAt: u.showOnlineStatus ? u.lastActiveAt : null,
    startup: {
      id: s.id,
      name: s.name,
      logoUrl: s.logoUrl,
      coverUrl: s.coverUrl,
      tagline: s.tagline,
      description: s.description,
      industries: s.industries.map((i) => ({ slug: i.industry.slug, name: i.industry.name })),
      stage: s.stage,
      fundingRequired: num(s.fundingRequired),
      currency: s.currency,
      productStatus: s.productStatus,
      teamSize: s.teamSize,
      headquarters: s.headquarters,
      traction: fin && m ? { activeCustomers: m.activeCustomers, mrr: num(m.mrr), revenueGrowthPct: num(m.revenueGrowthPct), verified: m.verified } : null,
      assessment: s.assessments[0] && s.assessments[0].status === 'COMPLETED' ? { score: s.assessments[0].overallScore, stars: s.assessments[0].stars } : null,
    },
    compatibility: compatDto(c),
  };
}

function compatDto(c: Compatibility | null | undefined) {
  if (c === undefined) return { available: false, score: null, reasons: [], breakdown: null };
  if (c === null) return { available: false, score: null, reasons: [], breakdown: null };
  return { available: true, score: c.score, eligible: c.eligible, reasons: c.reasons, breakdown: c.breakdown, matchedIndustries: c.matchedIndustries, matchedStages: c.matchedStages };
}

async function excludedIds(userId: string, includeSwiped: boolean) {
  const [blocked, swiped] = await Promise.all([
    blockedIds(userId),
    includeSwiped ? prisma.swipe.findMany({ where: { actorId: userId }, select: { targetUserId: true } }) : Promise.resolve([]),
  ]);
  return [userId, ...blocked, ...swiped.map((s) => s.targetUserId)];
}

const baseUser = (exclude: string[], f: Filters): Prisma.UserWhereInput => ({
  id: { notIn: exclude },
  status: 'ACTIVE',
  discoverable: true,
  profileCompleted: true,
  ...(f.location ? { location: { contains: f.location } } : {}),
  ...(f.activeWithinDays ? { lastActiveAt: { gte: new Date(Date.now() - f.activeWithinDays * 86400_000) } } : {}),
});

/** Candidate investors for a founder, with server-side filtering. */
async function investorCandidates(exclude: string[], f: Filters, onlyIds?: string[]) {
  const ip: Prisma.InvestorProfileWhereInput = {};
  if (f.industries?.length) ip.industries = { some: { industry: { slug: { in: f.industries } } } };
  if (f.investorTypes?.length) ip.investorType = { in: f.investorTypes };
  if (f.verifiedOnly) ip.verificationStatus = 'VERIFIED';
  // Investment-range overlap with the requested amount window.
  if (f.minAmount !== undefined) ip.maxInvestment = { gte: f.minAmount };
  if (f.maxAmount !== undefined) ip.minInvestment = { lte: f.maxAmount };
  const rows = await prisma.user.findMany({
    where: { ...baseUser(exclude, f), role: 'INVESTOR', investorProfile: { is: ip }, ...(onlyIds ? { id: { in: onlyIds, notIn: exclude } } : {}) },
    include: investorInclude,
    orderBy: [{ lastActiveAt: 'desc' }, { id: 'asc' }],
    take: CANDIDATE_POOL,
  });
  // JSON array filter for stages applied in memory (MySQL JSON containment via Prisma is limited).
  return f.stages?.length ? rows.filter((u) => ((u.investorProfile?.preferredStages as string[] | null) ?? []).some((s) => f.stages!.includes(s as any))) : rows;
}

/** Candidate founders (with a published startup) for an investor or mentor. */
async function founderCandidates(exclude: string[], f: Filters, onlyIds?: string[]) {
  const s: Prisma.StartupWhereInput = { status: 'PUBLISHED' };
  if (f.industries?.length) s.industries = { some: { industry: { slug: { in: f.industries } } } };
  if (f.stages?.length) s.stage = { in: f.stages };
  if (f.productStatus?.length) s.productStatus = { in: f.productStatus };
  if (f.verifiedOnly) s.verificationStatus = 'VERIFIED';
  if (f.minAmount !== undefined || f.maxAmount !== undefined) s.fundingRequired = { gte: f.minAmount, lte: f.maxAmount };
  const rows = await prisma.user.findMany({
    where: { ...baseUser(exclude, f), role: 'FOUNDER', startups: { some: s }, ...(onlyIds ? { id: { in: onlyIds, notIn: exclude } } : {}) },
    include: founderInclude,
    orderBy: [{ lastActiveAt: 'desc' }, { id: 'asc' }],
    take: CANDIDATE_POOL,
  });
  if (f.minRevenue === undefined && f.maxRevenue === undefined) return rows;
  // Revenue filter only considers publicly visible metrics (confidential data is never used to filter).
  return rows.filter((u) => {
    const st = u.startups[0];
    const mrr = st.financialsVisibility === 'PUBLIC' ? num(st.metrics[0]?.mrr) : null;
    if (mrr === null) return false;
    return (f.minRevenue === undefined || mrr >= f.minRevenue) && (f.maxRevenue === undefined || mrr <= f.maxRevenue);
  });
}

discoveryRouter.get(
  '/',
  ah(async (req, res) => {
    const q = query(
      req,
      filterSchema.extend({
        mode: z.enum(['recommended', 'recent', 'shortlisted']).default('recommended'),
        cursor: z.coerce.number().int().min(0).default(0),
        limit: z.coerce.number().int().min(1).max(30).default(10),
      }),
    );
    const viewer = await prisma.user.findUniqueOrThrow({ where: { id: me(req).id } });
    if (!viewer.role) throw new AppError(400, 'ROLE_REQUIRED', 'Select a role first');
    if (!viewer.profileCompleted) throw new AppError(400, 'PROFILE_INCOMPLETE', 'Publish your profile to start discovering');
    await prisma.user.update({ where: { id: viewer.id }, data: { lastActiveAt: new Date() } });

    const shortlistIds =
      q.mode === 'shortlisted' ? (await prisma.shortlist.findMany({ where: { ownerId: viewer.id }, select: { targetUserId: true } })).map((s) => s.targetUserId) : undefined;
    const exclude = await excludedIds(viewer.id, q.mode !== 'shortlisted');

    let cards: Array<ReturnType<typeof investorCard> | ReturnType<typeof startupCard>> = [];
    let scoringAvailable = true;

    if (viewer.role === 'FOUNDER') {
      const me_ = await prisma.user.findUniqueOrThrow({ where: { id: viewer.id }, include: founderInclude });
      const sf = toStartupFeatures(me_);
      const candidates = await investorCandidates(exclude, q, shortlistIds);
      const scores = sf ? await scorePairs(candidates.map((c) => ({ investor: toInvestorPrefs(c), startup: sf }))) : null;
      scoringAvailable = scores !== null;
      cards = candidates.map((c) => investorCard(c, scores && sf ? scores.get(`${c.id}:${sf.id}`) ?? null : null));
    } else {
      const candidates = await founderCandidates(exclude, q, shortlistIds);
      let scores = null;
      if (viewer.role === 'INVESTOR') {
        const me_ = await prisma.user.findUniqueOrThrow({ where: { id: viewer.id }, include: investorInclude });
        const prefs = toInvestorPrefs(me_);
        scores = await scorePairs(candidates.map((c) => ({ investor: prefs, startup: toStartupFeatures(c)! })));
        scoringAvailable = scores !== null;
      }
      cards = candidates.map((c) => startupCard(c, scores ? scores.get(`${viewer.id}:${c.startups[0].id}`) ?? null : null));
    }

    if (q.minCompatibility !== undefined && scoringAvailable) cards = cards.filter((c) => (c.compatibility.score ?? 0) >= q.minCompatibility!);
    if (q.mode === 'recommended' && scoringAvailable) {
      cards.sort((a, b) => (b.compatibility.score ?? -1) - (a.compatibility.score ?? -1));
    }
    const page = cards.slice(q.cursor, q.cursor + q.limit);
    const next = q.cursor + q.limit < cards.length ? String(q.cursor + q.limit) : null;

    if (q.mode === 'recommended' && q.cursor === 0 && scoringAvailable && page.length) {
      await prisma.recommendationHistory.createMany({
        data: page.slice(0, 10).map((c) => ({ userId: viewer.id, targetUserId: c.userId, score: c.compatibility.score ?? 0, reasons: c.compatibility.reasons })),
      });
    }
    return ok(res, { items: page, nextCursor: next, total: cards.length, scoringAvailable });
  }),
);

discoveryRouter.get(
  '/recommendations',
  ah(async (req, res) => {
    const rows = await prisma.recommendationHistory.findMany({ where: { userId: me(req).id }, orderBy: { createdAt: 'desc' }, take: 20 });
    return ok(res, rows);
  }),
);

discoveryRouter.get(
  '/preferences',
  ah(async (req, res) => {
    const p = await prisma.discoveryPreference.findUnique({ where: { userId: me(req).id } });
    return ok(res, p?.filters ?? {});
  }),
);

discoveryRouter.put(
  '/preferences',
  ah(async (req, res) => {
    const filters = body(req, filterSchema);
    await prisma.discoveryPreference.upsert({
      where: { userId: me(req).id },
      create: { userId: me(req).id, filters: filters as Prisma.InputJsonValue },
      update: { filters: filters as Prisma.InputJsonValue },
    });
    return ok(res, filters, 'Filters saved');
  }),
);

import type { Prisma, Role } from '@prisma/client';
import { prisma } from '../../services/prisma';
import { aiPost } from '../../services/aiClient';
import { notify } from '../../services/notifier';
import { pair } from '../../services/safety';
import { num } from '../../utilities/http';
import { logger } from '../../utilities/logger';

// ── Compatibility (delegated to the Python matchmaking engine) ──

export interface InvestorPrefs {
  id: string;
  industries: string[];
  stages: string[];
  minInvestment: number | null;
  maxInvestment: number | null;
  currency: string;
  thesis: string | null;
  geographies: string[];
  location: string | null;
}
export interface StartupFeatures {
  id: string;
  industries: string[];
  stage: string | null;
  fundingRequired: number | null;
  currency: string;
  text: string;
  location: string | null;
}
export interface Compatibility {
  investorId: string;
  startupId: string;
  score: number;
  eligible: boolean;
  breakdown: Record<string, number>;
  reasons: string[];
  matchedIndustries: string[];
  matchedStages: string[];
}

export const investorInclude = { investorProfile: { include: { industries: { include: { industry: true } } } } } satisfies Prisma.UserInclude;
export const founderInclude = {
  startups: { take: 1, include: { industries: { include: { industry: true } }, metrics: { orderBy: { recordedAt: 'desc' as const }, take: 1 }, assessments: { orderBy: { createdAt: 'desc' as const }, take: 1, select: { overallScore: true, stars: true, status: true } } } },
} satisfies Prisma.UserInclude;

export function toInvestorPrefs(u: Prisma.UserGetPayload<{ include: typeof investorInclude }>): InvestorPrefs {
  const ip = u.investorProfile;
  return {
    id: u.id,
    industries: ip?.industries.map((i) => i.industry.slug) ?? [],
    stages: (ip?.preferredStages as string[] | null) ?? [],
    minInvestment: num(ip?.minInvestment),
    maxInvestment: num(ip?.maxInvestment),
    currency: ip?.currency ?? 'INR',
    thesis: ip?.thesis ?? null,
    geographies: (ip?.preferredGeographies as string[] | null) ?? [],
    location: u.location,
  };
}

export function toStartupFeatures(u: Prisma.UserGetPayload<{ include: typeof founderInclude }>): StartupFeatures | null {
  const s = u.startups[0];
  if (!s) return null;
  return {
    id: s.id,
    industries: s.industries.map((i) => i.industry.slug),
    stage: s.stage,
    fundingRequired: num(s.fundingRequired),
    currency: s.currency,
    text: [s.tagline, s.description, s.problem, s.solution, s.targetMarket].filter(Boolean).join('\n').slice(0, 4000),
    location: s.headquarters ?? u.location,
  };
}

/** Scores pairs via the AI service. Returns null when the AI service is unavailable (never fabricated). */
export async function scorePairs(pairs: { investor: InvestorPrefs; startup: StartupFeatures }[]): Promise<Map<string, Compatibility> | null> {
  if (!pairs.length) return new Map();
  try {
    const r = await aiPost<{ results: Compatibility[] }>('/internal/compatibility/batch', { pairs }, 10_000);
    return new Map(r.results.map((c) => [`${c.investorId}:${c.startupId}`, c]));
  } catch (err) {
    logger.warn({ err }, 'Compatibility scoring unavailable');
    return null;
  }
}

export async function compatibilityBetween(founderId: string, investorId: string): Promise<Compatibility | null> {
  const [f, i] = await Promise.all([
    prisma.user.findUnique({ where: { id: founderId }, include: founderInclude }),
    prisma.user.findUnique({ where: { id: investorId }, include: investorInclude }),
  ]);
  const sf = f && toStartupFeatures(f);
  if (!sf || !i) return null;
  const m = await scorePairs([{ investor: toInvestorPrefs(i), startup: sf }]);
  return m?.get(`${i.id}:${sf.id}`) ?? null;
}

const PIPELINE_ORDER = ['DISCOVERED', 'SHORTLISTED', 'MATCHED', 'INITIAL_MEETING', 'DUE_DILIGENCE', 'UNDER_EVALUATION', 'INVESTMENT_INTEREST', 'CLOSED', 'PASSED'] as const;

/** Advances (never regresses) an investor's pipeline entry for a startup. */
export async function advancePipeline(tx: Prisma.TransactionClient, investorId: string, startupId: string, stage: 'SHORTLISTED' | 'MATCHED' | 'DISCOVERED') {
  const existing = await tx.investmentPipeline.findUnique({ where: { investorId_startupId: { investorId, startupId } } });
  if (!existing) return tx.investmentPipeline.create({ data: { investorId, startupId, stage } });
  if (existing.stage === 'PASSED' || existing.stage === 'CLOSED') return existing;
  if (PIPELINE_ORDER.indexOf(existing.stage) < PIPELINE_ORDER.indexOf(stage)) {
    return tx.investmentPipeline.update({ where: { id: existing.id }, data: { stage } });
  }
  return existing;
}

export function founderAndInvestor(a: { id: string; role: Role | null }, b: { id: string; role: Role | null }) {
  if (a.role === 'FOUNDER' && b.role === 'INVESTOR') return { founderId: a.id, investorId: b.id };
  if (b.role === 'FOUNDER' && a.role === 'INVESTOR') return { founderId: b.id, investorId: a.id };
  return null;
}

/**
 * Creates (or re-activates) the unique match between two users plus its conversation,
 * inside the caller's transaction. Returns { match, created }.
 */
export async function createMatchTx(
  tx: Prisma.TransactionClient,
  a: { id: string; role: Role | null },
  b: { id: string; role: Role | null },
  source: 'SWIPE' | 'CONNECTION_REQUEST',
  compat: Compatibility | null,
) {
  const [userAId, userBId] = pair(a.id, b.id);
  const existing = await tx.match.findUnique({ where: { userAId_userBId: { userAId, userBId } }, include: { conversation: true } });
  if (existing?.status === 'ACTIVE') return { match: existing, created: false };
  const fi = founderAndInvestor(a, b);
  const startup = fi ? await tx.startup.findFirst({ where: { ownerId: fi.founderId }, select: { id: true } }) : null;
  const data = {
    source,
    status: 'ACTIVE' as const,
    startupId: startup?.id ?? null,
    compatibility: compat?.score ?? null,
    reasons: (compat?.reasons ?? []) as Prisma.InputJsonValue,
    unmatchedAt: null,
    unmatchedById: null,
  };
  const match = existing
    ? await tx.match.update({ where: { id: existing.id }, data, include: { conversation: true } })
    : await tx.match.create({ data: { userAId, userBId, ...data }, include: { conversation: true } });
  if (!match.conversation) {
    await tx.conversation.create({
      data: { matchId: match.id, members: { create: [{ userId: userAId }, { userId: userBId }] } },
    });
  }
  if (fi && startup) await advancePipeline(tx, fi.investorId, startup.id, 'MATCHED');
  const full = await tx.match.findUniqueOrThrow({ where: { id: match.id }, include: { conversation: true } });
  return { match: full, created: true };
}

export async function announceMatch(matchId: string, a: { id: string; fullName: string }, b: { id: string; fullName: string }, conversationId?: string) {
  const data = { matchId, ...(conversationId ? { conversationId } : {}), route: `/matches/${matchId}` };
  await Promise.all([
    notify(a.id, 'MATCH', "It's a Match!", `You and ${b.fullName} are now connected.`, data),
    notify(b.id, 'MATCH', "It's a Match!", `You and ${a.fullName} are now connected.`, data),
  ]);
}

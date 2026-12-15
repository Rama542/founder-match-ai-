import { Router } from 'express';
import type { Prisma } from '@prisma/client';
import { z } from 'zod';
import { env } from '../../config/env';
import { authenticate, me, requireRole } from '../../middleware/authenticate';
import { aiLimiter } from '../../middleware/rateLimit';
import { body, idParam } from '../../middleware/validate';
import { aiPost } from '../../services/aiClient';
import { notify } from '../../services/notifier';
import { prisma } from '../../services/prisma';
import { blockedIds } from '../../services/safety';
import { AppError, Errors, ah, num, ok } from '../../utilities/http';
import { accessLevel, canSee } from '../profiles/profile.service';
import { founderInclude, investorInclude, scorePairs, toInvestorPrefs, toStartupFeatures } from '../matches/match.service';

export const aiRouter = Router();
aiRouter.use(authenticate);

interface EngineCategory {
  key: string;
  label: string;
  score: number;
  maxScore: number;
  rationale: string;
  evidence: unknown[];
}
interface EngineResult {
  status: 'COMPLETED' | 'INSUFFICIENT_DATA';
  overallScore: number | null;
  stars: number | null;
  label: string | null;
  evidenceCompleteness: number;
  confidence: string;
  categories: EngineCategory[];
  strengths: string[];
  weaknesses: string[];
  risks: string[];
  missingInformation: string[];
  recommendations: string[];
  suggestedInvestorTypes: string[];
  rubricVersion: string;
  engine: string;
}

const assessmentInclude = { details: { orderBy: { maxScore: 'desc' } }, startup: { select: { id: true, name: true, ownerId: true, status: true, financialsVisibility: true } } } satisfies Prisma.AiAssessmentInclude;
type AssessmentFull = Prisma.AiAssessmentGetPayload<{ include: typeof assessmentInclude }>;

/** Full detail for owner / authorised viewers; redacted (numbers only) when financials are confidential. */
function assessmentDto(a: AssessmentFull, full: boolean) {
  return {
    id: a.id,
    startupId: a.startupId,
    startupName: a.startup.name,
    status: a.status,
    overallScore: a.overallScore,
    stars: a.stars,
    label: a.label,
    evidenceCompleteness: a.evidenceCompleteness,
    confidence: a.confidence,
    rubricVersion: a.rubricVersion,
    engine: a.engine,
    createdAt: a.createdAt,
    categories: a.details.map((d) => ({ key: d.category, label: d.label, score: Number(d.score), maxScore: d.maxScore, rationale: full ? d.rationale : null, evidence: full ? d.evidence : [] })),
    strengths: full ? a.strengths : [],
    weaknesses: full ? a.weaknesses : [],
    risks: full ? a.risks : [],
    missingInformation: full ? a.missingInformation : [],
    recommendations: full ? a.recommendations : [],
    suggestedInvestorTypes: a.suggestedInvestorTypes,
    redacted: !full,
    disclaimer: 'This assessment applies a transparent heuristic rubric to the information provided. It is not a prediction of startup success or investment advice.',
  };
}

async function viewAccess(viewerId: string, startup: { ownerId: string; status: string; financialsVisibility: any }) {
  if (startup.ownerId === viewerId) return { allowed: true, full: true };
  if (startup.status !== 'PUBLISHED' || (await blockedIds(viewerId)).includes(startup.ownerId)) return { allowed: false, full: false };
  return { allowed: true, full: canSee(startup.financialsVisibility, await accessLevel(viewerId, startup.ownerId)) };
}

aiRouter.post(
  '/assessments',
  requireRole('FOUNDER'),
  aiLimiter,
  ah(async (req, res) => {
    const { startupId } = body(req, z.object({ startupId: z.string().max(64) }));
    const uid = me(req).id;
    const s = await prisma.startup.findUnique({
      where: { id: startupId },
      include: { industries: { include: { industry: true } }, metrics: { orderBy: { recordedAt: 'desc' }, take: 1 }, documents: true, owner: { include: { founderProfile: true } } },
    });
    if (!s) throw Errors.notFound('Startup');
    if (s.ownerId !== uid) throw Errors.forbidden('Only the founder can request an assessment');
    const m = s.metrics[0];
    // The rubric engine runs inside our own AI service (no external provider), so no third-party consent is needed.
    const result = await aiPost<EngineResult>('/internal/assessments', {
      startup: {
        name: s.name, tagline: s.tagline, description: s.description, industries: s.industries.map((i) => i.industry.slug), stage: s.stage,
        productStatus: s.productStatus, foundedAt: s.foundedAt?.toISOString() ?? null, teamSize: s.teamSize, headquarters: s.headquarters,
        problem: s.problem, solution: s.solution, targetMarket: s.targetMarket, targetCustomers: s.targetCustomers, usp: s.usp,
        competitors: s.competitors, businessModel: s.businessModel, revenueModel: s.revenueModel, fundingRequired: num(s.fundingRequired),
        fundingRaised: num(s.fundingRaised), currency: s.currency, website: s.website, demoVideoUrl: s.demoVideoUrl,
        hasPitchDeck: s.documents.some((d) => d.kind === 'PITCH_DECK'),
        productImageCount: s.documents.filter((d) => d.kind === 'PRODUCT_IMAGE' || d.kind === 'SCREENSHOT').length,
        founderIntro: s.founderIntro,
      },
      metrics: m
        ? { mrr: num(m.mrr), arr: num(m.arr), activeCustomers: m.activeCustomers, customerGrowthPct: num(m.customerGrowthPct), revenueGrowthPct: num(m.revenueGrowthPct), monthlyExpenses: num(m.monthlyExpenses), runwayMonths: m.runwayMonths, retentionPct: num(m.retentionPct), verified: m.verified }
        : null,
      founder: {
        headline: s.owner.headline, experience: s.owner.founderProfile?.experience ?? null, education: s.owner.founderProfile?.education ?? null,
        skills: (s.owner.founderProfile?.skills as string[] | null) ?? [], linkedinUrl: s.owner.linkedinUrl,
      },
      verification: { startupVerified: s.verificationStatus === 'VERIFIED', metricsVerified: Boolean(m?.verified) },
    });
    const a = await prisma.aiAssessment.create({
      data: {
        startupId: s.id, requestedById: uid, status: result.status, overallScore: result.overallScore, stars: result.stars, label: result.label,
        evidenceCompleteness: Math.round(result.evidenceCompleteness), confidence: result.confidence,
        strengths: result.strengths, weaknesses: result.weaknesses, risks: result.risks, missingInformation: result.missingInformation,
        recommendations: result.recommendations, suggestedInvestorTypes: result.suggestedInvestorTypes, rubricVersion: result.rubricVersion, engine: result.engine,
        details: { create: result.categories.map((c) => ({ category: c.key, label: c.label, score: c.score, maxScore: c.maxScore, rationale: c.rationale, evidence: c.evidence as Prisma.InputJsonValue })) },
      },
      include: assessmentInclude,
    });
    await prisma.startup.update({ where: { id: s.id }, data: { latestScore: result.overallScore } });
    await notify(uid, 'ASSESSMENT_COMPLETE', 'AI assessment ready', result.status === 'COMPLETED' ? `${s.name} scored ${result.overallScore}/100 on the rubric.` : `More information is needed to assess ${s.name}.`, { assessmentId: a.id, route: '/ai/dashboard' });
    return ok(res, assessmentDto(a, true), 'Assessment completed', 201);
  }),
);

aiRouter.get(
  '/assessments/:id',
  ah(async (req, res) => {
    const a = await prisma.aiAssessment.findUnique({ where: { id: idParam(req) }, include: assessmentInclude });
    if (!a) throw Errors.notFound('Assessment');
    const acc = await viewAccess(me(req).id, a.startup);
    if (!acc.allowed) throw Errors.notFound('Assessment');
    return ok(res, assessmentDto(a, acc.full));
  }),
);

aiRouter.get(
  '/startups/:id/history',
  ah(async (req, res) => {
    const s = await prisma.startup.findUnique({ where: { id: idParam(req) } });
    if (!s) throw Errors.notFound('Startup');
    const acc = await viewAccess(me(req).id, s);
    if (!acc.allowed) throw Errors.notFound('Startup');
    const rows = await prisma.aiAssessment.findMany({ where: { startupId: s.id }, include: assessmentInclude, orderBy: { createdAt: 'desc' }, take: 50 });
    return ok(res, rows.map((a) => assessmentDto(a, acc.full)));
  }),
);

/** Investors whose stated preferences align with the founder's startup (owner only). */
aiRouter.get(
  '/startups/:id/investor-recommendations',
  requireRole('FOUNDER'),
  ah(async (req, res) => {
    const uid = me(req).id;
    const owner = await prisma.user.findUniqueOrThrow({ where: { id: uid }, include: founderInclude });
    const sf = toStartupFeatures(owner);
    if (!sf || sf.id !== idParam(req)) throw Errors.notFound('Startup');
    const blocked = await blockedIds(uid);
    const investors = await prisma.user.findMany({
      where: { role: 'INVESTOR', status: 'ACTIVE', profileCompleted: true, discoverable: true, id: { notIn: [uid, ...blocked] } },
      include: investorInclude,
      take: 200,
    });
    const scores = await scorePairs(investors.map((i) => ({ investor: toInvestorPrefs(i), startup: sf })));
    if (!scores) throw Errors.unavailable('Compatibility scoring is currently unavailable');
    const ranked = investors
      .map((i) => ({ i, c: scores.get(`${i.id}:${sf.id}`) }))
      .filter((x) => x.c?.eligible)
      .sort((a, b) => b.c!.score - a.c!.score)
      .slice(0, 10)
      .map(({ i, c }, idx) => ({
        rank: idx + 1, userId: i.id, fullName: i.fullName, avatarUrl: i.avatarUrl, headline: i.headline, isDemo: i.isDemo,
        firmName: i.investorProfile?.firmName, investorType: i.investorProfile?.investorType, score: c!.score, reasons: c!.reasons, breakdown: c!.breakdown,
      }));
    return ok(res, { items: ranked, disclaimer: 'Compatibility reflects stated preferences only and does not guarantee investor interest.' });
  }),
);

// ─────────────── AI pitch assistant ───────────────

aiRouter.get(
  '/status',
  ah(async (_req, res) => {
    try {
      const r = await fetch(`${env.AI_SERVICE_URL}/health`, { signal: AbortSignal.timeout(3000) });
      const j: any = await r.json();
      return ok(res, { available: r.ok, assistantConfigured: Boolean(j.assistantProvider), assistantProvider: j.assistantProvider ?? null, rubricVersion: j.rubricVersion });
    } catch {
      return ok(res, { available: false, assistantConfigured: false, assistantProvider: null, rubricVersion: null });
    }
  }),
);

aiRouter.get(
  '/conversations',
  ah(async (req, res) =>
    ok(res, await prisma.aiConversation.findMany({ where: { userId: me(req).id }, orderBy: { updatedAt: 'desc' }, take: 50, select: { id: true, title: true, updatedAt: true, createdAt: true } })),
  ),
);

async function ownConversation(id: string, uid: string) {
  const c = await prisma.aiConversation.findUnique({ where: { id }, include: { messages: { orderBy: { createdAt: 'asc' } } } });
  if (!c || c.userId !== uid) throw Errors.notFound('Conversation');
  return c;
}

aiRouter.get('/conversations/:id', ah(async (req, res) => ok(res, await ownConversation(idParam(req), me(req).id))));

aiRouter.delete(
  '/conversations/:id',
  ah(async (req, res) => {
    const c = await ownConversation(idParam(req), me(req).id);
    await prisma.aiConversation.delete({ where: { id: c.id } });
    return ok(res, null, 'Conversation deleted');
  }),
);

aiRouter.delete(
  '/conversations',
  ah(async (req, res) => {
    await prisma.aiConversation.deleteMany({ where: { userId: me(req).id } });
    return ok(res, null, 'All conversations cleared');
  }),
);

async function startupContext(uid: string) {
  const s = await prisma.startup.findFirst({
    where: { ownerId: uid },
    include: { industries: { include: { industry: true } }, metrics: { orderBy: { recordedAt: 'desc' }, take: 1 }, assessments: { orderBy: { createdAt: 'desc' }, take: 1 } },
  });
  if (!s) return null;
  const m = s.metrics[0];
  const a = s.assessments[0];
  return [
    `Startup: ${s.name} — ${s.tagline ?? ''}`,
    `Industries: ${s.industries.map((i) => i.industry.name).join(', ')}; Stage: ${s.stage ?? 'unknown'}; Product: ${s.productStatus ?? 'unknown'}`,
    `Problem: ${s.problem ?? 'n/a'}`, `Solution: ${s.solution ?? 'n/a'}`, `Target market: ${s.targetMarket ?? 'n/a'}`,
    `Business model: ${s.businessModel ?? 'n/a'}; Revenue model: ${s.revenueModel ?? 'n/a'}`,
    `Funding required: ${num(s.fundingRequired) ?? 'n/a'} ${s.currency}`,
    m ? `Metrics (founder-reported${m.verified ? ', verified' : ''}): MRR ${num(m.mrr) ?? 'n/a'}, customers ${m.activeCustomers ?? 'n/a'}, revenue growth ${num(m.revenueGrowthPct) ?? 'n/a'}%, runway ${m.runwayMonths ?? 'n/a'} months` : 'Metrics: not provided',
    a ? `Latest rubric assessment: ${a.overallScore ?? 'insufficient data'}/100. Weaknesses: ${(a.weaknesses as string[]).join('; ')}. Missing: ${(a.missingInformation as string[]).join('; ')}` : 'No assessment yet',
  ].join('\n');
}

async function runAssistant(uid: string, conversationId: string, includeContext: boolean, replaceMessageId?: string) {
  const history = await prisma.aiMessage.findMany({
    where: { conversationId, ...(replaceMessageId ? { id: { not: replaceMessageId } } : {}) },
    orderBy: { createdAt: 'desc' },
    take: 20,
  });
  const context = includeContext ? await startupContext(uid) : null;
  const r = await aiPost<{ reply: string; provider: string; model: string }>(
    '/internal/assistant/chat',
    { messages: history.reverse().map((m) => ({ role: m.role, content: m.content })), context },
    60_000,
  );
  return prisma.$transaction(async (tx) => {
    if (replaceMessageId) await tx.aiMessage.delete({ where: { id: replaceMessageId } });
    const msg = await tx.aiMessage.create({ data: { conversationId, role: 'assistant', content: r.reply, provider: `${r.provider}:${r.model}` } });
    await tx.aiConversation.update({ where: { id: conversationId }, data: { updatedAt: new Date() } });
    return msg;
  });
}

aiRouter.post(
  '/pitch-assistant',
  aiLimiter,
  ah(async (req, res) => {
    const input = body(
      req,
      z.object({ conversationId: z.string().max(64).optional(), message: z.string().trim().min(1).max(4000), includeStartupContext: z.boolean().default(false) }),
    );
    const uid = me(req).id;
    const user = await prisma.user.findUniqueOrThrow({ where: { id: uid } });
    if (input.includeStartupContext && !user.aiProcessingConsent) {
      throw new AppError(412, 'CONSENT_REQUIRED', 'Allow AI processing of your startup data in Settings → Privacy to include it.');
    }
    const conv = input.conversationId
      ? await ownConversation(input.conversationId, uid)
      : await prisma.aiConversation.create({ data: { userId: uid, title: input.message.slice(0, 60) } });
    const userMsg = await prisma.aiMessage.create({ data: { conversationId: conv.id, role: 'user', content: input.message } });
    try {
      const reply = await runAssistant(uid, conv.id, input.includeStartupContext);
      return ok(res, { conversationId: conv.id, userMessage: userMsg, reply });
    } catch (e) {
      // Keep the user's message so it can be retried; report the honest error.
      if (e instanceof AppError) {
        const details = e.details && typeof e.details === 'object' && !Array.isArray(e.details) ? e.details : {};
        throw new AppError(e.status, e.code, e.message, { ...details, conversationId: conv.id });
      }
      throw e;
    }
  }),
);

aiRouter.post(
  '/conversations/:id/regenerate',
  aiLimiter,
  ah(async (req, res) => {
    const uid = me(req).id;
    const c = await ownConversation(idParam(req), uid);
    const { includeStartupContext } = body(req, z.object({ includeStartupContext: z.boolean().default(false) }));
    if (includeStartupContext && !(await prisma.user.findUniqueOrThrow({ where: { id: uid } })).aiProcessingConsent) {
      throw new AppError(412, 'CONSENT_REQUIRED', 'Allow AI processing of your startup data in Settings → Privacy to include it.');
    }
    const last = c.messages[c.messages.length - 1];
    if (!last) throw Errors.badRequest('Nothing to regenerate');
    const reply = await runAssistant(uid, c.id, includeStartupContext, last.role === 'assistant' ? last.id : undefined);
    return ok(res, { conversationId: c.id, reply });
  }),
);

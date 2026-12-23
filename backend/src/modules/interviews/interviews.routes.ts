import { Router } from 'express';
import type { Prisma } from '@prisma/client';
import { z } from 'zod';
import { authenticate, me, requireRole } from '../../middleware/authenticate';
import { interviewLimiter } from '../../middleware/rateLimit';
import { body, idParam } from '../../middleware/validate';
import { aiPost } from '../../services/aiClient';
import { notify } from '../../services/notifier';
import { prisma } from '../../services/prisma';
import { Errors, ah, ok } from '../../utilities/http';
import { recomputeCompletion } from '../profiles/profile.service';

/**
 * AI founder interview. The interviewer (question bank, adaptive follow-ups, scoring) runs in the
 * AI service; this module owns persistence, ownership and applying answers to the startup profile.
 */
export const interviewsRouter = Router();
interviewsRouter.use(authenticate, requireRole('FOUNDER'));

interface Turn {
  topic: string;
  question: string;
  hint?: string;
  label?: string;
  answer: string | null;
  followUp: boolean;
  skipped: boolean;
  answeredAt?: string;
}
interface NextQuestion { topic: string; label: string; text: string; hint: string; followUp: boolean }
interface NextResponse { done: boolean; question: NextQuestion | null; answeredTopics: number; totalTopics: number }
interface Report { overallScore: number; label: string; engine: string; [k: string]: unknown }

/** Interview answers that map onto startup profile text fields (topic → field). */
const PROFILE_FIELDS: Record<string, 'problem' | 'targetCustomers' | 'solution' | 'targetMarket' | 'businessModel' | 'competitors' | 'founderIntro'> = {
  problem: 'problem',
  customer: 'targetCustomers',
  solution: 'solution',
  market: 'targetMarket',
  business_model: 'businessModel',
  competition: 'competitors',
  team: 'founderIntro',
};

const engineTurns = (turns: Turn[]) =>
  turns.map((t) => ({ topic: t.topic, question: t.question, answer: t.answer, followUp: t.followUp, skipped: t.skipped }));

function pending(turns: Turn[]) {
  const last = turns[turns.length - 1];
  return last && last.answer === null && !last.skipped ? last : null;
}

function dto(i: { id: string; status: string; turns: Prisma.JsonValue; report: Prisma.JsonValue; overallScore: number | null; engine: string | null; appliedAt: Date | null; createdAt: Date; completedAt: Date | null }, progress?: { answeredTopics: number; totalTopics: number }) {
  const turns = (i.turns as unknown as Turn[]) ?? [];
  const topics = new Set(turns.filter((t) => t.answer !== null || t.skipped).map((t) => t.topic));
  const current = pending(turns);
  return {
    id: i.id,
    status: i.status,
    turns,
    currentQuestion: current ? { topic: current.topic, label: current.label ?? current.topic, text: current.question, hint: current.hint ?? '', followUp: current.followUp } : null,
    // A pending follow-up's topic already has an answer, so count completed topics conservatively.
    answeredTopics: progress?.answeredTopics ?? (current ? [...topics].filter((t) => t !== current.topic).length : topics.size),
    totalTopics: progress?.totalTopics ?? 9,
    report: i.report,
    overallScore: i.overallScore,
    engine: i.engine,
    appliedAt: i.appliedAt,
    createdAt: i.createdAt,
    completedAt: i.completedAt,
    applicableFields: Object.keys(PROFILE_FIELDS).filter((k) => turns.some((t) => t.topic === k && t.answer)),
  };
}

async function owned(req: Parameters<typeof me>[0]) {
  const i = await prisma.founderInterview.findUnique({ where: { id: idParam(req) } });
  if (!i || i.userId !== me(req).id) throw Errors.notFound('Interview');
  return i;
}

function asTurn(q: NextQuestion): Turn {
  return { topic: q.topic, label: q.label, question: q.text, hint: q.hint, followUp: q.followUp, answer: null, skipped: false };
}

interviewsRouter.post(
  '/',
  interviewLimiter,
  ah(async (req, res) => {
    const uid = me(req).id;
    // Resume instead of piling up abandoned interviews.
    const open = await prisma.founderInterview.findFirst({ where: { userId: uid, status: 'IN_PROGRESS' }, orderBy: { createdAt: 'desc' } });
    if (open) return ok(res, dto(open), 'Interview resumed');
    const next = await aiPost<NextResponse>('/internal/interview/next', { turns: [] });
    if (!next.question) throw Errors.unavailable('The interviewer returned no question');
    const i = await prisma.founderInterview.create({ data: { userId: uid, turns: [asTurn(next.question)] as unknown as Prisma.InputJsonValue } });
    return ok(res, dto(i, next), 'Interview started', 201);
  }),
);

interviewsRouter.get(
  '/',
  ah(async (req, res) => {
    const rows = await prisma.founderInterview.findMany({ where: { userId: me(req).id }, orderBy: { createdAt: 'desc' }, take: 50 });
    return ok(res, rows.map((r) => ({ id: r.id, status: r.status, overallScore: r.overallScore, label: (r.report as Report | null)?.label ?? null, createdAt: r.createdAt, completedAt: r.completedAt, appliedAt: r.appliedAt })));
  }),
);

interviewsRouter.get('/:id', ah(async (req, res) => ok(res, dto(await owned(req)))));

interviewsRouter.post(
  '/:id/answer',
  interviewLimiter,
  ah(async (req, res) => {
    const { answer, skip } = body(req, z.object({ answer: z.string().trim().max(5000).optional(), skip: z.boolean().optional() }));
    if (!skip && !answer) throw Errors.badRequest('Write an answer, or skip the question');
    const i = await owned(req);
    if (i.status !== 'IN_PROGRESS') throw Errors.conflict('This interview is already complete', 'INTERVIEW_COMPLETE');
    const turns = (i.turns as unknown as Turn[]).slice();
    const current = pending(turns);
    if (!current) throw Errors.conflict('There is no open question', 'NO_OPEN_QUESTION');
    current.answer = skip ? null : answer!;
    current.skipped = Boolean(skip);
    current.answeredAt = new Date().toISOString();

    const next = await aiPost<NextResponse>('/internal/interview/next', { turns: engineTurns(turns) });
    if (next.question) {
      turns.push(asTurn(next.question));
      const saved = await prisma.founderInterview.update({ where: { id: i.id }, data: { turns: turns as unknown as Prisma.InputJsonValue } });
      return ok(res, dto(saved, next));
    }
    const report = await aiPost<Report>('/internal/interview/report', { turns: engineTurns(turns) });
    const saved = await prisma.founderInterview.update({
      where: { id: i.id },
      data: { turns: turns as unknown as Prisma.InputJsonValue, status: 'COMPLETED', report: report as unknown as Prisma.InputJsonValue, overallScore: report.overallScore, engine: report.engine, completedAt: new Date() },
    });
    await notify(me(req).id, 'ASSESSMENT_COMPLETE', 'Interview report ready', `You scored ${report.overallScore}/100 on interview clarity (${report.label}).`, { interviewId: i.id, route: `/ai/interview/${i.id}` });
    return ok(res, dto(saved, next), 'Interview complete');
  }),
);

interviewsRouter.post(
  '/:id/apply',
  ah(async (req, res) => {
    const { topics } = body(req, z.object({ topics: z.array(z.enum(Object.keys(PROFILE_FIELDS) as [string, ...string[]])).min(1).max(7) }));
    const i = await owned(req);
    if (i.status !== 'COMPLETED') throw Errors.conflict('Finish the interview first', 'INTERVIEW_IN_PROGRESS');
    const startup = await prisma.startup.findFirst({ where: { ownerId: me(req).id }, orderBy: { createdAt: 'asc' } });
    if (!startup) throw Errors.conflict('Create your startup profile first', 'NO_STARTUP');
    const turns = i.turns as unknown as Turn[];
    const data: Partial<Record<(typeof PROFILE_FIELDS)[string], string>> = {};
    for (const topic of topics) {
      const text = turns.filter((t) => t.topic === topic && t.answer).map((t) => t.answer!.trim()).join('\n\n');
      if (text) data[PROFILE_FIELDS[topic]] = text.slice(0, 10_000);
    }
    if (!Object.keys(data).length) throw Errors.badRequest('None of those questions were answered');
    await prisma.startup.update({ where: { id: startup.id }, data });
    await prisma.founderInterview.update({ where: { id: i.id }, data: { appliedAt: new Date() } });
    await recomputeCompletion(me(req).id);
    return ok(res, { startupId: startup.id, updatedFields: Object.keys(data) }, 'Startup profile updated from your interview');
  }),
);

interviewsRouter.delete(
  '/:id',
  ah(async (req, res) => {
    const i = await owned(req);
    await prisma.founderInterview.delete({ where: { id: i.id } });
    return ok(res, { deleted: true }, 'Interview deleted');
  }),
);

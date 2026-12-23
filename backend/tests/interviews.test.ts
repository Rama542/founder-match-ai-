import { afterEach, beforeAll, beforeEach, describe, expect, it, vi } from 'vitest';
import { prisma } from '../src/services/prisma';
import { api, ensureIndustries, founder, investor } from './helpers';

beforeAll(ensureIndustries);

/**
 * Stand-in for the AI service's interviewer (its own logic is covered by ai-service/tests/test_interview.py):
 * two topics, "problem" then "customer", and a vague first problem answer earns one follow-up.
 */
function fakeInterviewer() {
  return vi.fn(async (url: string | URL, init?: RequestInit) => {
    const path = String(url);
    const turns = JSON.parse(String(init?.body ?? '{}')).turns as { topic: string; answer: string | null; followUp: boolean; skipped: boolean }[];
    const json = (body: unknown) => new Response(JSON.stringify(body), { status: 200, headers: { 'content-type': 'application/json' } });
    if (path.endsWith('/internal/interview/report')) {
      return json({ overallScore: 72, label: 'Solid', summary: 'ok', topics: [], strengths: [], improvements: [], engine: 'structured-interviewer-1.0', disclaimer: 'x' });
    }
    const q = (topic: string, text: string, followUp = false) => json({ done: false, answeredTopics: 0, totalTopics: 2, question: { topic, label: topic, text, hint: 'hint', followUp } });
    const problem = turns.filter((t) => t.topic === 'problem');
    if (!problem.length) return q('problem', 'What problem are you solving?');
    if (problem.length === 1 && !problem[0].skipped && (problem[0].answer ?? '').length < 20) return q('problem', 'Put numbers on it?', true);
    if (!turns.some((t) => t.topic === 'customer')) return q('customer', 'Who is your customer?');
    return json({ done: true, question: null, answeredTopics: 2, totalTopics: 2 });
  });
}

beforeEach(() => vi.stubGlobal('fetch', fakeInterviewer()));
afterEach(() => vi.unstubAllGlobals());

describe('AI founder interview', () => {
  it('is founder-only', async () => {
    const i = await investor();
    await api().post('/api/v1/interviews').set(i.auth).expect(403);
  });

  it('runs the interview: questions, follow-up, skip, report, notification', async () => {
    const f = await founder();
    const start = await api().post('/api/v1/interviews').set(f.auth).expect(201);
    const id = start.body.data.id as string;
    expect(start.body.data.currentQuestion).toMatchObject({ topic: 'problem', followUp: false });

    // Starting again resumes the open interview instead of creating a second one.
    const again = await api().post('/api/v1/interviews').set(f.auth).expect(200);
    expect(again.body.data.id).toBe(id);

    await api().post(`/api/v1/interviews/${id}/answer`).set(f.auth).send({ answer: '   ' }).expect(400);

    const vague = await api().post(`/api/v1/interviews/${id}/answer`).set(f.auth).send({ answer: 'Farming is hard.' }).expect(200);
    expect(vague.body.data.currentQuestion).toMatchObject({ topic: 'problem', followUp: true });

    const detailed = await api().post(`/api/v1/interviews/${id}/answer`).set(f.auth).send({ answer: 'Farmers lose 20-30% of yield to crop disease.' }).expect(200);
    expect(detailed.body.data.currentQuestion.topic).toBe('customer');

    const done = await api().post(`/api/v1/interviews/${id}/answer`).set(f.auth).send({ skip: true }).expect(200);
    expect(done.body.data).toMatchObject({ status: 'COMPLETED', overallScore: 72, currentQuestion: null });
    expect(done.body.data.turns).toHaveLength(3);
    expect(done.body.data.turns[2]).toMatchObject({ topic: 'customer', skipped: true, answer: null });
    expect(done.body.data.report.label).toBe('Solid');

    await api().post(`/api/v1/interviews/${id}/answer`).set(f.auth).send({ answer: 'more' }).expect(409);
    const note = await prisma.notification.findFirst({ where: { userId: f.id, title: 'Interview report ready' } });
    expect(note?.body).toContain('72/100');

    const list = await api().get('/api/v1/interviews').set(f.auth).expect(200);
    expect(list.body.data[0]).toMatchObject({ id, status: 'COMPLETED', overallScore: 72, label: 'Solid' });
  });

  it('keeps interviews private to their founder', async () => {
    const f = await founder();
    const other = await founder();
    const id = (await api().post('/api/v1/interviews').set(f.auth).expect(201)).body.data.id;
    await api().get(`/api/v1/interviews/${id}`).set(other.auth).expect(404);
    await api().post(`/api/v1/interviews/${id}/answer`).set(other.auth).send({ answer: 'hijack attempt here' }).expect(404);
    await api().delete(`/api/v1/interviews/${id}`).set(other.auth).expect(404);
    await api().delete(`/api/v1/interviews/${id}`).set(f.auth).expect(200);
    await api().get(`/api/v1/interviews/${id}`).set(f.auth).expect(404);
  });

  it('applies answers to the startup profile only after completion', async () => {
    const f = await founder();
    const id = (await api().post('/api/v1/interviews').set(f.auth).expect(201)).body.data.id;
    await api().post(`/api/v1/interviews/${id}/apply`).set(f.auth).send({ topics: ['problem'] }).expect(409);

    await api().post(`/api/v1/interviews/${id}/answer`).set(f.auth).send({ answer: 'Farmers lose 20-30% of yield to crop disease.' }).expect(200);
    await api().post(`/api/v1/interviews/${id}/answer`).set(f.auth).send({ answer: 'Farmer producer organisations in Maharashtra.' }).expect(200);

    await api().post(`/api/v1/interviews/${id}/apply`).set(f.auth).send({ topics: ['bogus'] }).expect(400);
    const applied = await api().post(`/api/v1/interviews/${id}/apply`).set(f.auth).send({ topics: ['problem', 'customer'] }).expect(200);
    expect(applied.body.data.updatedFields.sort()).toEqual(['problem', 'targetCustomers']);
    const s = await prisma.startup.findUniqueOrThrow({ where: { id: f.startupId } });
    expect(s.problem).toBe('Farmers lose 20-30% of yield to crop disease.');
    expect(s.targetCustomers).toBe('Farmer producer organisations in Maharashtra.');
    const row = await prisma.founderInterview.findUniqueOrThrow({ where: { id } });
    expect(row.appliedAt).not.toBeNull();
  });
});

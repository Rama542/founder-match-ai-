import request from 'supertest';
import { createApp } from '../src/app';
import { prisma } from '../src/services/prisma';
import { INDUSTRIES } from '../src/modules/profiles/profile.service';

export const app = createApp();
export const api = () => request(app);
let n = 0;
const uniq = () => `${Date.now().toString(36)}${(n++).toString(36)}`;

export async function ensureIndustries() {
  for (const [slug, name] of INDUSTRIES) await prisma.industry.upsert({ where: { slug }, create: { slug, name }, update: {} });
}

export interface TestUser {
  id: string;
  email: string;
  token: string;
  refreshToken: string;
  auth: { Authorization: string };
}

export async function register(name = 'Test User'): Promise<TestUser & { password: string }> {
  const email = `u${uniq()}@test.dev`;
  const password = 'Password123';
  const r = await api().post('/api/v1/auth/register').send({ fullName: name, email, password, acceptTerms: true }).expect(201);
  const t = r.body.data.tokens;
  return { id: r.body.data.user.id, email, password, token: t.accessToken, refreshToken: t.refreshToken, auth: { Authorization: `Bearer ${t.accessToken}` } };
}

/** Registers, picks a role, fills the minimum profile and publishes it. */
export async function founder(opts: { stage?: string; industries?: string[] } = {}) {
  const u = await register('Fiona Founder');
  await api().post('/api/v1/profiles/me/role').set(u.auth).send({ role: 'FOUNDER' }).expect(200);
  await api().patch('/api/v1/profiles/me').set(u.auth).send({ headline: 'Founder', location: 'Pune, India' }).expect(200);
  const s = await api()
    .post('/api/v1/startups')
    .set(u.auth)
    .send({ name: `Startup ${uniq()}`, description: 'We help farmers detect crop disease early.', industries: opts.industries ?? ['agritech', 'ai'], stage: opts.stage ?? 'SEED', fundingRequired: 5000000, financialsVisibility: 'MATCHES_ONLY', metrics: { mrr: 100000, activeCustomers: 50 } })
    .expect(201);
  await api().post('/api/v1/profiles/me/publish').set(u.auth).expect(200);
  return { ...u, startupId: s.body.data.id as string };
}

export async function investor(opts: { stages?: string[]; industries?: string[] } = {}) {
  const u = await register('Ivan Investor');
  await api().post('/api/v1/profiles/me/role').set(u.auth).send({ role: 'INVESTOR' }).expect(200);
  await api().patch('/api/v1/profiles/me').set(u.auth).send({ headline: 'Partner' }).expect(200);
  await api()
    .patch('/api/v1/profiles/me/investor')
    .set(u.auth)
    .send({ investorType: 'VENTURE_CAPITAL', industries: opts.industries ?? ['agritech', 'ai'], preferredStages: opts.stages ?? ['SEED'], minInvestment: 1000000, maxInvestment: 20000000 })
    .expect(200);
  await api().post('/api/v1/profiles/me/publish').set(u.auth).expect(200);
  return u;
}

/** Pages through every discovery result so tests don't depend on how much data earlier runs left behind. */
export async function discoverAll(auth: { Authorization: string }, query: Record<string, string | number> = {}) {
  const items: any[] = [];
  let cursor: string | null = '0';
  let body: any;
  while (cursor !== null) {
    const r = await api().get('/api/v1/discovery').set(auth).query({ mode: 'recent', limit: 30, ...query, cursor }).expect(200);
    body = r.body.data;
    items.push(...body.items);
    cursor = body.nextCursor;
  }
  return { items, scoringAvailable: body.scoringAvailable as boolean };
}

export async function matchPair() {
  const f = await founder();
  const i = await investor();
  await api().post('/api/v1/swipes').set(f.auth).send({ targetUserId: i.id, direction: 'INTERESTED' }).expect(201);
  const r = await api().post('/api/v1/swipes').set(i.auth).send({ targetUserId: f.id, direction: 'INTERESTED' }).expect(201);
  return { f, i, matchId: r.body.data.match.id as string, conversationId: r.body.data.match.conversationId as string };
}

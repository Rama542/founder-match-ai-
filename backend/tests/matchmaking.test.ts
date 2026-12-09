import { beforeAll, describe, expect, it } from 'vitest';
import { prisma } from '../src/services/prisma';
import { api, discoverAll, ensureIndustries, founder, investor, matchPair, register } from './helpers';

beforeAll(ensureIndustries);

describe('roles & profiles', () => {
  it('requires a role and a published profile before discovery', async () => {
    const u = await register();
    expect((await api().get('/api/v1/discovery').set(u.auth)).body.error.code).toBe('ROLE_REQUIRED');
    await api().post('/api/v1/profiles/me/role').set(u.auth).send({ role: 'FOUNDER' }).expect(200);
    expect((await api().get('/api/v1/discovery').set(u.auth)).body.error.code).toBe('PROFILE_INCOMPLETE');
    const pub = await api().post('/api/v1/profiles/me/publish').set(u.auth);
    expect(pub.status).toBe(400);
    expect(pub.body.error.details.missing).toContain('startup');
  });

  it('enforces role permissions on the server', async () => {
    const i = await investor();
    expect((await api().post('/api/v1/startups').set(i.auth).send({ name: 'Nope' })).status).toBe(403);
    const f = await founder();
    expect((await api().get('/api/v1/pipeline').set(f.auth)).status).toBe(403);
    expect((await api().get('/api/v1/admin/stats').set(f.auth)).status).toBe(403);
  });

  it('prevents editing another founder’s startup', async () => {
    const a = await founder();
    const b = await founder();
    expect((await api().patch(`/api/v1/startups/${a.startupId}`).set(b.auth).send({ name: 'Hijack' })).status).toBe(403);
  });
});

describe('discovery', () => {
  it('shows founders to investors and applies server-side filters', async () => {
    const f = await founder({ stage: 'SEED' });
    const i = await investor();
    const all = await discoverAll(i.auth);
    expect(all.items.some((c: any) => c.userId === f.id)).toBe(true);
    // AI service is unreachable in tests → compatibility is reported unavailable, never fabricated.
    expect(all.scoringAvailable).toBe(false);
    const filtered = await discoverAll(i.auth, { stages: 'SERIES_A' });
    expect(filtered.items.some((c: any) => c.userId === f.id)).toBe(false);
  });

  it('new members appear on the first page of "Recently Active"', async () => {
    const f = await founder();
    const i = await investor();
    const r = await api().get('/api/v1/discovery').set(i.auth).query({ mode: 'recent', limit: 10 }).expect(200);
    expect(r.body.data.items.some((c: any) => c.userId === f.id)).toBe(true);
  });

  it('hides confidential financials in discovery cards', async () => {
    const f = await founder();
    const i = await investor();
    const card = (await discoverAll(i.auth)).items.find((c: any) => c.userId === f.id);
    expect(card.startup.traction).toBeNull(); // MATCHES_ONLY metrics are not exposed before a match
  });
});

describe('mutual matching', () => {
  it('persists swipes and creates exactly one match + conversation on mutual interest', async () => {
    const f = await founder();
    const i = await investor();
    const s1 = await api().post('/api/v1/swipes').set(f.auth).send({ targetUserId: i.id, direction: 'INTERESTED' }).expect(201);
    expect(s1.body.data.matched).toBe(false);
    expect(await prisma.swipe.count({ where: { actorId: f.id, targetUserId: i.id } })).toBe(1);
    const s2 = await api().post('/api/v1/swipes').set(i.auth).send({ targetUserId: f.id, direction: 'INTERESTED' }).expect(201);
    expect(s2.body.data.matched).toBe(true);
    expect(s2.body.data.match.conversationId).toBeTruthy();
    // Idempotent repeat swipe does not create duplicates.
    const again = await api().post('/api/v1/swipes').set(i.auth).send({ targetUserId: f.id, direction: 'INTERESTED' });
    expect(again.body.data.idempotent).toBe(true);
    const pairs = await prisma.match.count({ where: { OR: [{ userAId: f.id, userBId: i.id }, { userAId: i.id, userBId: f.id }] } });
    expect(pairs).toBe(1);
    // Both users are notified; investor pipeline advanced to MATCHED.
    expect(await prisma.notification.count({ where: { type: 'MATCH', userId: { in: [f.id, i.id] } } })).toBe(2);
    expect((await prisma.investmentPipeline.findFirstOrThrow({ where: { investorId: i.id, startupId: f.startupId } })).stage).toBe('MATCHED');
  });

  it('does not match on PASS and supports undo', async () => {
    const f = await founder();
    const i = await investor();
    await api().post('/api/v1/swipes').set(f.auth).send({ targetUserId: i.id, direction: 'PASS' }).expect(201);
    await api().post('/api/v1/swipes/undo').set(f.auth).expect(200);
    expect(await prisma.swipe.count({ where: { actorId: f.id } })).toBe(0);
  });

  it('blocks matching between founders (incompatible roles)', async () => {
    const a = await founder();
    const b = await founder();
    expect((await api().post('/api/v1/swipes').set(a.auth).send({ targetUserId: b.id, direction: 'INTERESTED' })).status).toBe(400);
  });

  it('reveals confidential financials only after matching', async () => {
    const { f, i } = await matchPair();
    const r = await api().get(`/api/v1/startups/${f.startupId}`).set(i.auth).expect(200);
    expect(r.body.data.financialsHidden).toBe(false);
    expect(r.body.data.metrics.activeCustomers).toBe(50);
    const stranger = await investor();
    const s = await api().get(`/api/v1/startups/${f.startupId}`).set(stranger.auth).expect(200);
    expect(s.body.data.financialsHidden).toBe(true);
    expect(s.body.data.metrics).toBeNull();
  });

  it('unmatching removes the conversation from the inbox and prevents messaging', async () => {
    const { f, matchId, conversationId } = await matchPair();
    await api().delete(`/api/v1/matches/${matchId}`).set(f.auth).expect(200);
    const r = await api().post(`/api/v1/conversations/${conversationId}/messages`).set(f.auth).send({ clientId: 'abcdefgh1', body: 'hi' });
    expect(r.status).toBe(403);
  });
});

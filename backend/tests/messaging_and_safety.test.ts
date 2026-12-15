import { afterEach, beforeAll, describe, expect, it, vi } from 'vitest';
import { prisma } from '../src/services/prisma';
import { api, discoverAll, ensureIndustries, founder, investor, matchPair } from './helpers';

beforeAll(ensureIndustries);
afterEach(() => vi.unstubAllGlobals());

const aiResponse = (status: number, body: unknown) =>
  new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } });

// 1×1 PNG and a minimal PDF for upload tests.
const PNG = Buffer.from('89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c4890000000d49444154789c6300010000050001a5f645400000000049454e44ae426082', 'hex');
const PDF = Buffer.from('%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF');

describe('messaging', () => {
  it('persists messages between matched users, de-duplicates retries and tracks unread/read', async () => {
    const { f, i, conversationId } = await matchPair();
    const m1 = await api().post(`/api/v1/conversations/${conversationId}/messages`).set(f.auth).send({ clientId: 'client-0001', body: 'Hello investor' }).expect(201);
    const retry = await api().post(`/api/v1/conversations/${conversationId}/messages`).set(f.auth).send({ clientId: 'client-0001', body: 'Hello investor' }).expect(200);
    expect(retry.body.data.id).toBe(m1.body.data.id);
    expect(await prisma.message.count({ where: { conversationId } })).toBe(1);

    const unread = await api().get('/api/v1/conversations/unread-count').set(i.auth).expect(200);
    expect(unread.body.data.byConversation[conversationId]).toBe(1);
    await api().post(`/api/v1/conversations/${conversationId}/read`).set(i.auth).expect(200);
    const after = await api().get('/api/v1/conversations/unread-count').set(i.auth);
    expect(after.body.data.byConversation[conversationId]).toBe(0);
    const history = await api().get(`/api/v1/conversations/${conversationId}/messages`).set(f.auth).expect(200);
    expect(history.body.data.items[0].readAt).toBeTruthy();
  });

  it('rejects messages from users who are not members of the conversation', async () => {
    const { conversationId } = await matchPair();
    const outsider = await investor();
    const r = await api().post(`/api/v1/conversations/${conversationId}/messages`).set(outsider.auth).send({ clientId: 'client-0002', body: 'spam' });
    expect(r.status).toBe(404);
    expect((await api().get(`/api/v1/conversations/${conversationId}/messages`).set(outsider.auth)).status).toBe(404);
  });

  it('shares attachments only with conversation members', async () => {
    const { f, i, conversationId } = await matchPair();
    const up = await api().post('/api/v1/uploads').query({ purpose: 'chat' }).set(f.auth).attach('file', PDF, 'deck.pdf').expect(201);
    expect(up.body.data.visibility).toBe('PRIVATE');
    await api().post(`/api/v1/conversations/${conversationId}/messages`).set(f.auth).send({ clientId: 'client-0003', body: '', attachmentUploadIds: [up.body.data.id] }).expect(201);
    await api().get(`/api/v1/uploads/${up.body.data.id}/url`).set(i.auth).expect(200);
    const outsider = await investor();
    expect((await api().get(`/api/v1/uploads/${up.body.data.id}/url`).set(outsider.auth)).status).toBe(404);
  });
});

describe('file security', () => {
  it('validates the real file type, not the extension', async () => {
    const f = await founder();
    const fake = await api().post('/api/v1/uploads').query({ purpose: 'avatar' }).set(f.auth).attach('file', Buffer.from('<script>alert(1)</script>'), 'evil.png');
    expect(fake.status).toBe(400);
    const pdfAsAvatar = await api().post('/api/v1/uploads').query({ purpose: 'avatar' }).set(f.auth).attach('file', PDF, 'x.png');
    expect(pdfAsAvatar.status).toBe(400);
    await api().post('/api/v1/uploads').query({ purpose: 'avatar' }).set(f.auth).attach('file', PNG, 'me.png').expect(201);
  });

  it('protects private pitch decks: signed URLs only for authorised viewers, tampered links rejected', async () => {
    const f = await founder();
    const up = await api().post('/api/v1/uploads').query({ purpose: 'pitch_deck' }).set(f.auth).attach('file', PDF, 'deck.pdf').expect(201);
    await api().post(`/api/v1/startups/${f.startupId}/documents`).set(f.auth).send({ uploadId: up.body.data.id, kind: 'PITCH_DECK', visibility: 'MATCHES_ONLY' }).expect(201);
    const stranger = await investor();
    const view = await api().get(`/api/v1/startups/${f.startupId}`).set(stranger.auth).expect(200);
    expect(view.body.data.documents.find((d: any) => d.kind === 'PITCH_DECK')).toBeUndefined();
    expect(view.body.data.pitchDeckHidden).toBe(true);
    const signed = new URL(up.body.data.url);
    await api().get(signed.pathname + signed.search).expect(200);
    signed.searchParams.set('s', 'tampered');
    await api().get(signed.pathname + signed.search).expect(403);
  });
});

describe('blocking & reporting', () => {
  it('blocked users disappear from discovery and cannot message', async () => {
    const { f, i, conversationId } = await matchPair();
    await api().post('/api/v1/blocks').set(i.auth).send({ userId: f.id }).expect(200);
    const r = await api().post(`/api/v1/conversations/${conversationId}/messages`).set(f.auth).send({ clientId: 'client-0004', body: 'still there?' });
    expect(r.status).toBe(403);
    const d = await discoverAll(i.auth);
    expect(d.items.some((c: any) => c.userId === f.id)).toBe(false);
    expect((await api().get(`/api/v1/profiles/${f.id}`).set(i.auth)).status).toBe(404);
  });

  it('accepts reports and auto-hides heavily reported posts', async () => {
    const author = await founder();
    const post = await api().post('/api/v1/posts').set(author.auth).send({ body: 'Questionable post' }).expect(201);
    for (let k = 0; k < 3; k++) {
      const r = await investor();
      await api().post('/api/v1/reports').set(r.auth).send({ targetType: 'POST', targetId: post.body.data.id, reason: 'SPAM' }).expect(201);
    }
    expect((await prisma.post.findUniqueOrThrow({ where: { id: post.body.data.id } })).status).toBe('HIDDEN');
  });
});

describe('meetings & pipeline permissions', () => {
  it('only matches can schedule meetings; conflicts are rejected', async () => {
    const { f, i } = await matchPair();
    const stranger = await investor();
    const when = new Date(Date.now() + 2 * 86400_000).toISOString();
    expect((await api().post('/api/v1/meetings').set(stranger.auth).send({ inviteeId: f.id, title: 'Intro call', startsAt: when, durationMinutes: 30, timezone: 'Asia/Kolkata' })).status).toBe(403);
    const m = await api().post('/api/v1/meetings').set(i.auth).send({ inviteeId: f.id, title: 'Intro call', startsAt: when, durationMinutes: 60, timezone: 'Asia/Kolkata' }).expect(201);
    expect((await api().post(`/api/v1/meetings/${m.body.data.id}/accept`).set(i.auth)).status).toBe(403); // organizer can't accept own request
    await api().post(`/api/v1/meetings/${m.body.data.id}/accept`).set(f.auth).expect(200);
    // Overlaps the accepted 60-minute meeting → rejected at request time.
    const clash = await api().post('/api/v1/meetings').set(i.auth).send({ inviteeId: f.id, title: 'Second', startsAt: new Date(Date.parse(when) + 30 * 60_000).toISOString(), durationMinutes: 30, timezone: 'Asia/Kolkata' });
    expect(clash.status).toBe(409);
    expect(clash.body.error.code).toBe('MEETING_CONFLICT');
    // A non-overlapping slot is fine.
    await api().post('/api/v1/meetings').set(i.auth).send({ inviteeId: f.id, title: 'Follow-up', startsAt: new Date(Date.parse(when) + 3 * 3600_000).toISOString(), durationMinutes: 30, timezone: 'Asia/Kolkata' }).expect(201);
  });

  it('keeps investor pipeline notes private', async () => {
    const { f, i } = await matchPair();
    const list = await api().get('/api/v1/pipeline').set(i.auth).expect(200);
    const entry = list.body.data.find((e: any) => e.startup.id === f.startupId);
    await api().post(`/api/v1/pipeline/${entry.id}/notes`).set(i.auth).send({ body: 'Strong team, check churn' }).expect(201);
    expect((await api().get(`/api/v1/pipeline/${entry.id}/notes`).set(f.auth)).status).toBe(403); // founders: role denied
    const other = await investor();
    expect((await api().get(`/api/v1/pipeline/${entry.id}/notes`).set(other.auth)).status).toBe(404); // other investors: not found
  });
});

describe('community', () => {
  it('supports posts, idempotent likes, comments and author-only edits', async () => {
    const a = await founder();
    const b = await investor();
    const p = await api().post('/api/v1/posts').set(a.auth).send({ body: 'We launched!', category: 'PRODUCT_LAUNCH' }).expect(201);
    const id = p.body.data.id;
    await api().post(`/api/v1/posts/${id}/like`).set(b.auth).expect(200);
    const dup = await api().post(`/api/v1/posts/${id}/like`).set(b.auth).expect(200);
    expect(dup.body.data.likeCount).toBe(1);
    await api().post(`/api/v1/posts/${id}/comments`).set(b.auth).send({ body: 'Congrats!' }).expect(201);
    const view = await api().get(`/api/v1/posts/${id}`).set(b.auth).expect(200);
    expect(view.body.data).toMatchObject({ likeCount: 1, commentCount: 1, likedByMe: true });
    expect((await api().patch(`/api/v1/posts/${id}`).set(b.auth).send({ body: 'hacked' })).status).toBe(403);
    await api().patch(`/api/v1/posts/${id}`).set(a.auth).send({ body: 'We launched v2!' }).expect(200);
    await api().delete(`/api/v1/posts/${id}`).set(a.auth).expect(200);
    expect((await api().get(`/api/v1/posts/${id}`).set(b.auth)).status).toBe(404);
  });
});

describe('AI endpoints', () => {
  it('reports the assessment service as unavailable instead of fabricating a score', async () => {
    const f = await founder();
    const r = await api().post('/api/v1/ai/assessments').set(f.auth).send({ startupId: f.startupId });
    expect(r.status).toBe(503);
    expect(await prisma.aiAssessment.count({ where: { startupId: f.startupId } })).toBe(0);
  });

  it('requires consent before sending startup data to an external AI provider', async () => {
    const f = await founder();
    const r = await api().post('/api/v1/ai/pitch-assistant').set(f.auth).send({ message: 'Review my pitch', includeStartupContext: true });
    expect(r.status).toBe(412);
    expect(r.body.error.code).toBe('CONSENT_REQUIRED');
  });

  it('returns the owned conversation ID after a first-message provider failure', async () => {
    const f = await founder();
    const other = await founder();
    vi.stubGlobal('fetch', vi.fn().mockResolvedValue(aiResponse(502, {
      detail: { code: 'AI_PROVIDER_ERROR', message: 'The provider failed' },
    })));

    const failed = await api().post('/api/v1/ai/pitch-assistant').set(f.auth).send({ message: 'Review my pitch' });
    expect(failed.status).toBe(503);
    const conversationId = failed.body.error.details.conversationId as string;
    const conversation = await prisma.aiConversation.findUniqueOrThrow({ where: { id: conversationId }, include: { messages: true } });
    expect(conversation.userId).toBe(f.id);
    expect(conversation.messages.map((m) => m.content)).toEqual(['Review my pitch']);
    await api().get(`/api/v1/ai/conversations/${conversationId}`).set(other.auth).expect(404);
    await api().get(`/api/v1/ai/conversations/${conversationId}`).set(f.auth).expect(200);
  });

  it('keeps a saved answer when regeneration fails and replaces it only after provider success', async () => {
    const f = await founder();
    const provider = vi.fn<typeof fetch>()
      .mockResolvedValueOnce(aiResponse(200, { reply: 'Original answer', provider: 'openai', model: 'test' }))
      .mockResolvedValueOnce(aiResponse(502, { detail: { code: 'AI_PROVIDER_ERROR', message: 'The provider failed' } }))
      .mockResolvedValueOnce(aiResponse(200, { reply: 'Replacement answer', provider: 'openai', model: 'test' }));
    vi.stubGlobal('fetch', provider);

    const sent = await api().post('/api/v1/ai/pitch-assistant').set(f.auth).send({ message: 'Review my pitch' }).expect(200);
    const conversationId = sent.body.data.conversationId as string;
    const oldReplyId = sent.body.data.reply.id as string;

    await api().post(`/api/v1/ai/conversations/${conversationId}/regenerate`).set(f.auth).send({}).expect(503);
    const afterFailure = await prisma.aiMessage.findMany({ where: { conversationId }, orderBy: { createdAt: 'asc' } });
    expect(afterFailure.map((m) => m.id)).toContain(oldReplyId);
    expect(afterFailure.filter((m) => m.role === 'assistant').map((m) => m.content)).toEqual(['Original answer']);
    const failedPrompt = JSON.parse(String(provider.mock.calls[1]?.[1]?.body));
    expect(failedPrompt.messages).toEqual([{ role: 'user', content: 'Review my pitch' }]);

    await api().post(`/api/v1/ai/conversations/${conversationId}/regenerate`).set(f.auth).send({}).expect(200);
    const afterSuccess = await prisma.aiMessage.findMany({ where: { conversationId }, orderBy: { createdAt: 'asc' } });
    expect(afterSuccess.map((m) => m.id)).not.toContain(oldReplyId);
    expect(afterSuccess.filter((m) => m.role === 'assistant').map((m) => m.content)).toEqual(['Replacement answer']);
    const successfulPrompt = JSON.parse(String(provider.mock.calls[2]?.[1]?.body));
    expect(successfulPrompt.messages).toEqual([{ role: 'user', content: 'Review my pitch' }]);
  });

  it('only the founder can request an assessment of their startup', async () => {
    const f = await founder();
    const other = await founder();
    expect((await api().post('/api/v1/ai/assessments').set(other.auth).send({ startupId: f.startupId })).status).toBe(403);
  });
});

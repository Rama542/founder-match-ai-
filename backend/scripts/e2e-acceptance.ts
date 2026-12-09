/**
 * End-to-end acceptance run against the LIVE stack (API :3000 + MySQL + AI service).
 * Mirrors spec §50: founder, investor, communication, community and security journeys.
 *
 *   npx tsx scripts/e2e-acceptance.ts
 *
 * Creates three fresh users (e2e-*@test.dev) each run and deletes them at the end (set E2E_KEEP_DATA=1 to keep them). Prints PASS/FAIL per criterion; exit code 1 on any failure.
 */
import { io, type Socket } from 'socket.io-client';

const BASE = process.env.E2E_API ?? 'http://127.0.0.1:3000';
const API = `${BASE}/api/v1`;
const results: { journey: string; step: string; ok: boolean; info?: string }[] = [];
let journey = '';

function check(step: string, ok: boolean, info = '') {
  results.push({ journey, step, ok, info });
  console.log(`${ok ? 'PASS' : 'FAIL'}  [${journey}] ${step}${info ? `  — ${info}` : ''}`);
}

async function call(method: string, path: string, token?: string, body?: unknown, extra: Record<string, string> = {}) {
  const isForm = body instanceof FormData;
  const res = await fetch(API + path, {
    method,
    headers: { ...(isForm ? {} : { 'content-type': 'application/json' }), ...(token ? { authorization: `Bearer ${token}` } : {}), ...extra },
    body: body === undefined ? undefined : isForm ? body : JSON.stringify(body),
  });
  const json: any = await res.json().catch(() => ({}));
  return { status: res.status, body: json, data: json.data };
}

const PNG = Buffer.from('89504e470d0a1a0a0000000d49484452000000010000000108060000001f15c4890000000d49444154789c6300010000050001a5f645400000000049454e44ae426082', 'hex');
const PDF = Buffer.from('%PDF-1.4\n1 0 obj<<>>endobj\ntrailer<<>>\n%%EOF');
const upload = (token: string, purpose: string, buf: Buffer, name: string, type: string) => {
  const fd = new FormData();
  fd.append('file', new Blob([new Uint8Array(buf)], { type }), name);
  return call('POST', `/uploads?purpose=${purpose}`, token, fd);
};
const waitFor = <T>(socket: Socket, event: string, pred: (d: any) => boolean = () => true, ms = 8000) =>
  new Promise<T>((resolve, reject) => {
    const t = setTimeout(() => reject(new Error(`timeout waiting for ${event}`)), ms);
    const h = (d: any) => {
      if (pred(d)) {
        clearTimeout(t);
        socket.off(event, h);
        resolve(d);
      }
    };
    socket.on(event, h);
  });

const tag = Date.now().toString(36);
const pw = 'Password123';

/** Deletes this run's users through the real account-deletion API (cascades their startups, posts, matches,
 *  uploads...), so repeated runs don't leave test startups in the demo discovery deck. */
async function cleanup() {
  if (process.env.E2E_KEEP_DATA) return;
  for (const kind of ['founder', 'investor', 'out']) {
    const login = await call('POST', '/auth/login', undefined, { email: `e2e-${kind}-${tag}@test.dev`, password: pw }).catch(() => null);
    const token = login?.data?.tokens?.accessToken;
    if (token) await call('DELETE', '/auth/account', token, { password: pw, confirm: 'DELETE' }).catch(() => null);
  }
}

async function main() {

  // ───────────────────────── Founder journey ─────────────────────────
  journey = 'Founder';
  const fEmail = `e2e-founder-${tag}@test.dev`;
  const reg = await call('POST', '/auth/register', undefined, { fullName: 'Asha Founder', email: fEmail, password: pw, acceptTerms: true });
  check('3. registers', reg.status === 201);
  const code = reg.data?.dev?.verificationCode;
  const ver = await call('POST', '/auth/verify-email', undefined, { email: fEmail, code });
  check('4. verifies email with OTP', ver.status === 200);
  const login = await call('POST', '/auth/login', undefined, { email: fEmail, password: pw });
  check('5. logs in', login.status === 200 && !!login.data.tokens.accessToken);
  let F = login.data.tokens.accessToken as string;
  const founderId = login.data.user.id as string;
  await call('POST', '/profiles/me/role', F, { role: 'FOUNDER' });
  const avatar = await upload(F, 'avatar', PNG, 'me.png', 'image/png');
  const basics = await call('PATCH', '/profiles/me', F, { headline: 'Founder & CEO, KisanLens', location: 'Pune, India', bio: 'Building for farmers.', avatarUrl: avatar.data?.url });
  await call('PATCH', '/profiles/me/founder', F, { experience: '6 years leading agritech operations and building ML products for rural users.', education: 'B.Tech', skills: ['ML', 'Sales', 'Agronomy'] });
  check('6. completes founder profile', basics.status === 200 && avatar.status === 201);
  const logo = await upload(F, 'logo', PNG, 'logo.png', 'image/png');
  const st = await call('POST', '/startups', F, {
    name: `KisanLens ${tag}`, tagline: 'AI crop health for smallholders', logoUrl: logo.data?.url,
    description: 'KisanLens detects crop disease from smartphone photos and recommends treatment in local languages.',
    industries: ['agritech', 'ai'], stage: 'SEED', productStatus: 'LAUNCHED', teamSize: 7, headquarters: 'Pune, India',
    problem: 'Smallholder farmers lose 20-30% of yield to undetected crop disease; agronomist visits cost ₹2,000 and are rare in villages.',
    solution: 'A vernacular app that diagnoses 40 crop diseases from a photo and sends weekly advisories using satellite and weather data.',
    targetMarket: '140 million farming households; ₹4,200 crore serviceable market growing at 18% CAGR.', targetCustomers: 'Farmers with 1-5 acres via FPOs',
    usp: 'Offline diagnosis model trained on 1 million local images', competitors: 'Plantix, Cropin, DeHaat',
    businessModel: 'B2B2C subscription to farmer producer organisations at ₹49 per farmer per month', revenueModel: 'Recurring subscription per farmer seat',
    fundingRequired: 5000000, fundingRaised: 1000000, financialsVisibility: 'MATCHES_ONLY', pitchDeckVisibility: 'MATCHES_ONLY',
    metrics: { mrr: 210000, activeCustomers: 950, revenueGrowthPct: 12, monthlyExpenses: 350000, runwayMonths: 13 },
  });
  const startupId = st.data?.id as string;
  check('7. creates startup', st.status === 201 && !!startupId);
  const deckUp = await upload(F, 'pitch_deck', PDF, 'KisanLens-deck.pdf', 'application/pdf');
  const deck = await call('POST', `/startups/${startupId}/documents`, F, { uploadId: deckUp.data?.id, kind: 'PITCH_DECK', visibility: 'MATCHES_ONLY' });
  const shot = await upload(F, 'product', PNG, 'screen.png', 'image/png');
  await call('POST', `/startups/${startupId}/documents`, F, { uploadId: shot.data?.id, kind: 'SCREENSHOT', visibility: 'PUBLIC' });
  check('8. uploads startup media (logo, screenshot, private pitch deck)', deck.status === 201 && deckUp.data?.visibility === 'PRIVATE');
  const pub = await call('POST', '/profiles/me/publish', F);
  check('   publishes profile', pub.status === 200 && pub.data.account.profileCompleted === true);
  const asm = await call('POST', '/ai/assessments', F, { startupId });
  check('9-10. AI assessment produced by the real engine', asm.status === 201 && asm.data.status === 'COMPLETED' && asm.data.categories.length === 7, `${asm.data?.overallScore}/100 ★${asm.data?.stars} confidence ${asm.data?.confidence}`);
  const hist = await call('GET', `/ai/startups/${startupId}/history`, F);
  const recs = await call('GET', `/ai/startups/${startupId}/investor-recommendations`, F);
  check('11. AI dashboard data (history + investor recommendations)', hist.status === 200 && hist.data.length >= 1 && recs.status === 200, `${recs.data?.items?.length} recommended investors`);

  // ───────────────────────── Investor journey ─────────────────────────
  journey = 'Investor';
  const iEmail = `e2e-investor-${tag}@test.dev`;
  const ireg = await call('POST', '/auth/register', undefined, { fullName: 'Vikram Investor', email: iEmail, password: pw, acceptTerms: true });
  check('1. registers as investor', ireg.status === 201);
  let I = ireg.data.tokens.accessToken as string;
  const investorId = ireg.data.user.id as string;
  await call('POST', '/auth/verify-email', undefined, { email: iEmail, code: ireg.data.dev.verificationCode });
  await call('POST', '/profiles/me/role', I, { role: 'INVESTOR' });
  await call('PATCH', '/profiles/me', I, { headline: 'Partner, Monsoon Capital (test)', location: 'Mumbai, India' });
  const prefs = await call('PATCH', '/profiles/me/investor', I, {
    firmName: 'Monsoon Capital (test)', investorType: 'MICRO_VC', yearsExperience: 9,
    thesis: 'Seed-stage AI startups improving agriculture and farmer incomes in India.',
    industries: ['agritech', 'ai'], preferredStages: ['SEED', 'PRE_SEED'], minInvestment: 2500000, maxInvestment: 15000000, preferredGeographies: ['India'],
  });
  const ipub = await call('POST', '/profiles/me/publish', I);
  check('2-3. completes profile and investment preferences', prefs.status === 200 && ipub.status === 200);

  // Founder discovers investors (now that the investor exists) and swipes right.
  journey = 'Founder';
  const fdisc = await call('GET', '/discovery?mode=recommended&limit=30&industries=agritech', F);
  const invCard = fdisc.data?.items?.find((c: any) => c.userId === investorId);
  check('12. discovers relevant investors (ranked, filtered server-side)', fdisc.status === 200 && fdisc.data.scoringAvailable && !!invCard, `investor compatibility ${invCard?.compatibility?.score}%`);
  const fsw = await call('POST', '/swipes', F, { targetUserId: investorId, direction: 'INTERESTED' });
  check('13. swipes right on investor', fsw.status === 201 && fsw.data.matched === false);
  const again = await call('GET', '/discovery?mode=recommended&limit=30', F);
  check('14. swipe persisted (investor no longer in deck)', !again.data.items.some((c: any) => c.userId === investorId));

  journey = 'Investor';
  const idisc = await call('GET', '/discovery?mode=recommended&limit=30&stages=SEED&industries=agritech', I);
  const card = idisc.data?.items?.find((c: any) => c.userId === founderId);
  check('4. discovers relevant startups', !!card, `startup compatibility ${card?.compatibility?.score}% · reasons: ${card?.compatibility?.reasons?.slice(0, 2).join('; ')}`);
  const view = await call('GET', `/startups/${startupId}`, I);
  check('5. views startup (confidential financials & deck hidden before match)', view.status === 200 && view.data.financialsHidden === true && view.data.pitchDeckHidden === true);
  const asmView = await call('GET', `/ai/assessments/${asm.data.id}`, I);
  check('6. reviews assessment (redacted before match)', asmView.status === 200 && asmView.data.overallScore === asm.data.overallScore && asmView.data.redacted === true);
  const isw = await call('POST', '/swipes', I, { targetUserId: founderId, direction: 'INTERESTED' });
  check('7-8. expresses interest → mutual match created', isw.data?.matched === true && !!isw.data.match.conversationId, `match compatibility ${isw.data?.match?.compatibility}%`);
  const conversationId = isw.data.match.conversationId as string;
  const matchId = isw.data.match.id as string;
  const [fn, inn] = await Promise.all([call('GET', '/notifications', F), call('GET', '/notifications', I)]);
  check('9. both users notified', fn.data.items.some((n: any) => n.type === 'MATCH') && inn.data.items.some((n: any) => n.type === 'MATCH'));

  // ───────────────────────── Communication journey ─────────────────────────
  journey = 'Communication';
  const connect = (token: string) =>
    new Promise<Socket>((resolve, reject) => {
      const s = io(BASE, { transports: ['websocket'], auth: { token }, reconnection: false });
      s.on('connect', () => resolve(s));
      s.on('connect_error', reject);
    });
  const sf = await connect(F);
  const si = await connect(I);
  const ml = await call('GET', '/matches', F);
  check('1. both open the match', ml.data.some((m: any) => m.id === matchId) && (await call('GET', `/matches/${matchId}`, I)).status === 200);
  const typing = waitFor(si, 'typing', (d) => d.conversationId === conversationId && d.isTyping);
  sf.emit('typing', { conversationId, isTyping: true });
  await typing;
  const incoming = waitFor<any>(si, 'message:new', (d) => d.senderId === founderId);
  const ack: any = await sf.timeout(8000).emitWithAck('message:send', { conversationId, clientId: `e2e-${tag}-1`, body: 'Hi Vikram, thanks for connecting!' });
  const got = await incoming;
  check('2. real-time exchange (socket ack + live delivery + typing)', ack.ok === true && got.body === 'Hi Vikram, thanks for connecting!');
  const reply: any = await si.timeout(8000).emitWithAck('message:send', { conversationId, clientId: `e2e-${tag}-2`, body: 'Great to meet you, Asha. Can you share the deck?' });
  check('   reply delivered', reply.ok === true);
  const dupe: any = await sf.timeout(8000).emitWithAck('message:send', { conversationId, clientId: `e2e-${tag}-1`, body: 'Hi Vikram, thanks for connecting!' });
  check('   retried send is de-duplicated', dupe.message?.id === ack.message.id);
  const unreadBefore = await call('GET', '/conversations/unread-count', F);
  const readEvt = waitFor<any>(si, 'message:read', (d) => d.conversationId === conversationId);
  await call('POST', `/conversations/${conversationId}/read`, F);
  await readEvt;
  const unreadAfter = await call('GET', '/conversations/unread-count', F);
  check('5. read receipts and unread counts update', unreadBefore.data.byConversation[conversationId] === 1 && unreadAfter.data.byConversation[conversationId] === 0);
  const att = await upload(F, 'chat', PDF, 'deck-for-vikram.pdf', 'application/pdf');
  const attMsg = await call('POST', `/conversations/${conversationId}/messages`, F, { clientId: `e2e-${tag}-3`, body: 'Here is our deck', attachmentUploadIds: [att.data.id] });
  const signed = await call('GET', `/uploads/${att.data.id}/url`, I);
  const fileRes = await fetch(signed.data.url);
  check('4. authorised attachment shared and downloadable', attMsg.status === 201 && fileRes.status === 200);
  sf.disconnect();
  si.disconnect();
  // "Restart": new login session, history still there.
  const relog = await call('POST', '/auth/login', undefined, { email: fEmail, password: pw });
  F = relog.data.tokens.accessToken;
  const history = await call('GET', `/conversations/${conversationId}/messages`, F);
  check('3. messages persist after restart (new session)', history.data.items.length === 3);
  const when = new Date(Date.now() + 3 * 86400_000).toISOString();
  const mt = await call('POST', '/meetings', I, { inviteeId: founderId, title: 'Intro call', startsAt: when, durationMinutes: 30, timezone: 'Asia/Kolkata', agenda: 'Traction and unit economics' });
  check('6. meeting request sent', mt.status === 201);
  const acc = await call('POST', `/meetings/${mt.data.id}/accept`, F);
  check('7. meeting request accepted', acc.status === 200 && acc.data.status === 'ACCEPTED');
  const sl = await call('POST', '/shortlists', I, { targetUserId: founderId });
  check('8. investor shortlists the startup', sl.status === 201);
  const pl = await call('GET', '/pipeline', I);
  const entry = pl.data.find((e: any) => e.startup.id === startupId);
  const upd = await call('PATCH', `/pipeline/${entry.id}`, I, { stage: 'INITIAL_MEETING' });
  const note = await call('POST', `/pipeline/${entry.id}/notes`, I, { body: 'Strong founder; verify churn.' });
  check('9. investor updates the investment pipeline (+ private note)', upd.data?.stage === 'INITIAL_MEETING' && note.status === 201);
  const view2 = await call('GET', `/startups/${startupId}`, I);
  check('   after matching, financials + deck become visible', view2.data.financialsHidden === false && view2.data.documents.some((d: any) => d.kind === 'PITCH_DECK'));

  // ───────────────────────── Community journey ─────────────────────────
  journey = 'Community';
  const img = await upload(F, 'post', PNG, 'launch.png', 'image/png');
  const post = await call('POST', '/posts', F, { category: 'PRODUCT_LAUNCH', body: 'KisanLens v2 is live in 3 new states!', mediaUploadIds: [img.data.id] });
  check('1. creates a post (with image)', post.status === 201 && post.data.media.length === 1);
  const feed = await call('GET', '/posts?feed=for_you&limit=30', I);
  check('2. another user sees it', feed.data.items.some((p: any) => p.id === post.data.id));
  await call('POST', `/posts/${post.data.id}/like`, I);
  await call('POST', `/posts/${post.data.id}/like`, I);
  const cm = await call('POST', `/posts/${post.data.id}/comments`, I, { body: 'Congratulations!' });
  const pv = await call('GET', `/posts/${post.data.id}`, I);
  check('3-5. like (no duplicates) + comment persist', cm.status === 201 && pv.data.likeCount === 1 && pv.data.commentCount === 1);
  const ed = await call('PATCH', `/posts/${post.data.id}`, F, { body: 'KisanLens v2 is live in 4 new states!' });
  const notMine = await call('PATCH', `/posts/${post.data.id}`, I, { body: 'hijack' });
  const del = await call('DELETE', `/posts/${post.data.id}`, F);
  check('6. author can edit/delete; others cannot', ed.status === 200 && notMine.status === 403 && del.status === 200);
  const rep = await call('POST', '/reports', I, { targetType: 'USER', targetId: founderId, reason: 'SPAM', details: 'e2e test report' });
  check('7. report works', rep.status === 201);

  // ───────────────────────── Security journey ─────────────────────────
  journey = 'Security';
  check('1. invalid credentials rejected', (await call('POST', '/auth/login', undefined, { email: fEmail, password: 'Wrong12345' })).status === 401);
  check('2. unauthenticated API access rejected', (await call('GET', '/matches')).status === 401);
  check('3. founder cannot read investor notes', (await call('GET', `/pipeline/${entry.id}/notes`, F)).status === 403);
  const oreg = await call('POST', '/auth/register', undefined, { fullName: 'Outsider', email: `e2e-out-${tag}@test.dev`, password: pw, acceptTerms: true });
  const O = oreg.data.tokens.accessToken;
  check('4. unmatched user cannot message', (await call('POST', `/conversations/${conversationId}/messages`, O, { clientId: `e2e-${tag}-x`, body: 'hi' })).status === 404);
  check('6. private documents stay protected', (await call('GET', `/uploads/${deckUp.data.id}/url`, O)).status === 404);
  await call('POST', '/blocks', I, { userId: founderId });
  const blockedSend = await call('POST', `/conversations/${conversationId}/messages`, F, { clientId: `e2e-${tag}-4`, body: 'are you there?' });
  check('5. blocked users cannot continue interactions', blockedSend.status === 403);
  await call('DELETE', `/blocks/${founderId}`, I);
  await call('POST', '/auth/logout', F);
  check('7. logout revokes the session', (await call('GET', '/profiles/me', F)).status === 401);

  await cleanup();

  // ───────────────────────── Summary ─────────────────────────
  const failed = results.filter((r) => !r.ok);
  console.log(`\n${results.length - failed.length}/${results.length} acceptance checks passed.`);
  if (failed.length) {
    console.log('Failures:');
    for (const f of failed) console.log(` - [${f.journey}] ${f.step}`);
  }
  process.exit(failed.length ? 1 : 0);
}

main().catch(async (e) => {
  console.error(`FAIL  [${journey}] unexpected error:`, e);
  await cleanup();
  process.exit(1);
});

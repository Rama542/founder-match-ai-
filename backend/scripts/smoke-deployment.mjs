// Smoke test for a deployed FounderMatch stack, run against the PUBLIC web origin (nginx), so it
// also proves the reverse proxy: API, cookies, media and Socket.IO all go through one origin.
//   node scripts/smoke-deployment.mjs https://founder-match-web.onrender.com
// Requires the demo seed (SEED_DEMO_DATA=true). Exit code 1 on any failure.
import { io } from 'socket.io-client';

const BASE = (process.argv[2] ?? process.env.SMOKE_BASE ?? 'http://127.0.0.1:8080').replace(/\/$/, '');
const PASSWORD = process.env.SEED_DEMO_PASSWORD ?? 'DemoPass123';
let failures = 0;
const check = (name, ok, info = '') => {
  if (!ok) failures++;
  console.log(`${ok ? 'PASS' : 'FAIL'}  ${name}${info ? `  (${info})` : ''}`);
};
const json = async (path, opts = {}) => {
  const r = await fetch(`${BASE}${path}`, opts);
  let body = null;
  try { body = await r.json(); } catch { /* non-JSON */ }
  return { r, body };
};
const login = (email) =>
  json('/api/v1/auth/login', {
    method: 'POST',
    headers: { 'content-type': 'application/json', 'x-fm-client': 'web' },
    body: JSON.stringify({ email, password: PASSWORD }),
  });

const page = await fetch(`${BASE}/`);
const html = await page.text();
check('web app is served', page.status === 200 && html.includes('flutter'), `HTTP ${page.status}`);
const deep = await fetch(`${BASE}/discover`);
check('deep links fall back to the app shell', deep.status === 200 && (await deep.text()).includes('flutter'));

const h = await json('/health');
check('API reachable through the proxy, database connected', h.r.status === 200 && h.body?.data?.database === true);
check('AI service connected', h.body?.data?.aiService === true);

const f = await login('founder@demo.foundermatch.dev');
let F = f.body?.data?.tokens?.accessToken;
const cookie = f.r.headers.get('set-cookie') ?? '';
check('demo founder can log in', f.r.status === 200 && !!F, `HTTP ${f.r.status}`);
check('refresh cookie is HttpOnly and first-party', /fm_rt=/.test(cookie) && /HttpOnly/i.test(cookie) && !/Domain=/i.test(cookie));

const ref = await json('/api/v1/auth/refresh', {
  method: 'POST',
  headers: { 'content-type': 'application/json', 'x-fm-client': 'web', cookie: cookie.split(';')[0] },
  body: '{}',
});
check('session survives a page reload (cookie refresh)', ref.r.status === 200 && !!ref.body?.data?.tokens?.accessToken);
// Refresh rotates the session, which revokes the previous access token by design.
F = ref.body?.data?.tokens?.accessToken ?? F;

const fd = await json('/api/v1/discovery?mode=recommended&limit=10', { headers: { authorization: `Bearer ${F}` } });
const fItems = fd.body?.data?.items ?? [];
check('founder discovery has ranked investors', fd.r.status === 200 && fItems.length > 0 && fItems[0].compatibility?.score != null, `${fItems.length} cards, top ${fItems[0]?.compatibility?.score}%`);

const i = await login('investor@demo.foundermatch.dev');
const I = i.body?.data?.tokens?.accessToken;
check('demo investor can log in', i.r.status === 200 && !!I);
const id = await json('/api/v1/discovery?mode=recommended&limit=30', { headers: { authorization: `Bearer ${I}` } });
const scored = (id.body?.data?.items ?? []).filter((c) => c.startup?.assessment?.score != null);
check('startups carry real AI rubric assessments', scored.length > 0, `${scored.length} assessed startups`);

const posts = await json('/api/v1/posts?limit=5', { headers: { authorization: `Bearer ${F}` } });
check('community feed loads', posts.r.status === 200);

const connected = await new Promise((resolve) => {
  const s = io(BASE, { transports: ['websocket'], auth: { token: F }, reconnection: false, timeout: 10000 });
  const done = (v) => { s.close(); resolve(v); };
  s.on('connect', () => done(true));
  s.on('connect_error', (e) => { console.log(`      socket error: ${e.message}`); done(false); });
  setTimeout(() => done(false), 12000);
});
check('real-time chat socket connects through the proxy', connected);

const anon = await json('/api/v1/discovery');
check('API rejects unauthenticated requests', anon.r.status === 401);

console.log(failures ? `\n${failures} check(s) failed.` : '\nAll deployment checks passed.');
process.exit(failures ? 1 : 0);

// Smoke test of the Node → AI service contract (payload shapes used by backend/src/modules/*).
// Usage: node scripts/smoke-ai-contract.mjs   (AI service running, backend/.env present)
import fs from 'node:fs';

const env = Object.fromEntries(
  fs.readFileSync(new URL('../backend/.env', import.meta.url), 'utf8').split(/\r?\n/).filter((l) => l && !l.startsWith('#') && l.includes('=')).map((l) => [l.slice(0, l.indexOf('=')), l.slice(l.indexOf('=') + 1)]),
);
const base = env.AI_SERVICE_URL || 'http://localhost:8000';
const headers = { 'content-type': 'application/json', 'x-internal-token': env.AI_SERVICE_TOKEN };
const post = async (p, body) => {
  const r = await fetch(base + p, { method: 'POST', headers, body: JSON.stringify(body) });
  return { status: r.status, json: await r.json() };
};
let failures = 0;
const check = (name, cond, extra = '') => {
  console.log(`${cond ? 'PASS' : 'FAIL'}  ${name} ${extra}`);
  if (!cond) failures++;
};

const health = await (await fetch(base + '/health')).json();
check('health', health.status === 'ok', JSON.stringify(health));

// Shape produced by toInvestorPrefs / toStartupFeatures in match.service.ts
const compat = await post('/internal/compatibility/batch', {
  pairs: [
    {
      investor: { id: 'inv1', industries: ['agritech', 'ai'], stages: ['SEED'], minInvestment: 2500000, maxInvestment: 20000000, currency: 'INR', thesis: 'Early-stage AI for agriculture and farmers', geographies: ['India'], location: 'Bengaluru, India' },
      startup: { id: 'st1', industries: ['agritech', 'ai'], stage: 'SEED', fundingRequired: 5000000, currency: 'INR', text: 'AI crop disease detection for smallholder farmers', location: 'Pune, India' },
    },
    {
      investor: { id: 'inv2', industries: ['biotech'], stages: ['SERIES_B_PLUS'], minInvestment: 400000000, maxInvestment: 900000000, currency: 'INR', thesis: null, geographies: [], location: null },
      startup: { id: 'st1', industries: ['agritech', 'ai'], stage: 'SEED', fundingRequired: 5000000, currency: 'INR', text: '', location: null },
    },
  ],
});
check('compatibility batch 200', compat.status === 200);
const [good, bad] = compat.json.results;
check('aligned investor scores high', good.score >= 85 && good.eligible, `score=${good.score} reasons=${JSON.stringify(good.reasons)}`);
check('misaligned investor ineligible', bad.eligible === false, `score=${bad.score}`);

// Shape produced by POST /ai/assessments in assessments.routes.ts
const assess = await post('/internal/assessments', {
  startup: { name: 'AgroAI', tagline: 'AI agri intelligence', description: 'Crop disease detection from photos for smallholder farmers.', industries: ['agritech'], stage: 'SEED', productStatus: 'LAUNCHED', foundedAt: null, teamSize: 9, headquarters: 'Pune', problem: 'Farmers lose 20-30% of yield to undetected crop disease; agronomist visits cost ₹2,000 each.', solution: 'A vernacular app diagnosing 40 diseases from a photo with weekly advisories from satellite data.', targetMarket: '140 million farming households; ₹4,200 crore market at 18% CAGR.', targetCustomers: 'Smallholder farmers via FPOs', usp: 'Offline diagnosis model trained on 1.2M local images', competitors: 'Plantix, Cropin', businessModel: 'B2B2C subscription to FPOs at ₹49 per farmer per month', revenueModel: 'Recurring subscription per farmer', fundingRequired: 5000000, fundingRaised: 1500000, currency: 'INR', website: 'https://example.com', demoVideoUrl: null, hasPitchDeck: true, productImageCount: 2, founderIntro: null },
  metrics: { mrr: 260000, arr: null, activeCustomers: 1200, customerGrowthPct: null, revenueGrowthPct: 14, monthlyExpenses: 400000, runwayMonths: 14, retentionPct: null, verified: false },
  founder: { headline: 'Founder', experience: '8 years leading agritech field operations and building computer-vision models.', education: 'B.Tech', skills: ['ML', 'Sales', 'Agronomy'], linkedinUrl: 'https://linkedin.com/in/x' },
  verification: { startupVerified: false, metricsVerified: false },
});
check('assessment 200', assess.status === 200);
check('assessment completed with 7 categories', assess.json.status === 'COMPLETED' && assess.json.categories.length === 7, `score=${assess.json.overallScore} stars=${assess.json.stars} confidence=${assess.json.confidence}`);

const chat = await post('/internal/assistant/chat', { messages: [{ role: 'user', content: 'hi' }], context: null });
check('assistant honest when unconfigured', chat.status === 503 && chat.json.detail.code === 'AI_PROVIDER_NOT_CONFIGURED' || chat.status === 200, `status=${chat.status}`);

const unauth = await fetch(base + '/internal/assessments', { method: 'POST', headers: { 'content-type': 'application/json' }, body: '{}' });
check('internal endpoints reject missing token', unauth.status === 401);

process.exit(failures ? 1 : 0);

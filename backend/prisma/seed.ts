/**
 * Development seed — FICTIONAL demonstration data only (every record has isDemo = true).
 * Names, companies and figures are invented. Avatars/logos are generated illustrations
 * (DiceBear), not photos of real people.
 *
 *   npm run db:seed          (refuses to run when NODE_ENV=production)
 *
 * A public demo deployment can opt in with ALLOW_DEMO_SEED=true (records stay flagged isDemo).
 * SEED_IF_EMPTY=true makes it a no-op once demo users exist, so container restarts keep data.
 *
 * Demo accounts (development only):
 *   founder@demo.foundermatch.dev / $SEED_DEMO_PASSWORD (default DemoPass123)
 *   investor@demo.foundermatch.dev / same password
 *
 * AI assessments are produced by calling the real rubric engine in the AI service.
 * If the AI service is not running, assessments are skipped (never fabricated).
 */
import 'dotenv/config';
import type { FundingStage, InvestorType, ProductStatus } from '@prisma/client';
import bcrypt from 'bcryptjs';
import { recomputeCompletion } from '../src/modules/profiles/profile.service';
import { prisma } from '../src/services/prisma';

if (process.env.NODE_ENV === 'production' && process.env.ALLOW_DEMO_SEED !== 'true') {
  console.error('Refusing to seed demo data in production (set ALLOW_DEMO_SEED=true for a demo deployment).');
  process.exit(1);
}
const PASSWORD = process.env.SEED_DEMO_PASSWORD ?? 'DemoPass123';
const avatar = (seed: string) => `https://api.dicebear.com/9.x/notionists/png?size=512&backgroundColor=f0edff&seed=${encodeURIComponent(seed)}`;
const logo = (seed: string) => `https://api.dicebear.com/9.x/initials/png?size=256&backgroundColor=6955f5&seed=${encodeURIComponent(seed)}`;
const cover = (seed: string) => `https://api.dicebear.com/9.x/shapes/png?size=800&backgroundColor=6955f5,9277ff,a78bfa&seed=${encodeURIComponent(seed)}`;

const INDUSTRIES: [string, string][] = [
  ['ai', 'Artificial Intelligence'], ['saas', 'SaaS'], ['fintech', 'FinTech'], ['healthtech', 'HealthTech'], ['edtech', 'EdTech'],
  ['agritech', 'AgriTech'], ['climate', 'Climate & CleanTech'], ['ecommerce', 'E-commerce'], ['logistics', 'Logistics'],
  ['mobility', 'Mobility'], ['consumer', 'Consumer'], ['deeptech', 'DeepTech'], ['gaming', 'Gaming & Media'],
  ['proptech', 'PropTech'], ['cybersecurity', 'Cybersecurity'], ['biotech', 'BioTech'],
];

interface S {
  founder: string; city: string; name: string; tagline: string; industries: string[]; stage: FundingStage; product: ProductStatus;
  ask: number; raised: number; team: number; customers?: number; mrr?: number; growth?: number; burn?: number; runway?: number;
  problem: string; solution: string; market: string; model: string; competitors: string;
}

const STARTUPS: S[] = [
  { founder: 'Ravi Deshmukh', city: 'Pune, India', name: 'AgroAI', tagline: 'AI-powered agricultural intelligence', industries: ['agritech', 'ai'], stage: 'SEED', product: 'LAUNCHED', ask: 5000000, raised: 1500000, team: 9, customers: 1200, mrr: 260000, growth: 14, burn: 400000, runway: 14,
    problem: 'Smallholder farmers in India lose 20-30% of yield to undetected crop disease; agronomist visits cost ₹2,000 and are unavailable in most villages.', solution: 'A vernacular mobile app that diagnoses 40 crop diseases from a photo and sends weekly advisories using satellite and weather data.', market: '140 million farming households; ₹4,200 crore serviceable market for digital agronomy growing at 18% CAGR.', model: 'B2B2C subscription sold to farmer producer organisations at ₹49 per farmer per month.', competitors: 'Plantix, Cropin, DeHaat' },
  { founder: 'Ananya Kulkarni', city: 'Bengaluru, India', name: 'LedgerLoop', tagline: 'Automated bookkeeping for Indian SMEs', industries: ['fintech', 'saas'], stage: 'SERIES_A', product: 'SCALING', ask: 150000000, raised: 40000000, team: 42, customers: 5400, mrr: 6200000, growth: 9, burn: 7800000, runway: 20,
    problem: 'Small businesses spend 15+ hours a month reconciling GST invoices and bank statements manually.', solution: 'AI reconciliation that matches invoices, bank feeds and GST returns automatically with accountant review workflows.', market: '63 million MSMEs; $1.2 billion SaaS opportunity in accounting automation.', model: 'Tiered SaaS subscription from ₹999 to ₹9,999 per month plus accountant seats.', competitors: 'Tally, Zoho Books, Vyapar' },
  { founder: 'Farhan Siddiqui', city: 'Hyderabad, India', name: 'MediQueue', tagline: 'Smart OPD scheduling for clinics', industries: ['healthtech', 'saas'], stage: 'PRE_SEED', product: 'MVP', ask: 3000000, raised: 500000, team: 4, customers: 35, mrr: 70000, growth: 22, burn: 250000, runway: 8,
    problem: 'Patients wait 2-3 hours in outpatient queues while doctors face unpredictable no-shows.', solution: 'WhatsApp-based booking with predictive slotting and live queue updates.', market: '1.2 lakh private clinics in tier-1 and tier-2 Indian cities.', model: 'Per-doctor monthly subscription of ₹1,500.', competitors: 'Practo, Eka Care' },
  { founder: 'Meghna Pillai', city: 'Kochi, India', name: 'TutorSpark', tagline: 'AI study coach for vernacular learners', industries: ['edtech', 'ai'], stage: 'SEED', product: 'LAUNCHED', ask: 8000000, raised: 2000000, team: 12, customers: 18000, mrr: 540000, growth: 11, burn: 900000, runway: 12,
    problem: 'Students in regional-medium schools lack affordable personalised help with homework.', solution: 'A voice-first AI tutor in Malayalam, Tamil and Kannada aligned to state syllabi.', market: '120 million regional-medium students; ₹6,000 crore supplementary education market.', model: 'Freemium with ₹149 monthly subscription.', competitors: 'Byju\'s, Doubtnut' },
  { founder: 'Karan Malhotra', city: 'Gurugram, India', name: 'GreenHaul', tagline: 'Electric last-mile delivery fleets', industries: ['logistics', 'climate', 'mobility'], stage: 'SERIES_A', product: 'SCALING', ask: 250000000, raised: 60000000, team: 85, customers: 140, mrr: 9500000, growth: 7, burn: 12000000, runway: 15,
    problem: 'Urban deliveries rely on polluting two-wheelers with volatile fuel costs.', solution: 'Fleet-as-a-service of EV three-wheelers with route optimisation and battery swapping.', market: '$8 billion Indian last-mile logistics market.', model: 'Per-kilometre pricing to e-commerce and quick-commerce partners.', competitors: 'Zypp Electric, Yulu' },
  { founder: 'Ishita Banerjee', city: 'Kolkata, India', name: 'CraftCart', tagline: 'Direct-to-consumer marketplace for artisans', industries: ['ecommerce', 'consumer'], stage: 'SEED', product: 'LAUNCHED', ask: 6000000, raised: 1000000, team: 10, customers: 9000, mrr: 380000, growth: 6, burn: 650000, runway: 9,
    problem: 'Handloom artisans earn under 20% of retail price due to middlemen.', solution: 'A curated marketplace with logistics, photography and payments handled for artisans.', market: '7 million artisans; $4 billion handicraft retail market.', model: '18% commission on each order.', competitors: 'Okhai, Amazon Karigar' },
  { founder: 'Arjun Nair', city: 'Chennai, India', name: 'SecureNest', tagline: 'Zero-trust security for mid-market IT', industries: ['cybersecurity', 'saas'], stage: 'PRE_SEED', product: 'PROTOTYPE', ask: 4000000, raised: 0, team: 3,
    problem: 'Mid-sized companies cannot afford enterprise zero-trust tooling yet face rising ransomware.', solution: 'A lightweight agent and policy engine deployable in a day.', market: '45,000 mid-market companies in India and Southeast Asia.', model: 'Per-device annual licence.', competitors: 'Zscaler, Cloudflare Zero Trust' },
  { founder: 'Sneha Reddy', city: 'Bengaluru, India', name: 'SoilSense', tagline: 'Low-cost IoT soil testing', industries: ['agritech', 'deeptech'], stage: 'IDEA', product: 'CONCEPT', ask: 1500000, raised: 0, team: 2,
    problem: 'Government soil labs take weeks to return results, so farmers over-apply fertiliser.', solution: 'A ₹2,000 handheld sensor that reports NPK levels to a phone in minutes.', market: 'Fertiliser over-use costs Indian farmers an estimated ₹20,000 crore annually.', model: 'Hardware sale plus advisory subscription.', competitors: 'Krishitantra' },
  { founder: 'Vikram Joshi', city: 'Mumbai, India', name: 'RentRight', tagline: 'Verified rentals without brokers', industries: ['proptech', 'consumer'], stage: 'SEED', product: 'LAUNCHED', ask: 10000000, raised: 3000000, team: 15, customers: 22000, mrr: 450000, growth: 8, burn: 1100000, runway: 11,
    problem: 'Tenants in metro cities pay one month of rent as brokerage and face fake listings.', solution: 'Verified listings with digital agreements and deposit escrow.', market: '30 million urban rental households.', model: 'Subscription for owners plus service fees.', competitors: 'NoBroker, Housing.com' },
  { founder: 'Priya Menon', city: 'Bengaluru, India', name: 'CarbonLens', tagline: 'Carbon accounting for manufacturers', industries: ['climate', 'saas', 'ai'], stage: 'PRE_SEED', product: 'MVP', ask: 5000000, raised: 800000, team: 5, customers: 12, mrr: 180000, growth: 25, burn: 300000, runway: 10,
    problem: 'Exporters must report emissions for EU CBAM but lack tools to measure them.', solution: 'Automated Scope 1-3 accounting from ERP and utility data with audit-ready reports.', market: '25,000 Indian exporters affected by CBAM.', model: 'Annual SaaS contracts from ₹3 lakh.', competitors: 'Sprih, Persefoni' },
  { founder: 'Rohit Bansal', city: 'Jaipur, India', name: 'PlayVerse', tagline: 'Casual multiplayer games in Indian languages', industries: ['gaming', 'consumer'], stage: 'SEED', product: 'LAUNCHED', ask: 7000000, raised: 2500000, team: 14, customers: 250000, mrr: 600000, growth: 12, burn: 1000000, runway: 13,
    problem: 'Most mobile games are designed for English-speaking audiences.', solution: 'Social party games localised in 8 Indian languages.', market: '450 million mobile gamers in India.', model: 'In-app purchases and ads.', competitors: 'Ludo King, MPL' },
  { founder: 'Neha Agarwal', city: 'Delhi, India', name: 'CareCircle', tagline: 'Remote elder-care coordination', industries: ['healthtech', 'consumer'], stage: 'PRE_SEED', product: 'MVP', ask: 2500000, raised: 300000, team: 4, customers: 150, mrr: 90000, growth: 18, burn: 200000, runway: 7,
    problem: 'Children living abroad struggle to coordinate care for ageing parents in India.', solution: 'Vetted caregivers, medicine reminders and health dashboards in one app.', market: '14 million NRI households with elderly parents in India.', model: 'Monthly care plans from ₹4,999.', competitors: 'Emoha, Samarth' },
  { founder: 'Aditya Rao', city: 'Pune, India', name: 'FleetMind', tagline: 'Predictive maintenance for trucks', industries: ['logistics', 'ai', 'mobility'], stage: 'SEED', product: 'LAUNCHED', ask: 12000000, raised: 4000000, team: 18, customers: 60, mrr: 1100000, growth: 10, burn: 1500000, runway: 16,
    problem: 'Unplanned truck breakdowns cost fleet operators 12% of annual revenue.', solution: 'Telematics plus ML models predicting component failures two weeks early.', market: '4.5 million commercial trucks in India.', model: 'Per-vehicle monthly subscription.', competitors: 'Fleetx, LocoNav' },
  { founder: 'Kavya Iyer', city: 'Chennai, India', name: 'GeneTrail', tagline: 'Affordable genomic screening', industries: ['biotech', 'healthtech'], stage: 'IDEA', product: 'CONCEPT', ask: 2000000, raised: 0, team: 2,
    problem: 'Genetic screening for hereditary diseases costs over ₹25,000 in India.', solution: 'Targeted panels and partner labs reducing cost below ₹5,000.', market: '20 million couples planning families each year.', model: 'Direct-to-consumer tests and clinic partnerships.', competitors: 'MapMyGenome' },
  { founder: 'Siddharth Verma', city: 'Ahmedabad, India', name: 'PayStack India', tagline: 'Embedded credit for B2B marketplaces', industries: ['fintech'], stage: 'SERIES_A', product: 'SCALING', ask: 200000000, raised: 50000000, team: 60, customers: 3200, mrr: 8800000, growth: 6, burn: 9500000, runway: 18,
    problem: 'Small retailers cannot access working capital at checkout on B2B platforms.', solution: 'Buy-now-pay-later underwriting APIs embedded into distributor apps.', market: '$40 billion MSME credit gap in India.', model: 'Interest spread and platform fees.', competitors: 'Kissht, Mintifi' },
];

interface I { name: string; firm: string | null; type: InvestorType; city: string; years: number; min: number; max: number; stages: FundingStage[]; industries: string[]; geos: string[]; thesis: string; portfolio: string[]; mentor: boolean }

const INVESTORS: I[] = [
  { name: 'Meera Iyer', firm: 'Lotus Ventures', type: 'VENTURE_CAPITAL', city: 'Bengaluru, India', years: 12, min: 2500000, max: 20000000, stages: ['SEED', 'SERIES_A'], industries: ['ai', 'saas', 'agritech'], geos: ['India'], thesis: 'We back early-stage AI startups transforming agriculture, enterprise software and rural livelihoods with machine learning.', portfolio: ['KrishiTech', 'DataWeave', 'Fieldly'], mentor: true },
  { name: 'Rahul Khanna', firm: null, type: 'ANGEL', city: 'Mumbai, India', years: 8, min: 500000, max: 2500000, stages: ['IDEA', 'PRE_SEED'], industries: ['consumer', 'ecommerce', 'proptech'], geos: ['India'], thesis: 'Angel investor in consumer brands and marketplaces solving everyday problems for Indian households.', portfolio: ['Snackify', 'HomeHelp'], mentor: true },
  { name: 'Dr. Anjali Rao', firm: 'MedBridge Capital', type: 'MICRO_VC', city: 'Hyderabad, India', years: 15, min: 2000000, max: 15000000, stages: ['PRE_SEED', 'SEED'], industries: ['healthtech', 'biotech'], geos: ['India', 'Southeast Asia'], thesis: 'Healthcare access, diagnostics and care delivery for underserved patients in India.', portfolio: ['Pulse Labs', 'DocNow'], mentor: false },
  { name: 'Sameer Gupta', firm: 'Northstar Partners', type: 'VENTURE_CAPITAL', city: 'Gurugram, India', years: 18, min: 50000000, max: 300000000, stages: ['SERIES_A', 'SERIES_B_PLUS'], industries: ['fintech', 'logistics', 'mobility'], geos: ['India'], thesis: 'Growth-stage companies building financial and logistics infrastructure for Bharat.', portfolio: ['MoveIt', 'CreditPe', 'TruckBay'], mentor: false },
  { name: 'Lakshmi Narayan', firm: 'Climate Forward Fund', type: 'VENTURE_CAPITAL', city: 'Bengaluru, India', years: 10, min: 5000000, max: 50000000, stages: ['SEED', 'SERIES_A'], industries: ['climate', 'mobility', 'deeptech'], geos: ['India', 'Global'], thesis: 'Decarbonisation: electric mobility, carbon accounting and climate-resilient agriculture.', portfolio: ['VoltRide', 'SunGrid'], mentor: true },
  { name: 'Tanvi Shah', firm: 'IIM Launchpad', type: 'ACCELERATOR', city: 'Ahmedabad, India', years: 6, min: 1000000, max: 3000000, stages: ['IDEA', 'PRE_SEED'], industries: ['edtech', 'saas', 'agritech', 'consumer'], geos: ['India'], thesis: 'A 16-week accelerator for first-time founders with strong problem insight.', portfolio: ['Cohort 7 companies'], mentor: true },
  { name: 'Nikhil Arora', firm: 'Byte Capital', type: 'MICRO_VC', city: 'Delhi, India', years: 9, min: 2500000, max: 10000000, stages: ['PRE_SEED', 'SEED'], industries: ['cybersecurity', 'saas', 'ai'], geos: ['India', 'Global'], thesis: 'Developer tools, security and B2B SaaS built in India for global markets.', portfolio: ['APIShield', 'Logline'], mentor: false },
  { name: 'Fatima Sheikh', firm: 'Tata Digital Ventures (fictional)', type: 'CORPORATE_VC', city: 'Mumbai, India', years: 11, min: 20000000, max: 150000000, stages: ['SERIES_A', 'SERIES_B_PLUS'], industries: ['ecommerce', 'fintech', 'consumer'], geos: ['India'], thesis: 'Strategic investments in commerce and payments that complement our retail ecosystem.', portfolio: ['ShopEase', 'PayQuick'], mentor: false },
  { name: 'Arvind Krishnan', firm: null, type: 'ANGEL', city: 'Chennai, India', years: 20, min: 1000000, max: 5000000, stages: ['PRE_SEED', 'SEED'], industries: ['deeptech', 'biotech', 'healthtech'], geos: ['India'], thesis: 'Former biotech executive backing science-led founders in diagnostics and deep tech.', portfolio: ['NanoDx'], mentor: true },
  { name: 'Pooja Desai', firm: 'Kiran Seed Fund', type: 'MICRO_VC', city: 'Pune, India', years: 7, min: 2000000, max: 8000000, stages: ['SEED'], industries: ['agritech', 'logistics', 'ai'], geos: ['India'], thesis: 'Seed-stage rural technology: farm productivity, supply chains and agri-fintech.', portfolio: ['FarmLink', 'ColdChainX'], mentor: true },
  { name: 'Jason Lee', firm: 'Straits Ventures', type: 'VENTURE_CAPITAL', city: 'Singapore', years: 14, min: 10000000, max: 80000000, stages: ['SEED', 'SERIES_A'], industries: ['fintech', 'saas', 'ecommerce'], geos: ['Southeast Asia', 'India'], thesis: 'Cross-border SaaS and fintech scaling between India and Southeast Asia.', portfolio: ['PayBridge', 'Tradely'], mentor: false },
  { name: 'Ritu Sharma', firm: 'Women Founders Network', type: 'ANGEL', city: 'Delhi, India', years: 6, min: 500000, max: 2000000, stages: ['IDEA', 'PRE_SEED', 'SEED'], industries: ['healthtech', 'edtech', 'consumer'], geos: ['India'], thesis: 'Angel syndicate supporting founders building for health, learning and care.', portfolio: ['MomCare', 'LearnLeap'], mentor: true },
  { name: 'Harish Patel', firm: 'Gujarat Innovation Hub', type: 'INCUBATOR', city: 'Ahmedabad, India', years: 5, min: 500000, max: 2500000, stages: ['IDEA', 'PRE_SEED'], industries: ['fintech', 'agritech', 'deeptech'], geos: ['India'], thesis: 'Incubation, grants and lab access for early hardware and fintech startups.', portfolio: ['Incubated: 40+ startups'], mentor: true },
  { name: 'Devika Menon', firm: 'Playfield Capital', type: 'MICRO_VC', city: 'Bengaluru, India', years: 8, min: 3000000, max: 15000000, stages: ['SEED', 'SERIES_A'], industries: ['gaming', 'consumer'], geos: ['India'], thesis: 'Interactive entertainment and creator platforms for India\'s next 500 million users.', portfolio: ['Questify', 'TuneIn India'], mentor: false },
  { name: 'Omar Haddad', firm: 'Gulf Bridge Partners', type: 'VENTURE_CAPITAL', city: 'Dubai, UAE', years: 16, min: 40000000, max: 250000000, stages: ['SERIES_A', 'SERIES_B_PLUS'], industries: ['proptech', 'fintech', 'logistics'], geos: ['Middle East', 'India'], thesis: 'Growth capital for proptech, logistics and fintech expanding between India and the GCC.', portfolio: ['DesertDash', 'RentGulf'], mentor: false },
];

const POSTS = [
  { i: 0, cat: 'MILESTONE', body: 'AgroAI just crossed 1,200 active farmer groups across Maharashtra! Huge thanks to our FPO partners. Next up: Telangana pilots. 🌱' },
  { i: 1, cat: 'FUNDING', body: 'Excited to share LedgerLoop is opening our Series A. We are looking for partners who understand SME software in Bharat.' },
  { inv: 0, cat: 'INSIGHT', body: 'What I look for at seed: a founder who can explain the customer’s pain in their own words, and early evidence people pay to remove it. Revenue is great, but insight matters more.' },
  { i: 4, cat: 'PRODUCT_LAUNCH', body: 'GreenHaul now offers battery-swap stations in 3 new Delhi NCR hubs, cutting downtime per vehicle by 40%.' },
  { inv: 4, cat: 'INSIGHT', body: 'Climate founders: carbon accounting is becoming mandatory for exporters (EU CBAM). This is a real budget line now, not a nice-to-have.' },
  { i: 3, cat: 'STARTUP_UPDATE', body: 'TutorSpark’s Kannada voice tutor is live. Average session time went from 6 to 14 minutes after we switched to voice-first.' },
  { inv: 5, cat: 'GENERAL', body: 'Applications for IIM Launchpad Cohort 9 open next week. First-time founders with deep problem insight — we want to hear from you.' },
  { i: 9, cat: 'MILESTONE', body: 'CarbonLens signed its 12th manufacturer. Every one of them came from CBAM compliance conversations.' },
];

async function assess(startupId: string): Promise<'ok' | 'skipped'> {
  const url = process.env.AI_SERVICE_URL ?? 'http://localhost:8000';
  const s = await prisma.startup.findUniqueOrThrow({
    where: { id: startupId },
    include: { industries: { include: { industry: true } }, metrics: { orderBy: { recordedAt: 'desc' }, take: 1 }, owner: { include: { founderProfile: true } } },
  });
  const m = s.metrics[0];
  const n = (v: unknown) => (v == null ? null : Number(v));
  try {
    const res = await fetch(`${url}/internal/assessments`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-internal-token': process.env.AI_SERVICE_TOKEN ?? '' },
      body: JSON.stringify({
        startup: {
          name: s.name, tagline: s.tagline, description: s.description, industries: s.industries.map((i) => i.industry.slug), stage: s.stage, productStatus: s.productStatus,
          teamSize: s.teamSize, headquarters: s.headquarters, problem: s.problem, solution: s.solution, targetMarket: s.targetMarket, targetCustomers: s.targetCustomers,
          usp: s.usp, competitors: s.competitors, businessModel: s.businessModel, revenueModel: s.revenueModel, fundingRequired: n(s.fundingRequired), fundingRaised: n(s.fundingRaised),
          currency: s.currency, website: s.website, hasPitchDeck: false, productImageCount: 0, founderIntro: s.founderIntro,
        },
        metrics: m ? { mrr: n(m.mrr), activeCustomers: m.activeCustomers, revenueGrowthPct: n(m.revenueGrowthPct), monthlyExpenses: n(m.monthlyExpenses), runwayMonths: m.runwayMonths, verified: false } : null,
        founder: { headline: s.owner.headline, experience: s.owner.founderProfile?.experience, education: s.owner.founderProfile?.education, skills: (s.owner.founderProfile?.skills as string[]) ?? [], linkedinUrl: s.owner.linkedinUrl },
        verification: { startupVerified: false, metricsVerified: false },
      }),
      signal: AbortSignal.timeout(10000),
    });
    if (!res.ok) return 'skipped';
    const r: any = await res.json();
    await prisma.aiAssessment.create({
      data: {
        startupId: s.id, requestedById: s.ownerId, status: r.status, overallScore: r.overallScore, stars: r.stars, label: r.label, evidenceCompleteness: Math.round(r.evidenceCompleteness),
        confidence: r.confidence, strengths: r.strengths, weaknesses: r.weaknesses, risks: r.risks, missingInformation: r.missingInformation, recommendations: r.recommendations,
        suggestedInvestorTypes: r.suggestedInvestorTypes, rubricVersion: r.rubricVersion, engine: r.engine,
        details: { create: r.categories.map((c: any) => ({ category: c.key, label: c.label, score: c.score, maxScore: c.maxScore, rationale: c.rationale, evidence: c.evidence })) },
      },
    });
    await prisma.startup.update({ where: { id: s.id }, data: { latestScore: r.overallScore } });
    return 'ok';
  } catch {
    return 'skipped';
  }
}

async function main() {
  if (process.env.SEED_IF_EMPTY === 'true' && (await prisma.user.count({ where: { isDemo: true } })) > 0) {
    console.log('Demo data already present; skipping seed.');
    return;
  }
  console.log('Seeding FICTIONAL demonstration data…');
  await prisma.user.deleteMany({ where: { isDemo: true } });
  for (const [slug, name] of INDUSTRIES) await prisma.industry.upsert({ where: { slug }, create: { slug, name }, update: { name } });
  const ind = Object.fromEntries((await prisma.industry.findMany()).map((i) => [i.slug, i.id]));
  const hash = await bcrypt.hash(PASSWORD, 10);
  const now = Date.now();

  const founders: string[] = [];
  for (const [idx, s] of STARTUPS.entries()) {
    const email = idx === 0 ? 'founder@demo.foundermatch.dev' : `founder${idx + 1}@demo.foundermatch.dev`;
    const u = await prisma.user.create({
      data: {
        email, passwordHash: hash, fullName: s.founder, role: 'FOUNDER', emailVerifiedAt: new Date(), isDemo: true, profileCompleted: true,
        avatarUrl: avatar(s.founder), headline: `Founder & CEO, ${s.name}`, location: s.city, linkedinUrl: 'https://www.linkedin.com/',
        bio: `Fictional demo founder building ${s.name}: ${s.tagline.toLowerCase()}.`, lastActiveAt: new Date(now - idx * 3600_000),
        notificationPrefs: { create: {} },
        founderProfile: { create: { education: 'B.Tech (demo data)', experience: `Previously led product and operations roles for ${4 + (idx % 6)} years in ${s.industries[0]} before founding ${s.name}.`, skills: ['Product', 'Fundraising', 'Go-to-market'], wizardStep: 6 } },
      },
    });
    founders.push(u.id);
    await prisma.startup.create({
      data: {
        ownerId: u.id, name: s.name, tagline: s.tagline, description: `${s.tagline}. ${s.solution}`, logoUrl: logo(s.name), coverUrl: cover(s.name), website: 'https://example.com',
        headquarters: s.city, teamSize: s.team, problem: s.problem, solution: s.solution, targetMarket: s.market, targetCustomers: s.market.split(';')[0],
        usp: `Only ${s.name} combines ${s.solution.split(' ').slice(0, 6).join(' ')}…`, competitors: s.competitors, businessModel: s.model, revenueModel: s.model,
        stage: s.stage, productStatus: s.product, fundingRequired: s.ask, fundingRaised: s.raised, currency: 'INR', status: 'PUBLISHED', wizardStep: 6, completion: 80,
        financialsVisibility: idx % 3 === 0 ? 'PUBLIC' : 'MATCHES_ONLY', isDemo: true, foundedAt: new Date(2021 + (idx % 4), idx % 12, 1),
        members: { create: { userId: u.id, title: 'Founder' } },
        industries: { create: s.industries.map((slug) => ({ industryId: ind[slug] })) },
        metrics: s.customers != null ? { create: { activeCustomers: s.customers, mrr: s.mrr, revenueGrowthPct: s.growth, monthlyExpenses: s.burn, runwayMonths: s.runway } } : undefined,
      },
    });
  }

  const investors: string[] = [];
  for (const [idx, v] of INVESTORS.entries()) {
    const email = idx === 0 ? 'investor@demo.foundermatch.dev' : `investor${idx + 1}@demo.foundermatch.dev`;
    const u = await prisma.user.create({
      data: {
        email, passwordHash: hash, fullName: v.name, role: 'INVESTOR', emailVerifiedAt: new Date(), isDemo: true, profileCompleted: true,
        avatarUrl: avatar(v.name), headline: v.firm ? `Partner, ${v.firm}` : 'Angel Investor', location: v.city, bio: `Fictional demo investor. ${v.thesis}`,
        lastActiveAt: new Date(now - idx * 5400_000), notificationPrefs: { create: {} },
        investorProfile: {
          create: {
            firmName: v.firm, investorType: v.type, yearsExperience: v.years, thesis: v.thesis, minInvestment: v.min, maxInvestment: v.max, currency: 'INR',
            preferredStages: v.stages, preferredGeographies: v.geos, portfolioCompanies: v.portfolio, mentorshipAvailable: v.mentor, wizardStep: 5, completion: 90,
            // Demo profiles are NOT marked verified: verification requires an actual review.
            industries: { create: v.industries.map((slug) => ({ industryId: ind[slug] })) },
          },
        },
      },
    });
    investors.push(u.id);
  }

  // Example matches + conversations (founder demo ↔ two investors) and pending interest.
  const pair = (a: string, b: string) => (a < b ? [a, b] : [b, a]);
  const agro = await prisma.startup.findFirstOrThrow({ where: { ownerId: founders[0] } });
  for (const [k, invId] of [investors[0], investors[9]].entries()) {
    await prisma.swipe.createMany({ data: [{ actorId: founders[0], targetUserId: invId, direction: 'INTERESTED' }, { actorId: invId, targetUserId: founders[0], direction: 'INTERESTED', targetStartupId: agro.id }] });
    const [a, b] = pair(founders[0], invId);
    const match = await prisma.match.create({ data: { userAId: a, userBId: b, startupId: agro.id, compatibility: k === 0 ? 94 : 88, reasons: ['Invests in AgriTech, AI', 'Actively backs Seed-stage companies'] } });
    const conv = await prisma.conversation.create({ data: { matchId: match.id, lastMessageAt: new Date(now - k * 7200_000), members: { create: [{ userId: a, lastReadAt: new Date() }, { userId: b }] } } });
    const lines = k === 0
      ? [[invId, 'Hi Ravi — loved the traction with FPOs. How do you acquire farmers today?'], [founders[0], 'Thanks Meera! 80% comes through FPO partnerships; CAC is about ₹60 per farmer.'], [invId, 'Impressive. Could we set up a call next week to go deeper on unit economics?']]
      : [[invId, 'Hello! Seed-stage agritech is our core focus. Would love to learn more about AgroAI.'], [founders[0], 'Great to connect, Pooja. Happy to share our deck.']];
    for (const [j, [sender, body]] of lines.entries()) {
      await prisma.message.create({ data: { conversationId: conv.id, senderId: sender, clientId: `seed-${k}-${j}`, body, createdAt: new Date(now - (lines.length - j) * 600_000 - k * 7200_000), deliveredAt: new Date() } });
    }
    await prisma.investmentPipeline.create({ data: { investorId: invId, startupId: agro.id, stage: 'MATCHED' } });
  }
  // Investors who already liked the demo founder (swiping right on them creates a match).
  for (const invId of [investors[5], investors[6]]) await prisma.swipe.create({ data: { actorId: invId, targetUserId: founders[0], direction: 'INTERESTED', targetStartupId: agro.id } });
  // Founders who already liked the demo investor.
  for (const fId of [founders[2], founders[9]]) await prisma.swipe.create({ data: { actorId: fId, targetUserId: investors[0], direction: 'INTERESTED' } });

  for (const [k, p] of POSTS.entries()) {
    const author = 'i' in p && p.i !== undefined ? founders[p.i] : investors[(p as any).inv];
    const post = await prisma.post.create({ data: { authorId: author, category: p.cat as any, body: p.body, isDemo: true, createdAt: new Date(now - k * 5 * 3600_000), likeCount: 2 } });
    await prisma.postLike.createMany({ data: [{ postId: post.id, userId: investors[3] }, { postId: post.id, userId: founders[5] }] });
  }
  await prisma.follow.createMany({ data: [{ followerId: founders[0], followingId: investors[0] }, { followerId: investors[0], followingId: founders[0] }, { followerId: founders[0], followingId: investors[4] }] });

  await prisma.notification.createMany({
    data: [
      { userId: founders[0], type: 'MATCH', title: "It's a Match!", body: 'You and Meera Iyer are now connected.', data: { route: '/matches' } },
      { userId: founders[0], type: 'NEW_FOLLOWER', title: 'New follower', body: 'Meera Iyer started following you.', data: { route: `/profile/${investors[0]}` } },
      { userId: investors[0], type: 'MATCH', title: "It's a Match!", body: 'You and Ravi Deshmukh are now connected.', data: { route: '/matches' } },
    ],
  });

  // Profile completion uses the same formula as the app; the founder profile has no hard-coded value
  // and would otherwise show "0% complete" on a fully filled demo profile.
  for (const id of [...founders, ...investors]) await recomputeCompletion(id);

  let assessed = 0;
  for (const id of founders) {
    const st = await prisma.startup.findFirstOrThrow({ where: { ownerId: id } });
    if ((await assess(st.id)) === 'ok') assessed++;
  }
  console.log(`Seeded ${founders.length} founders/startups, ${investors.length} investors, ${POSTS.length} posts.`);
  console.log(assessed ? `Created ${assessed} assessments with the rubric engine.` : 'AI service unavailable — assessments skipped (run the AI service and re-seed to include them).');
  console.log(`Demo logins: founder@demo.foundermatch.dev / investor@demo.foundermatch.dev  (password: ${process.env.SEED_DEMO_PASSWORD ? '$SEED_DEMO_PASSWORD' : PASSWORD})`);
}

main()
  .catch((e) => {
    console.error(e);
    process.exit(1);
  })
  .finally(() => prisma.$disconnect());

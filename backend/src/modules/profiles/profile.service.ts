import type { FounderProfile, InvestorProfile, Prisma, Startup, StartupMetrics, User, Visibility } from '@prisma/client';
import { prisma } from '../../services/prisma';
import { activeMatchBetween } from '../../services/safety';
import { urlFor } from '../../services/storage';
import { num } from '../../utilities/http';

export const INDUSTRIES = [
  ['ai', 'Artificial Intelligence'],
  ['saas', 'SaaS'],
  ['fintech', 'FinTech'],
  ['healthtech', 'HealthTech'],
  ['edtech', 'EdTech'],
  ['agritech', 'AgriTech'],
  ['climate', 'Climate & CleanTech'],
  ['ecommerce', 'E-commerce'],
  ['logistics', 'Logistics'],
  ['mobility', 'Mobility'],
  ['consumer', 'Consumer'],
  ['deeptech', 'DeepTech'],
  ['gaming', 'Gaming & Media'],
  ['proptech', 'PropTech'],
  ['cybersecurity', 'Cybersecurity'],
  ['biotech', 'BioTech'],
] as const;

const filled = (v: unknown) =>
  v !== null && v !== undefined && !(typeof v === 'string' && v.trim() === '') && !(Array.isArray(v) && v.length === 0);
const pct = (vals: unknown[]) => Math.round((vals.filter(filled).length / vals.length) * 100);

export function founderCompletion(u: User, fp: FounderProfile | null, s: (Startup & { industries?: unknown[]; metrics?: unknown[]; documents?: unknown[] }) | null) {
  return pct([
    u.avatarUrl, u.headline, u.bio, u.location, u.linkedinUrl, fp?.education, fp?.experience, fp?.skills,
    s?.name, s?.tagline, s?.description, s?.industries, s?.headquarters, s?.teamSize,
    s?.problem, s?.solution, s?.targetMarket, s?.businessModel, s?.revenueModel, s?.usp, s?.competitors,
    s?.stage, s?.fundingRequired, s?.productStatus, s?.metrics, s?.documents, s?.logoUrl,
  ]);
}

export function investorCompletion(u: User, ip: (InvestorProfile & { industries?: unknown[] }) | null) {
  return pct([
    u.avatarUrl, u.headline, u.bio, u.location, u.linkedinUrl, ip?.firmName, ip?.investorType, ip?.yearsExperience,
    ip?.thesis, ip?.minInvestment, ip?.maxInvestment, ip?.preferredStages, ip?.preferredGeographies, ip?.industries,
    ip?.portfolioCompanies,
  ]);
}

export type Access = 'OWNER' | 'MATCHED' | 'PUBLIC';

export async function accessLevel(viewerId: string, ownerId: string): Promise<Access> {
  if (viewerId === ownerId) return 'OWNER';
  return (await activeMatchBetween(viewerId, ownerId)) ? 'MATCHED' : 'PUBLIC';
}

export const canSee = (v: Visibility, a: Access) => a === 'OWNER' || v === 'PUBLIC' || (v === 'MATCHES_ONLY' && a === 'MATCHED');

export const startupInclude = {
  industries: { include: { industry: true } },
  metrics: { orderBy: { recordedAt: 'desc' }, take: 1 },
  documents: { include: { upload: true }, orderBy: { createdAt: 'asc' } },
  assessments: { orderBy: { createdAt: 'desc' }, take: 1, select: { id: true, overallScore: true, stars: true, status: true, createdAt: true, evidenceCompleteness: true } },
} satisfies Prisma.StartupInclude;

type StartupFull = Prisma.StartupGetPayload<{ include: typeof startupInclude }>;

export function metricsDto(m: StartupMetrics | undefined) {
  if (!m) return null;
  return {
    mrr: num(m.mrr), arr: num(m.arr), activeCustomers: m.activeCustomers, customerGrowthPct: num(m.customerGrowthPct),
    revenueGrowthPct: num(m.revenueGrowthPct), monthlyExpenses: num(m.monthlyExpenses), runwayMonths: m.runwayMonths,
    retentionPct: num(m.retentionPct), verified: m.verified, recordedAt: m.recordedAt,
  };
}

/** Serialises a startup, redacting confidential sections according to visibility + viewer access. */
export function startupDto(s: StartupFull, access: Access) {
  const fin = canSee(s.financialsVisibility, access);
  const deck = canSee(s.pitchDeckVisibility, access);
  const docs = s.documents
    .filter((d) => (d.kind === 'PITCH_DECK' ? deck : canSee(d.visibility, access)))
    .map((d) => ({ id: d.id, kind: d.kind, title: d.title ?? d.upload.originalName, mimeType: d.upload.mimeType, url: urlFor(d.upload), sizeBytes: d.upload.sizeBytes }));
  const latest = s.assessments[0];
  return {
    id: s.id, ownerId: s.ownerId, name: s.name, logoUrl: s.logoUrl, coverUrl: s.coverUrl, website: s.website, tagline: s.tagline,
    description: s.description, foundedAt: s.foundedAt, headquarters: s.headquarters, teamSize: s.teamSize,
    industries: s.industries.map((i) => ({ slug: i.industry.slug, name: i.industry.name })),
    problem: s.problem, solution: s.solution, targetMarket: s.targetMarket, targetCustomers: s.targetCustomers, usp: s.usp,
    competitors: s.competitors, businessModel: s.businessModel, revenueModel: s.revenueModel, stage: s.stage,
    fundingRequired: num(s.fundingRequired), currency: s.currency, productStatus: s.productStatus,
    demoVideoUrl: s.demoVideoUrl, founderIntro: s.founderIntro, status: s.status, verificationStatus: s.verificationStatus,
    financialsVisibility: s.financialsVisibility, pitchDeckVisibility: s.pitchDeckVisibility,
    fundingRaised: fin ? num(s.fundingRaised) : null,
    metrics: fin ? metricsDto(s.metrics[0]) : null,
    financialsHidden: !fin,
    documents: docs,
    pitchDeckHidden: !deck && s.documents.some((d) => d.kind === 'PITCH_DECK'),
    latestAssessment: latest ?? null,
    completion: s.completion, wizardStep: s.wizardStep, isDemo: s.isDemo, createdAt: s.createdAt, updatedAt: s.updatedAt,
  };
}

export const userInclude = {
  founderProfile: true,
  investorProfile: { include: { industries: { include: { industry: true } } } },
  startups: { include: startupInclude, orderBy: { createdAt: 'asc' }, take: 1 },
} satisfies Prisma.UserInclude;

type UserFull = Prisma.UserGetPayload<{ include: typeof userInclude }>;

export function investorDto(ip: UserFull['investorProfile']) {
  if (!ip) return null;
  return {
    firmName: ip.firmName, investorType: ip.investorType, yearsExperience: ip.yearsExperience, thesis: ip.thesis,
    minInvestment: num(ip.minInvestment), maxInvestment: num(ip.maxInvestment), currency: ip.currency,
    preferredStages: (ip.preferredStages as string[] | null) ?? [], preferredGeographies: (ip.preferredGeographies as string[] | null) ?? [],
    portfolioCompanies: (ip.portfolioCompanies as string[] | null) ?? [], mentorshipAvailable: ip.mentorshipAvailable,
    verificationStatus: ip.verificationStatus, industries: ip.industries.map((i) => ({ slug: i.industry.slug, name: i.industry.name })),
    completion: ip.completion, wizardStep: ip.wizardStep,
  };
}

export function profileDto(u: UserFull, access: Access) {
  const s = u.startups[0];
  return {
    id: u.id, fullName: u.fullName, role: u.role, avatarUrl: u.avatarUrl, coverUrl: u.coverUrl, headline: u.headline, bio: u.bio,
    location: u.location, linkedinUrl: u.linkedinUrl, website: u.website, isDemo: u.isDemo,
    verified: u.investorProfile?.verificationStatus === 'VERIFIED' || s?.verificationStatus === 'VERIFIED',
    lastActiveAt: u.showOnlineStatus ? u.lastActiveAt : null,
    founder: u.founderProfile
      ? { education: u.founderProfile.education, experience: u.founderProfile.experience, skills: (u.founderProfile.skills as string[] | null) ?? [], completion: u.founderProfile.completion, wizardStep: u.founderProfile.wizardStep }
      : null,
    investor: investorDto(u.investorProfile),
    startup: s ? startupDto(s, access) : null,
    access,
  };
}

export async function loadProfile(userId: string) {
  return prisma.user.findUnique({ where: { id: userId }, include: userInclude });
}

export async function recomputeCompletion(userId: string) {
  const u = await prisma.user.findUniqueOrThrow({
    where: { id: userId },
    include: { founderProfile: true, investorProfile: { include: { industries: true } }, startups: { include: { industries: true, metrics: true, documents: true }, take: 1 } },
  });
  if (u.role === 'FOUNDER') {
    const s = u.startups[0] ?? null;
    const c = founderCompletion(u, u.founderProfile, s);
    if (u.founderProfile) await prisma.founderProfile.update({ where: { userId }, data: { completion: c } });
    if (s) await prisma.startup.update({ where: { id: s.id }, data: { completion: c } });
    return c;
  }
  if (u.role === 'INVESTOR') {
    const c = investorCompletion(u, u.investorProfile);
    if (u.investorProfile) await prisma.investorProfile.update({ where: { userId }, data: { completion: c } });
    return c;
  }
  return 0;
}

export async function industryIds(slugs: string[]) {
  const rows = await prisma.industry.findMany({ where: { slug: { in: slugs } }, select: { id: true } });
  return rows.map((r) => r.id);
}

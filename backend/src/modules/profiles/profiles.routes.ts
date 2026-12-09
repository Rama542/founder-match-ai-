import { Router } from 'express';
import { z } from 'zod';
import { authenticate, me } from '../../middleware/authenticate';
import { body, idParam } from '../../middleware/validate';
import { prisma } from '../../services/prisma';
import { blockedIds } from '../../services/safety';
import { AppError, Errors, ah, ok } from '../../utilities/http';
import { meDto } from '../auth/auth.service';
import { INDUSTRIES, accessLevel, industryIds, loadProfile, profileDto, recomputeCompletion } from './profile.service';

export const profilesRouter = Router();
export const industriesRouter = Router();

industriesRouter.get(
  '/',
  ah(async (_req, res) => ok(res, await prisma.industry.findMany({ orderBy: { name: 'asc' }, select: { slug: true, name: true } }))),
);

const url = z.string().trim().url('Enter a valid URL').max(512).regex(/^https?:\/\//, 'URL must start with http(s)://');
const optUrl = url.nullable().optional().or(z.literal('').transform(() => null));
const text = (max: number) => z.string().trim().max(max).nullable().optional();
export const STAGES = ['IDEA', 'PRE_SEED', 'SEED', 'SERIES_A', 'SERIES_B_PLUS'] as const;

profilesRouter.use(authenticate);

profilesRouter.get(
  '/me',
  ah(async (req, res) => {
    const u = await loadProfile(me(req).id);
    if (!u) throw Errors.notFound('User');
    return ok(res, { account: meDto(u), profile: profileDto(u, 'OWNER') });
  }),
);

profilesRouter.patch(
  '/me',
  ah(async (req, res) => {
    const input = body(
      req,
      z.object({
        fullName: z.string().trim().min(2).max(120).optional(),
        headline: text(160),
        bio: text(2000),
        location: text(120),
        linkedinUrl: optUrl,
        website: optUrl,
        avatarUrl: optUrl,
        coverUrl: optUrl,
        discoverable: z.boolean().optional(),
        showOnlineStatus: z.boolean().optional(),
        showReadReceipts: z.boolean().optional(),
        aiProcessingConsent: z.boolean().optional(),
      }),
    );
    await prisma.user.update({ where: { id: me(req).id }, data: input });
    await recomputeCompletion(me(req).id);
    const u = (await loadProfile(me(req).id))!;
    return ok(res, { account: meDto(u), profile: profileDto(u, 'OWNER') }, 'Profile updated');
  }),
);

profilesRouter.post(
  '/me/role',
  ah(async (req, res) => {
    const { role } = body(req, z.object({ role: z.enum(['FOUNDER', 'INVESTOR', 'MENTOR']) }));
    const user = await prisma.user.findUniqueOrThrow({ where: { id: me(req).id } });
    if (user.role && user.role !== role && user.profileCompleted) {
      throw new AppError(409, 'ROLE_LOCKED', 'Your role cannot be changed after your profile is published');
    }
    await prisma.$transaction(async (tx) => {
      await tx.user.update({ where: { id: user.id }, data: { role } });
      if (role === 'FOUNDER') await tx.founderProfile.upsert({ where: { userId: user.id }, create: { userId: user.id }, update: {} });
      if (role === 'INVESTOR') await tx.investorProfile.upsert({ where: { userId: user.id }, create: { userId: user.id }, update: {} });
      if (role === 'MENTOR') await tx.mentorProfile.upsert({ where: { userId: user.id }, create: { userId: user.id }, update: {} });
    });
    const u = (await loadProfile(user.id))!;
    // Role is embedded in access tokens: the client should refresh its session after this call.
    return ok(res, { account: meDto(u), profile: profileDto(u, 'OWNER'), refreshRequired: true }, 'Role saved');
  }),
);

profilesRouter.patch(
  '/me/founder',
  ah(async (req, res) => {
    if (me(req).role !== 'FOUNDER') throw Errors.forbidden('Only founders can edit a founder profile');
    const input = body(
      req,
      z.object({
        education: text(2000),
        experience: text(4000),
        skills: z.array(z.string().trim().min(1).max(40)).max(25).optional(),
        wizardStep: z.number().int().min(1).max(6).optional(),
      }),
    );
    await prisma.founderProfile.upsert({ where: { userId: me(req).id }, create: { userId: me(req).id, ...input }, update: input });
    const completion = await recomputeCompletion(me(req).id);
    return ok(res, { completion }, 'Draft saved');
  }),
);

profilesRouter.patch(
  '/me/investor',
  ah(async (req, res) => {
    if (me(req).role !== 'INVESTOR') throw Errors.forbidden('Only investors can edit an investor profile');
    const input = body(
      req,
      z
        .object({
          firmName: text(160),
          investorType: z.enum(['ANGEL', 'VENTURE_CAPITAL', 'MICRO_VC', 'CORPORATE_VC', 'ACCELERATOR', 'INCUBATOR']).nullable().optional(),
          yearsExperience: z.number().int().min(0).max(70).nullable().optional(),
          thesis: text(4000),
          minInvestment: z.number().nonnegative().max(1e15).nullable().optional(),
          maxInvestment: z.number().nonnegative().max(1e15).nullable().optional(),
          currency: z.string().length(3).toUpperCase().optional(),
          preferredStages: z.array(z.enum(STAGES)).max(5).optional(),
          preferredGeographies: z.array(z.string().trim().min(1).max(60)).max(20).optional(),
          portfolioCompanies: z.array(z.string().trim().min(1).max(80)).max(50).optional(),
          mentorshipAvailable: z.boolean().optional(),
          industries: z.array(z.string().max(64)).max(16).optional(),
          wizardStep: z.number().int().min(1).max(6).optional(),
        })
        .refine((v) => v.minInvestment == null || v.maxInvestment == null || v.minInvestment <= v.maxInvestment, {
          message: 'Minimum investment must not exceed maximum',
          path: ['minInvestment'],
        }),
    );
    const { industries, ...data } = input;
    const userId = me(req).id;
    await prisma.$transaction(async (tx) => {
      await tx.investorProfile.upsert({ where: { userId }, create: { userId, ...data }, update: data });
      if (industries) {
        const ids = await industryIds(industries);
        await tx.investorIndustry.deleteMany({ where: { investorId: userId } });
        if (ids.length) await tx.investorIndustry.createMany({ data: ids.map((industryId) => ({ investorId: userId, industryId })) });
      }
    });
    const completion = await recomputeCompletion(userId);
    return ok(res, { completion }, 'Draft saved');
  }),
);

/** Publishes the profile once the minimum information required for matchmaking is present. */
profilesRouter.post(
  '/me/publish',
  ah(async (req, res) => {
    const u = (await loadProfile(me(req).id))!;
    const missing: string[] = [];
    if (u.role === 'FOUNDER') {
      const s = u.startups[0];
      if (!s) missing.push('startup');
      else {
        if (!s.name) missing.push('startup name');
        if (!s.industries.length) missing.push('industry');
        if (!s.stage) missing.push('funding stage');
        if (!s.description) missing.push('startup description');
      }
    } else if (u.role === 'INVESTOR') {
      const ip = u.investorProfile;
      if (!ip?.investorType) missing.push('investor type');
      if (!ip?.industries.length) missing.push('preferred sectors');
      if (!(ip?.preferredStages as string[] | null)?.length) missing.push('preferred stages');
    } else if (!u.role) {
      missing.push('role');
    }
    if (!u.headline) missing.push('professional headline');
    if (missing.length) throw new AppError(400, 'PROFILE_INCOMPLETE', `Please complete: ${missing.join(', ')}`, { missing });
    await prisma.$transaction(async (tx) => {
      // Publishing counts as activity so new members surface in "Recently Active".
      await tx.user.update({ where: { id: u.id }, data: { profileCompleted: true, lastActiveAt: new Date() } });
      if (u.role === 'FOUNDER') await tx.startup.update({ where: { id: u.startups[0].id }, data: { status: 'PUBLISHED' } });
    });
    const fresh = (await loadProfile(u.id))!;
    return ok(res, { account: meDto(fresh), profile: profileDto(fresh, 'OWNER') }, 'Profile published');
  }),
);

profilesRouter.get(
  '/:id',
  ah(async (req, res) => {
    const id = idParam(req);
    const viewer = me(req).id;
    if ((await blockedIds(viewer)).includes(id)) throw Errors.notFound('Profile');
    const u = await loadProfile(id);
    if (!u || u.status !== 'ACTIVE' || (!u.profileCompleted && id !== viewer)) throw Errors.notFound('Profile');
    const access = await accessLevel(viewer, id);
    const [shortlisted, following, followers] = await Promise.all([
      prisma.shortlist.count({ where: { ownerId: viewer, targetUserId: id } }),
      prisma.follow.count({ where: { followerId: viewer, followingId: id } }),
      prisma.follow.count({ where: { followingId: id } }),
    ]);
    return ok(res, { ...profileDto(u, access), shortlisted: shortlisted > 0, following: following > 0, followerCount: followers });
  }),
);

export { INDUSTRIES };

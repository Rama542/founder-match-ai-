import { Router } from 'express';
import { Prisma } from '@prisma/client';
import { z } from 'zod';
import { authenticate, me } from '../../middleware/authenticate';
import { query } from '../../middleware/validate';
import { prisma } from '../../services/prisma';
import { blockedIds } from '../../services/safety';
import { ah, num, ok } from '../../utilities/http';

export const searchRouter = Router();
searchRouter.use(authenticate);

/** Builds a safe InnoDB boolean-mode query: each term becomes a required prefix match. */
function booleanQuery(q: string) {
  return q
    .replace(/[^\p{L}\p{N}\s]/gu, ' ')
    .split(/\s+/)
    .filter((t) => t.length >= 2)
    .slice(0, 8)
    .map((t) => `+${t}*`)
    .join(' ');
}

const userCard = { id: true, fullName: true, avatarUrl: true, headline: true, role: true, location: true, isDemo: true } as const;

searchRouter.get(
  '/',
  ah(async (req, res) => {
    const { q, type, limit } = query(
      req,
      z.object({
        q: z.string().trim().min(1).max(80),
        type: z.enum(['all', 'founders', 'investors', 'startups', 'posts', 'industries']).default('all'),
        limit: z.coerce.number().int().min(1).max(30).default(10),
      }),
    );
    const uid = me(req).id;
    const blocked = await blockedIds(uid);
    const notIn = blocked.length ? blocked : ['-'];
    const bq = booleanQuery(q);
    const like = `%${q}%`;
    const want = (t: string) => type === 'all' || type === t;
    const out: Record<string, unknown[]> = {};

    // Full-text (indexed) search with a LIKE fallback for very short queries. All values are parameterised.
    const userIds = async (role: 'FOUNDER' | 'INVESTOR') => {
      const rows = bq
        ? await prisma.$queryRaw<{ id: string }[]>`
            SELECT u.id FROM users u LEFT JOIN investor_profiles ip ON ip.userId = u.id
            WHERE u.role = ${role} AND u.status = 'ACTIVE' AND u.profileCompleted = 1 AND u.discoverable = 1
              AND u.id NOT IN (${Prisma.join(notIn)})
              AND (MATCH(u.fullName, u.headline) AGAINST (${bq} IN BOOLEAN MODE)
                   OR MATCH(ip.firmName, ip.thesis) AGAINST (${bq} IN BOOLEAN MODE))
            LIMIT ${limit}`
        : await prisma.$queryRaw<{ id: string }[]>`
            SELECT u.id FROM users u WHERE u.role = ${role} AND u.status = 'ACTIVE' AND u.profileCompleted = 1
              AND u.discoverable = 1 AND u.id NOT IN (${Prisma.join(notIn)}) AND u.fullName LIKE ${like} LIMIT ${limit}`;
      return rows.map((r) => r.id);
    };

    if (want('founders')) {
      const ids = await userIds('FOUNDER');
      out.founders = await prisma.user.findMany({ where: { id: { in: ids } }, select: { ...userCard, startups: { take: 1, select: { id: true, name: true, logoUrl: true } } } });
    }
    if (want('investors')) {
      const ids = await userIds('INVESTOR');
      out.investors = await prisma.user.findMany({ where: { id: { in: ids } }, select: { ...userCard, investorProfile: { select: { firmName: true, investorType: true } } } });
    }
    if (want('startups')) {
      const rows = bq
        ? await prisma.$queryRaw<{ id: string }[]>`
            SELECT s.id FROM startups s WHERE s.status = 'PUBLISHED' AND s.ownerId NOT IN (${Prisma.join(notIn)})
              AND MATCH(s.name, s.tagline, s.description) AGAINST (${bq} IN BOOLEAN MODE) LIMIT ${limit}`
        : await prisma.$queryRaw<{ id: string }[]>`
            SELECT s.id FROM startups s WHERE s.status = 'PUBLISHED' AND s.ownerId NOT IN (${Prisma.join(notIn)}) AND s.name LIKE ${like} LIMIT ${limit}`;
      const st = await prisma.startup.findMany({
        where: { id: { in: rows.map((r) => r.id) } },
        select: { id: true, name: true, tagline: true, logoUrl: true, stage: true, fundingRequired: true, currency: true, ownerId: true, industries: { include: { industry: true } } },
      });
      out.startups = st.map((s) => ({ ...s, fundingRequired: num(s.fundingRequired), industries: s.industries.map((i) => i.industry.name) }));
    }
    if (want('posts')) {
      const rows = bq
        ? await prisma.$queryRaw<{ id: string }[]>`
            SELECT p.id FROM posts p WHERE p.deletedAt IS NULL AND p.status = 'VISIBLE' AND p.authorId NOT IN (${Prisma.join(notIn)})
              AND MATCH(p.body) AGAINST (${bq} IN BOOLEAN MODE) ORDER BY p.createdAt DESC LIMIT ${limit}`
        : [];
      out.posts = await prisma.post.findMany({
        where: { id: { in: rows.map((r) => r.id) } },
        select: { id: true, body: true, category: true, createdAt: true, likeCount: true, commentCount: true, author: { select: userCard } },
        orderBy: { createdAt: 'desc' },
      });
    }
    if (want('industries')) {
      out.industries = await prisma.industry.findMany({ where: { OR: [{ name: { contains: q } }, { slug: { contains: q.toLowerCase() } }] }, take: limit });
    }
    await prisma.searchHistory.create({ data: { userId: uid, query: q.slice(0, 120) } });
    return ok(res, out);
  }),
);

searchRouter.get(
  '/suggestions',
  ah(async (req, res) => {
    const { q } = query(req, z.object({ q: z.string().trim().max(80).default('') }));
    const uid = me(req).id;
    const [recent, industries, names] = await Promise.all([
      prisma.searchHistory.findMany({ where: { userId: uid, ...(q ? { query: { startsWith: q } } : {}) }, orderBy: { createdAt: 'desc' }, take: 20, distinct: ['query'] }),
      prisma.industry.findMany({ where: q ? { name: { startsWith: q } } : {}, take: 5 }),
      q ? prisma.startup.findMany({ where: { status: 'PUBLISHED', name: { startsWith: q } }, select: { name: true }, take: 5 }) : Promise.resolve([]),
    ]);
    return ok(res, {
      recent: recent.slice(0, 8).map((r) => r.query),
      suggestions: [...industries.map((i) => i.name), ...names.map((n) => n.name)],
    });
  }),
);

searchRouter.get(
  '/history',
  ah(async (req, res) => ok(res, await prisma.searchHistory.findMany({ where: { userId: me(req).id }, orderBy: { createdAt: 'desc' }, take: 50 }))),
);

searchRouter.delete(
  '/history',
  ah(async (req, res) => {
    await prisma.searchHistory.deleteMany({ where: { userId: me(req).id } });
    return ok(res, null, 'Search history cleared');
  }),
);

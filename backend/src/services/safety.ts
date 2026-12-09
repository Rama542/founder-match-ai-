import { prisma } from './prisma';

/** IDs of users that `userId` has blocked or been blocked by (both directions). */
export async function blockedIds(userId: string): Promise<string[]> {
  const rows = await prisma.blockedUser.findMany({
    where: { OR: [{ blockerId: userId }, { blockedId: userId }] },
    select: { blockerId: true, blockedId: true },
  });
  return rows.map((r) => (r.blockerId === userId ? r.blockedId : r.blockerId));
}

export async function isBlockedBetween(a: string, b: string): Promise<boolean> {
  const n = await prisma.blockedUser.count({
    where: { OR: [{ blockerId: a, blockedId: b }, { blockerId: b, blockedId: a }] },
  });
  return n > 0;
}

/** Ordered pair used for the unique (userAId, userBId) match constraint. */
export const pair = (a: string, b: string): [string, string] => (a < b ? [a, b] : [b, a]);

export async function activeMatchBetween(a: string, b: string) {
  const [userAId, userBId] = pair(a, b);
  return prisma.match.findFirst({ where: { userAId, userBId, status: 'ACTIVE' } });
}

export async function audit(actorId: string | null, action: string, entity?: string, entityId?: string, meta?: object, ip?: string) {
  await prisma.auditLog.create({ data: { actorId, action, entity, entityId, meta: meta as any, ipAddress: ip } });
}

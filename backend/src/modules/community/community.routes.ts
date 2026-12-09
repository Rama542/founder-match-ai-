import { Router } from 'express';
import { Prisma } from '@prisma/client';
import { z } from 'zod';
import { authenticate, me } from '../../middleware/authenticate';
import { body, idParam, query } from '../../middleware/validate';
import { notify } from '../../services/notifier';
import { prisma } from '../../services/prisma';
import { blockedIds, isBlockedBetween } from '../../services/safety';
import { urlFor } from '../../services/storage';
import { AppError, Errors, ah, ok } from '../../utilities/http';

export const postsRouter = Router();
export const commentsRouter = Router();
export const followsRouter = Router();
postsRouter.use(authenticate);
commentsRouter.use(authenticate);
followsRouter.use(authenticate);

const CATEGORIES = ['GENERAL', 'STARTUP_UPDATE', 'MILESTONE', 'FUNDING', 'PRODUCT_LAUNCH', 'INSIGHT'] as const;
const authorSel = { id: true, fullName: true, avatarUrl: true, headline: true, role: true, isDemo: true } as const;
const postInclude = (uid: string) =>
  ({
    author: { select: authorSel },
    media: { include: { upload: true }, orderBy: { position: 'asc' } },
    pollOptions: { include: { _count: { select: { votes: true } } }, orderBy: { position: 'asc' } },
    likes: { where: { userId: uid }, select: { userId: true } },
    bookmarks: { where: { userId: uid }, select: { userId: true } },
  }) satisfies Prisma.PostInclude;

type PostFull = Prisma.PostGetPayload<{ include: ReturnType<typeof postInclude> }>;

async function postDto(p: PostFull, uid: string) {
  const myVote = p.pollOptions.length ? await prisma.pollVote.findUnique({ where: { postId_userId: { postId: p.id, userId: uid } } }) : null;
  return {
    id: p.id,
    author: p.author,
    category: p.category,
    body: p.body,
    media: p.media.map((m) => ({ id: m.id, url: urlFor(m.upload), mimeType: m.upload.mimeType })),
    poll: p.pollOptions.length
      ? { options: p.pollOptions.map((o) => ({ id: o.id, label: o.label, votes: o._count.votes })), myVote: myVote?.optionId ?? null, totalVotes: p.pollOptions.reduce((a, o) => a + o._count.votes, 0) }
      : null,
    likeCount: p.likeCount,
    commentCount: p.commentCount,
    likedByMe: p.likes.length > 0,
    bookmarkedByMe: p.bookmarks.length > 0,
    isMine: p.authorId === uid,
    isDemo: p.isDemo,
    editedAt: p.editedAt,
    createdAt: p.createdAt,
  };
}

// Lightweight automated moderation: blocks obvious spam patterns. Human review happens via reports.
const BANNED = [/\bguaranteed returns?\b/i, /\bdouble your money\b/i, /\bwire me\b/i];
function moderate(text: string) {
  const links = (text.match(/https?:\/\//g) ?? []).length;
  if (links > 5 || BANNED.some((r) => r.test(text))) {
    throw new AppError(400, 'CONTENT_REJECTED', 'This content looks like spam or a prohibited financial solicitation');
  }
}

async function visiblePost(id: string, uid: string) {
  const p = await prisma.post.findUnique({ where: { id } });
  if (!p || p.deletedAt || (p.status === 'HIDDEN' && p.authorId !== uid) || (await isBlockedBetween(uid, p.authorId))) throw Errors.notFound('Post');
  return p;
}

postsRouter.get(
  '/',
  ah(async (req, res) => {
    const q = query(
      req,
      z.object({
        feed: z.enum(['for_you', 'following', 'startups', 'investors', 'funding', 'launches', 'insights', 'bookmarks']).default('for_you'),
        authorId: z.string().max(64).optional(),
        cursor: z.string().max(64).optional(),
        limit: z.coerce.number().int().min(1).max(30).default(15),
      }),
    );
    const uid = me(req).id;
    const blocked = await blockedIds(uid);
    const where: Prisma.PostWhereInput = { deletedAt: null, status: 'VISIBLE', authorId: { notIn: blocked } };
    if (q.authorId) where.author = { id: q.authorId };
    switch (q.feed) {
      case 'following': {
        const f = await prisma.follow.findMany({ where: { followerId: uid }, select: { followingId: true } });
        where.authorId = { in: f.map((x) => x.followingId), notIn: blocked };
        break;
      }
      case 'startups': where.author = { role: 'FOUNDER' }; break;
      case 'investors': where.author = { role: 'INVESTOR' }; break;
      case 'funding': where.category = 'FUNDING'; break;
      case 'launches': where.category = 'PRODUCT_LAUNCH'; break;
      case 'insights': where.category = 'INSIGHT'; break;
      case 'bookmarks': where.bookmarks = { some: { userId: uid } }; break;
    }
    const rows = await prisma.post.findMany({
      where,
      include: postInclude(uid),
      orderBy: [{ createdAt: 'desc' }, { id: 'desc' }],
      take: q.limit + 1,
      ...(q.cursor ? { cursor: { id: q.cursor }, skip: 1 } : {}),
    });
    const hasMore = rows.length > q.limit;
    const page = hasMore ? rows.slice(0, q.limit) : rows;
    return ok(res, { items: await Promise.all(page.map((p) => postDto(p, uid))), nextCursor: hasMore ? page[page.length - 1].id : null });
  }),
);

postsRouter.get(
  '/:id',
  ah(async (req, res) => {
    const uid = me(req).id;
    await visiblePost(idParam(req), uid);
    const p = await prisma.post.findUniqueOrThrow({ where: { id: idParam(req) }, include: postInclude(uid) });
    return ok(res, await postDto(p, uid));
  }),
);

postsRouter.post(
  '/',
  ah(async (req, res) => {
    const input = body(
      req,
      z.object({
        category: z.enum(CATEGORIES).default('GENERAL'),
        body: z.string().trim().min(1, 'Write something to share').max(3000),
        mediaUploadIds: z.array(z.string().max(64)).max(4).default([]),
        pollOptions: z.array(z.string().trim().min(1).max(120)).min(2).max(4).optional(),
      }),
    );
    moderate(input.body);
    const uid = me(req).id;
    const uploads = input.mediaUploadIds.length ? await prisma.upload.findMany({ where: { id: { in: input.mediaUploadIds }, ownerId: uid } }) : [];
    if (uploads.length !== input.mediaUploadIds.length || uploads.some((u) => !u.mimeType.startsWith('image/') || u.visibility !== 'PUBLIC')) {
      throw Errors.badRequest('Invalid media attachments');
    }
    const p = await prisma.post.create({
      data: {
        authorId: uid,
        category: input.category,
        body: input.body,
        media: { create: input.mediaUploadIds.map((uploadId, position) => ({ uploadId, position })) },
        pollOptions: input.pollOptions ? { create: input.pollOptions.map((label, position) => ({ label, position })) } : undefined,
      },
      include: postInclude(uid),
    });
    return ok(res, await postDto(p, uid), 'Post published', 201);
  }),
);

postsRouter.patch(
  '/:id',
  ah(async (req, res) => {
    const uid = me(req).id;
    const p = await visiblePost(idParam(req), uid);
    if (p.authorId !== uid) throw Errors.forbidden('You can only edit your own posts');
    const input = body(req, z.object({ body: z.string().trim().min(1).max(3000).optional(), category: z.enum(CATEGORIES).optional() }));
    if (input.body) moderate(input.body);
    const updated = await prisma.post.update({ where: { id: p.id }, data: { ...input, editedAt: new Date() }, include: postInclude(uid) });
    return ok(res, await postDto(updated, uid), 'Post updated');
  }),
);

postsRouter.delete(
  '/:id',
  ah(async (req, res) => {
    const uid = me(req).id;
    const p = await prisma.post.findUnique({ where: { id: idParam(req) } });
    if (!p || p.deletedAt) throw Errors.notFound('Post');
    if (p.authorId !== uid && me(req).role !== 'ADMIN') throw Errors.forbidden('You can only delete your own posts');
    await prisma.post.update({ where: { id: p.id }, data: { deletedAt: new Date() } });
    return ok(res, null, 'Post deleted');
  }),
);

postsRouter.post(
  '/:id/like',
  ah(async (req, res) => {
    const uid = me(req).id;
    const p = await visiblePost(idParam(req), uid);
    try {
      const [, updated] = await prisma.$transaction([
        prisma.postLike.create({ data: { postId: p.id, userId: uid } }),
        prisma.post.update({ where: { id: p.id }, data: { likeCount: { increment: 1 } } }),
      ]);
      if (p.authorId !== uid) {
        const liker = await prisma.user.findUniqueOrThrow({ where: { id: uid }, select: { fullName: true } });
        await notify(p.authorId, 'POST_LIKE', 'New like', `${liker.fullName} liked your post.`, { postId: p.id, route: `/community/posts/${p.id}` });
      }
      return ok(res, { liked: true, likeCount: updated.likeCount });
    } catch (e) {
      if (e instanceof Prisma.PrismaClientKnownRequestError && e.code === 'P2002') {
        // Duplicate like — idempotent.
        return ok(res, { liked: true, likeCount: p.likeCount });
      }
      throw e;
    }
  }),
);

postsRouter.delete(
  '/:id/like',
  ah(async (req, res) => {
    const uid = me(req).id;
    const p = await visiblePost(idParam(req), uid);
    const updated = await prisma.$transaction(async (tx) => {
      const r = await tx.postLike.deleteMany({ where: { postId: p.id, userId: uid } });
      return r.count ? tx.post.update({ where: { id: p.id }, data: { likeCount: { decrement: 1 } } }) : p;
    });
    return ok(res, { liked: false, likeCount: updated.likeCount });
  }),
);

postsRouter.post(
  '/:id/bookmark',
  ah(async (req, res) => {
    const uid = me(req).id;
    const p = await visiblePost(idParam(req), uid);
    await prisma.bookmark.upsert({ where: { userId_postId: { userId: uid, postId: p.id } }, create: { userId: uid, postId: p.id }, update: {} });
    return ok(res, { bookmarked: true });
  }),
);

postsRouter.delete(
  '/:id/bookmark',
  ah(async (req, res) => {
    await prisma.bookmark.deleteMany({ where: { userId: me(req).id, postId: idParam(req) } });
    return ok(res, { bookmarked: false });
  }),
);

postsRouter.post(
  '/:id/poll/vote',
  ah(async (req, res) => {
    const uid = me(req).id;
    const p = await visiblePost(idParam(req), uid);
    const { optionId } = body(req, z.object({ optionId: z.string().max(64) }));
    const opt = await prisma.pollOption.findFirst({ where: { id: optionId, postId: p.id } });
    if (!opt) throw Errors.notFound('Poll option');
    await prisma.pollVote.upsert({ where: { postId_userId: { postId: p.id, userId: uid } }, create: { postId: p.id, userId: uid, optionId }, update: { optionId } });
    const full = await prisma.post.findUniqueOrThrow({ where: { id: p.id }, include: postInclude(uid) });
    return ok(res, await postDto(full, uid), 'Vote recorded');
  }),
);

postsRouter.get(
  '/:id/comments',
  ah(async (req, res) => {
    const uid = me(req).id;
    const p = await visiblePost(idParam(req), uid);
    const blocked = await blockedIds(uid);
    const rows = await prisma.comment.findMany({
      where: { postId: p.id, deletedAt: null, authorId: { notIn: blocked } },
      include: { author: { select: authorSel } },
      orderBy: { createdAt: 'asc' },
      take: 300,
    });
    return ok(res, rows.map((c) => ({ id: c.id, body: c.body, parentId: c.parentId, author: c.author, createdAt: c.createdAt, isMine: c.authorId === uid })));
  }),
);

postsRouter.post(
  '/:id/comments',
  ah(async (req, res) => {
    const uid = me(req).id;
    const p = await visiblePost(idParam(req), uid);
    const input = body(req, z.object({ body: z.string().trim().min(1).max(1000), parentId: z.string().max(64).optional() }));
    moderate(input.body);
    if (input.parentId) {
      const parent = await prisma.comment.findFirst({ where: { id: input.parentId, postId: p.id, deletedAt: null } });
      if (!parent) throw Errors.notFound('Comment');
    }
    const [c] = await prisma.$transaction([
      prisma.comment.create({ data: { postId: p.id, authorId: uid, body: input.body, parentId: input.parentId }, include: { author: { select: authorSel } } }),
      prisma.post.update({ where: { id: p.id }, data: { commentCount: { increment: 1 } } }),
    ]);
    if (p.authorId !== uid) {
      await notify(p.authorId, 'POST_COMMENT', 'New comment', `${c.author.fullName} commented on your post.`, { postId: p.id, route: `/community/posts/${p.id}` });
    }
    return ok(res, { id: c.id, body: c.body, parentId: c.parentId, author: c.author, createdAt: c.createdAt, isMine: true }, 'Comment added', 201);
  }),
);

commentsRouter.delete(
  '/:id',
  ah(async (req, res) => {
    const uid = me(req).id;
    const c = await prisma.comment.findUnique({ where: { id: idParam(req) }, include: { post: true } });
    if (!c || c.deletedAt) throw Errors.notFound('Comment');
    if (c.authorId !== uid && c.post.authorId !== uid) throw Errors.forbidden();
    await prisma.$transaction([
      prisma.comment.update({ where: { id: c.id }, data: { deletedAt: new Date() } }),
      prisma.post.update({ where: { id: c.postId }, data: { commentCount: { decrement: 1 } } }),
    ]);
    return ok(res, null, 'Comment deleted');
  }),
);

// ── Follows ──
followsRouter.post(
  '/:id/follow',
  ah(async (req, res) => {
    const uid = me(req).id;
    const target = idParam(req);
    if (target === uid) throw Errors.badRequest('You cannot follow yourself');
    const u = await prisma.user.findUnique({ where: { id: target } });
    if (!u || u.status !== 'ACTIVE' || (await isBlockedBetween(uid, target))) throw Errors.notFound('User');
    const existing = await prisma.follow.findUnique({ where: { followerId_followingId: { followerId: uid, followingId: target } } });
    if (!existing) {
      await prisma.follow.create({ data: { followerId: uid, followingId: target } });
      const f = await prisma.user.findUniqueOrThrow({ where: { id: uid }, select: { fullName: true } });
      await notify(target, 'NEW_FOLLOWER', 'New follower', `${f.fullName} started following you.`, { userId: uid, route: `/profile/${uid}` });
    }
    return ok(res, { following: true });
  }),
);

followsRouter.delete(
  '/:id/follow',
  ah(async (req, res) => {
    await prisma.follow.deleteMany({ where: { followerId: me(req).id, followingId: idParam(req) } });
    return ok(res, { following: false });
  }),
);

followsRouter.get(
  '/:id/followers',
  ah(async (req, res) => {
    const rows = await prisma.follow.findMany({ where: { followingId: idParam(req) }, include: { follower: { select: authorSel } }, take: 200, orderBy: { createdAt: 'desc' } });
    return ok(res, rows.map((r) => r.follower));
  }),
);

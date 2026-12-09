import type { Prisma } from '@prisma/client';
import { prisma } from '../../services/prisma';
import { notify } from '../../services/notifier';
import { isBlockedBetween } from '../../services/safety';
import { urlFor } from '../../services/storage';
import { emitToUser, isOnline } from '../../sockets/io';
import { AppError, Errors } from '../../utilities/http';

export const messageInclude = { attachments: { include: { upload: true } } } satisfies Prisma.MessageInclude;
type MessageFull = Prisma.MessageGetPayload<{ include: typeof messageInclude }>;

export function messageDto(m: MessageFull) {
  return {
    id: m.id,
    conversationId: m.conversationId,
    senderId: m.senderId,
    clientId: m.clientId,
    type: m.type,
    body: m.deletedAt ? '' : m.body,
    deleted: Boolean(m.deletedAt),
    createdAt: m.createdAt,
    deliveredAt: m.deliveredAt,
    readAt: m.readAt,
    attachments: m.attachments.map((a) => ({
      id: a.id,
      uploadId: a.uploadId,
      name: a.upload.originalName,
      mimeType: a.upload.mimeType,
      sizeBytes: a.upload.sizeBytes,
      url: urlFor(a.upload),
    })),
  };
}

/**
 * Authorises a user for a conversation: must be a member, the underlying match must be
 * ACTIVE, and neither party may have blocked the other. Returns the other member's id.
 */
export async function authorizeConversation(userId: string, conversationId: string, forWrite = false) {
  const c = await prisma.conversation.findUnique({ where: { id: conversationId }, include: { members: true, match: true } });
  if (!c || !c.members.some((m) => m.userId === userId)) throw Errors.notFound('Conversation');
  const other = c.members.find((m) => m.userId !== userId)?.userId;
  if (!other) throw Errors.notFound('Conversation');
  if (forWrite) {
    if (!c.match || c.match.status !== 'ACTIVE') throw new AppError(403, 'NOT_CONNECTED', 'You can only message active matches');
    if (await isBlockedBetween(userId, other)) throw new AppError(403, 'BLOCKED', 'Messaging is unavailable for this conversation');
  }
  return { conversation: c, otherId: other };
}

export async function sendMessage(userId: string, conversationId: string, input: { clientId: string; body: string; attachmentUploadIds?: string[] }) {
  // Idempotency: a retried send with the same clientId returns the original message.
  const dup = await prisma.message.findUnique({ where: { senderId_clientId: { senderId: userId, clientId: input.clientId } }, include: messageInclude });
  if (dup) return { message: messageDto(dup), duplicate: true };

  const { otherId } = await authorizeConversation(userId, conversationId, true);
  const uploadIds = input.attachmentUploadIds ?? [];
  if (!input.body.trim() && !uploadIds.length) throw Errors.badRequest('Message cannot be empty');
  const uploads = uploadIds.length ? await prisma.upload.findMany({ where: { id: { in: uploadIds }, ownerId: userId } }) : [];
  if (uploads.length !== uploadIds.length) throw Errors.badRequest('One or more attachments are invalid');
  const type = uploads.length ? (uploads.every((u) => u.mimeType.startsWith('image/')) ? 'IMAGE' : 'FILE') : 'TEXT';
  const now = new Date();
  const msg = await prisma.$transaction(async (tx) => {
    const m = await tx.message.create({
      data: {
        conversationId,
        senderId: userId,
        clientId: input.clientId,
        body: input.body.trim(),
        type,
        deliveredAt: isOnline(otherId) ? now : null,
        attachments: { create: uploads.map((u) => ({ uploadId: u.id })) },
      },
      include: messageInclude,
    });
    await tx.conversation.update({ where: { id: conversationId }, data: { lastMessageAt: now } });
    await tx.conversationMember.update({ where: { conversationId_userId: { conversationId, userId } }, data: { lastReadAt: now } });
    return m;
  });
  const dto = messageDto(msg);
  emitToUser(otherId, 'message:new', dto);
  emitToUser(userId, 'message:new', dto);
  if (!isOnline(otherId)) {
    const sender = await prisma.user.findUniqueOrThrow({ where: { id: userId }, select: { fullName: true } });
    await notify(otherId, 'MESSAGE', sender.fullName, type === 'TEXT' ? dto.body.slice(0, 120) : 'Sent an attachment', {
      conversationId,
      route: `/messages/${conversationId}`,
    });
  }
  return { message: dto, duplicate: false };
}

export async function markRead(userId: string, conversationId: string) {
  const { otherId } = await authorizeConversation(userId, conversationId);
  const now = new Date();
  await prisma.$transaction([
    prisma.message.updateMany({ where: { conversationId, senderId: otherId, readAt: null }, data: { readAt: now, deliveredAt: now } }),
    prisma.conversationMember.update({ where: { conversationId_userId: { conversationId, userId } }, data: { lastReadAt: now } }),
  ]);
  const reader = await prisma.user.findUniqueOrThrow({ where: { id: userId }, select: { showReadReceipts: true } });
  // Read receipts respect the reader's privacy setting.
  if (reader.showReadReceipts) emitToUser(otherId, 'message:read', { conversationId, readAt: now, readerId: userId });
  emitToUser(userId, 'conversation:read', { conversationId });
}

/** Marks queued messages as delivered when a user comes online and notifies the senders. */
export async function markDeliveredOnConnect(userId: string) {
  const pending = await prisma.message.findMany({
    where: { deliveredAt: null, senderId: { not: userId }, conversation: { members: { some: { userId } } } },
    select: { id: true, senderId: true, conversationId: true },
    take: 500,
  });
  if (!pending.length) return;
  const now = new Date();
  await prisma.message.updateMany({ where: { id: { in: pending.map((p) => p.id) } }, data: { deliveredAt: now } });
  for (const p of pending) emitToUser(p.senderId, 'message:delivered', { id: p.id, conversationId: p.conversationId, deliveredAt: now });
}

export async function unreadCounts(userId: string) {
  const members = await prisma.conversationMember.findMany({ where: { userId }, select: { conversationId: true, lastReadAt: true } });
  const out: Record<string, number> = {};
  await Promise.all(
    members.map(async (m) => {
      out[m.conversationId] = await prisma.message.count({
        where: { conversationId: m.conversationId, senderId: { not: userId }, deletedAt: null, ...(m.lastReadAt ? { createdAt: { gt: m.lastReadAt } } : {}) },
      });
    }),
  );
  return out;
}

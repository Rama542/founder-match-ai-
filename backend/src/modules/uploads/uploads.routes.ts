import { Router } from 'express';
import multer from 'multer';
import { z } from 'zod';
import { authenticate, me } from '../../middleware/authenticate';
import { idParam, query } from '../../middleware/validate';
import { prisma } from '../../services/prisma';
import { activeMatchBetween } from '../../services/safety';
import { deleteFile, saveFile, signedUrl, urlFor } from '../../services/storage';
import { Errors, ah, ok } from '../../utilities/http';
import { canSee } from '../profiles/profile.service';

export const uploadsRouter = Router();
uploadsRouter.use(authenticate);

const upload = multer({ storage: multer.memoryStorage(), limits: { fileSize: 25 * 1024 * 1024, files: 1 } });

// Purposes that are always public (rendered as images to all users) vs private-by-default.
const PUBLIC_PURPOSES = ['avatar', 'cover', 'logo', 'post', 'product'] as const;
const PRIVATE_PURPOSES = ['pitch_deck', 'document', 'chat', 'verification'] as const;

uploadsRouter.post(
  '/',
  upload.single('file'),
  ah(async (req, res) => {
    const { purpose } = query(req, z.object({ purpose: z.enum([...PUBLIC_PURPOSES, ...PRIVATE_PURPOSES]) }));
    if (!req.file) throw Errors.badRequest('No file provided (field name: "file")');
    const visibility = (PUBLIC_PURPOSES as readonly string[]).includes(purpose) ? 'PUBLIC' : 'PRIVATE';
    const saved = await saveFile(req.file.buffer, visibility);
    if (['avatar', 'cover', 'logo', 'post', 'product'].includes(purpose) && !saved.mime.startsWith('image/')) {
      await deleteFile(saved.key);
      throw Errors.badRequest('This upload must be an image');
    }
    const safeName = req.file.originalname.replace(/[^\w.\- ]+/g, '_').slice(0, 200) || 'file';
    const rec = await prisma.upload.create({
      data: { ownerId: me(req).id, storageKey: saved.key, originalName: safeName, mimeType: saved.mime, sizeBytes: req.file.size, visibility, purpose },
    });
    return ok(res, { id: rec.id, url: urlFor(rec), mimeType: rec.mimeType, sizeBytes: rec.sizeBytes, visibility, originalName: safeName }, 'Uploaded', 201);
  }),
);

/**
 * Returns a fresh short-lived signed URL for a private file after checking that the
 * requester may access it (owner, conversation member, or allowed by startup visibility).
 */
uploadsRouter.get(
  '/:id/url',
  ah(async (req, res) => {
    const userId = me(req).id;
    const u = await prisma.upload.findUnique({
      where: { id: idParam(req) },
      include: {
        attachments: { include: { message: { include: { conversation: { include: { members: true } } } } } },
        documents: { include: { startup: true } },
      },
    });
    if (!u) throw Errors.notFound('File');
    let allowed = u.visibility === 'PUBLIC' || u.ownerId === userId;
    if (!allowed) allowed = u.attachments.some((a) => a.message.conversation.members.some((m) => m.userId === userId));
    if (!allowed) {
      for (const d of u.documents) {
        const matched = (await activeMatchBetween(userId, d.startup.ownerId)) ? 'MATCHED' : 'PUBLIC';
        const v = d.kind === 'PITCH_DECK' ? d.startup.pitchDeckVisibility : d.visibility;
        if (d.startup.status === 'PUBLISHED' && canSee(v, matched)) allowed = true;
      }
    }
    if (!allowed) throw Errors.notFound('File');
    return ok(res, { url: u.visibility === 'PUBLIC' ? urlFor(u) : signedUrl(u.storageKey, 600), expiresIn: 600 });
  }),
);

uploadsRouter.delete(
  '/:id',
  ah(async (req, res) => {
    const u = await prisma.upload.findUnique({ where: { id: idParam(req) } });
    if (!u || u.ownerId !== me(req).id) throw Errors.notFound('File');
    await prisma.upload.delete({ where: { id: u.id } });
    await deleteFile(u.storageKey);
    return ok(res, null, 'File deleted');
  }),
);

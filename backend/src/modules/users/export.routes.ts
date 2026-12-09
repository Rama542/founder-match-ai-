import { Router } from 'express';
import { authenticate, me } from '../../middleware/authenticate';
import { prisma } from '../../services/prisma';
import { ah } from '../../utilities/http';

/** GDPR-style personal data export (JSON download). Secrets/hashes are excluded. */
export const exportRouter = Router();
exportRouter.get(
  '/',
  authenticate,
  ah(async (req, res) => {
    const uid = me(req).id;
    const data = await prisma.user.findUniqueOrThrow({
      where: { id: uid },
      select: {
        id: true, email: true, fullName: true, role: true, headline: true, bio: true, location: true, linkedinUrl: true, website: true, createdAt: true,
        founderProfile: true, investorProfile: true,
        startups: { include: { metrics: true, documents: true, assessments: { include: { details: true } } } },
        posts: { where: { deletedAt: null } }, comments: { where: { deletedAt: null } },
        messages: { select: { id: true, conversationId: true, body: true, createdAt: true } },
        meetingsOrganized: true, meetingsInvited: true, swipesMade: true, shortlists: true,
        aiConversations: { include: { messages: true } },
        pipelines: { include: { notes: true } },
        notificationPrefs: true, searchHistory: true,
      },
    });
    res.setHeader('content-disposition', 'attachment; filename="foundermatch-export.json"');
    res.json({ exportedAt: new Date().toISOString(), data: JSON.parse(JSON.stringify(data, (_k, v) => (typeof v === 'bigint' ? v.toString() : v))) });
  }),
);

import { Router } from 'express';
import { z } from 'zod';
import { authenticate, me } from '../../middleware/authenticate';
import { body, idParam, query } from '../../middleware/validate';
import { notify } from '../../services/notifier';
import { prisma } from '../../services/prisma';
import { activeMatchBetween, isBlockedBetween } from '../../services/safety';
import { AppError, Errors, ah, ok } from '../../utilities/http';
import { logger } from '../../utilities/logger';

export const meetingsRouter = Router();
meetingsRouter.use(authenticate);

const personSel = { id: true, fullName: true, avatarUrl: true, headline: true } as const;
const tz = z.string().max(64).refine((v) => {
  try {
    new Intl.DateTimeFormat('en', { timeZone: v });
    return true;
  } catch {
    return false;
  }
}, 'Unknown time zone');
const link = z.string().trim().url().max(512).regex(/^https:\/\//, 'Meeting links must use https').nullable().optional();

/** Rejects overlapping ACCEPTED meetings for either participant. All times are UTC. */
async function assertNoConflict(userIds: string[], startsAt: Date, durationMinutes: number, excludeId?: string) {
  const end = new Date(startsAt.getTime() + durationMinutes * 60_000);
  const candidates = await prisma.meeting.findMany({
    where: {
      status: 'ACCEPTED',
      id: excludeId ? { not: excludeId } : undefined,
      OR: [{ organizerId: { in: userIds } }, { inviteeId: { in: userIds } }],
      startsAt: { lt: end, gt: new Date(startsAt.getTime() - 24 * 3600_000) },
    },
  });
  const clash = candidates.find((m) => new Date(m.startsAt.getTime() + m.durationMinutes * 60_000) > startsAt);
  if (clash) throw new AppError(409, 'MEETING_CONFLICT', 'This time conflicts with another confirmed meeting');
}

function dto(m: any, uid: string) {
  return {
    id: m.id, title: m.title, agenda: m.agenda, startsAt: m.startsAt, durationMinutes: m.durationMinutes, timezone: m.timezone,
    meetingLink: m.meetingLink, status: m.status, conversationId: m.conversationId, createdAt: m.createdAt,
    isOrganizer: m.organizerId === uid, organizer: m.organizer, invitee: m.invitee,
    otherUser: m.organizerId === uid ? m.invitee : m.organizer,
  };
}

meetingsRouter.get(
  '/',
  ah(async (req, res) => {
    const { scope } = query(req, z.object({ scope: z.enum(['upcoming', 'pending', 'past', 'all']).default('upcoming') }));
    const uid = me(req).id;
    const now = new Date();
    const where: any = { OR: [{ organizerId: uid }, { inviteeId: uid }] };
    if (scope === 'upcoming') Object.assign(where, { status: 'ACCEPTED', startsAt: { gte: new Date(now.getTime() - 3600_000) } });
    if (scope === 'pending') Object.assign(where, { status: 'PENDING', startsAt: { gte: now } });
    if (scope === 'past') Object.assign(where, { startsAt: { lt: now } });
    const rows = await prisma.meeting.findMany({
      where,
      include: { organizer: { select: personSel }, invitee: { select: personSel } },
      orderBy: { startsAt: scope === 'past' ? 'desc' : 'asc' },
      take: 100,
    });
    return ok(res, rows.map((m) => dto(m, uid)));
  }),
);

meetingsRouter.post(
  '/',
  ah(async (req, res) => {
    const input = body(
      req,
      z.object({
        inviteeId: z.string().max(64),
        title: z.string().trim().min(3).max(160),
        agenda: z.string().trim().max(2000).optional(),
        startsAt: z.coerce.date(),
        durationMinutes: z.number().int().min(15).max(240),
        timezone: tz,
        meetingLink: link,
      }),
    );
    const uid = me(req).id;
    if (input.startsAt.getTime() < Date.now() + 5 * 60_000) throw Errors.badRequest('Choose a time in the future');
    const match = await activeMatchBetween(uid, input.inviteeId);
    if (!match || (await isBlockedBetween(uid, input.inviteeId))) throw new AppError(403, 'NOT_CONNECTED', 'You can only schedule meetings with your matches');
    await assertNoConflict([uid, input.inviteeId], input.startsAt, input.durationMinutes);
    const conv = await prisma.conversation.findUnique({ where: { matchId: match.id } });
    const m = await prisma.meeting.create({
      data: { ...input, organizerId: uid, conversationId: conv?.id },
      include: { organizer: { select: personSel }, invitee: { select: personSel } },
    });
    await notify(input.inviteeId, 'MEETING_REQUEST', 'Meeting request', `${m.organizer.fullName} requested "${m.title}".`, { meetingId: m.id, route: '/meetings' });
    return ok(res, dto(m, uid), 'Meeting requested', 201);
  }),
);

meetingsRouter.post(
  '/:id/:action',
  ah(async (req, res) => {
    const action = z.enum(['accept', 'decline', 'cancel']).parse(req.params.action);
    const uid = me(req).id;
    const m = await prisma.meeting.findUnique({ where: { id: idParam(req) }, include: { organizer: { select: personSel }, invitee: { select: personSel } } });
    if (!m || (m.organizerId !== uid && m.inviteeId !== uid)) throw Errors.notFound('Meeting');
    if (action !== 'cancel' && m.inviteeId !== uid) throw Errors.forbidden('Only the invitee can respond to this request');
    if (action !== 'cancel' && m.status !== 'PENDING') throw new AppError(409, 'ALREADY_HANDLED', 'This request was already answered');
    if (action === 'cancel' && !['PENDING', 'ACCEPTED'].includes(m.status)) throw new AppError(409, 'ALREADY_HANDLED', 'This meeting is not active');
    if (action === 'accept') await assertNoConflict([m.organizerId, m.inviteeId], m.startsAt, m.durationMinutes, m.id);
    const status = action === 'accept' ? 'ACCEPTED' : action === 'decline' ? 'DECLINED' : 'CANCELLED';
    const updated = await prisma.meeting.update({ where: { id: m.id }, data: { status }, include: { organizer: { select: personSel }, invitee: { select: personSel } } });
    const other = m.organizerId === uid ? m.inviteeId : m.organizerId;
    const actor = m.organizerId === uid ? m.organizer : m.invitee;
    await notify(other, 'MEETING_UPDATE', `Meeting ${status.toLowerCase()}`, `${actor.fullName} ${status.toLowerCase()} "${m.title}".`, { meetingId: m.id, route: '/meetings' });
    return ok(res, dto(updated, uid), `Meeting ${status.toLowerCase()}`);
  }),
);

/** Reschedule: the proposer becomes the organizer and the other party must accept again. */
meetingsRouter.patch(
  '/:id',
  ah(async (req, res) => {
    const uid = me(req).id;
    const m = await prisma.meeting.findUnique({ where: { id: idParam(req) } });
    if (!m || (m.organizerId !== uid && m.inviteeId !== uid)) throw Errors.notFound('Meeting');
    if (!['PENDING', 'ACCEPTED'].includes(m.status)) throw new AppError(409, 'NOT_ACTIVE', 'This meeting can no longer be changed');
    const input = body(
      req,
      z.object({
        startsAt: z.coerce.date().optional(),
        durationMinutes: z.number().int().min(15).max(240).optional(),
        timezone: tz.optional(),
        agenda: z.string().trim().max(2000).optional(),
        meetingLink: link,
        title: z.string().trim().min(3).max(160).optional(),
      }),
    );
    if (input.startsAt && input.startsAt.getTime() < Date.now()) throw Errors.badRequest('Choose a time in the future');
    const timeChanged = Boolean(input.startsAt || input.durationMinutes);
    const other = m.organizerId === uid ? m.inviteeId : m.organizerId;
    const updated = await prisma.meeting.update({
      where: { id: m.id },
      data: { ...input, ...(timeChanged ? { status: 'PENDING', organizerId: uid, inviteeId: other, reminderSentAt: null } : {}) },
      include: { organizer: { select: personSel }, invitee: { select: personSel } },
    });
    await notify(other, 'MEETING_UPDATE', timeChanged ? 'Meeting rescheduled' : 'Meeting updated', `"${updated.title}" was ${timeChanged ? 'rescheduled — please confirm the new time' : 'updated'}.`, { meetingId: m.id, route: '/meetings' });
    return ok(res, dto(updated, uid), timeChanged ? 'Reschedule proposed' : 'Meeting updated');
  }),
);

/** iCalendar export for "Add to calendar" (works with Google, Apple and Outlook calendars). */
meetingsRouter.get(
  '/:id/ics',
  ah(async (req, res) => {
    const uid = me(req).id;
    const m = await prisma.meeting.findUnique({ where: { id: idParam(req) }, include: { organizer: true, invitee: true } });
    if (!m || (m.organizerId !== uid && m.inviteeId !== uid)) throw Errors.notFound('Meeting');
    const fmt = (d: Date) => d.toISOString().replace(/[-:]/g, '').replace(/\.\d{3}/, '');
    const esc = (s: string) => s.replace(/[\\;,]/g, (c) => `\\${c}`).replace(/\n/g, '\\n');
    const ics = [
      'BEGIN:VCALENDAR', 'VERSION:2.0', 'PRODID:-//FounderMatch AI//Meetings//EN', 'BEGIN:VEVENT',
      `UID:${m.id}@foundermatch`, `DTSTAMP:${fmt(new Date())}`, `DTSTART:${fmt(m.startsAt)}`,
      `DTEND:${fmt(new Date(m.startsAt.getTime() + m.durationMinutes * 60_000))}`, `SUMMARY:${esc(m.title)}`,
      `DESCRIPTION:${esc(`${m.agenda ?? ''}\nWith ${m.organizer.fullName} and ${m.invitee.fullName}`)}`,
      ...(m.meetingLink ? [`URL:${m.meetingLink}`, `LOCATION:${esc(m.meetingLink)}`] : []),
      'END:VEVENT', 'END:VCALENDAR',
    ].join('\r\n');
    res.setHeader('content-type', 'text/calendar; charset=utf-8');
    res.setHeader('content-disposition', `attachment; filename="meeting-${m.id}.ics"`);
    res.send(ics);
  }),
);

/** Sends reminders 30 minutes before accepted meetings. Runs in-process every minute. */
export function startMeetingReminders() {
  const tick = async () => {
    try {
      const soon = await prisma.meeting.findMany({
        where: { status: 'ACCEPTED', reminderSentAt: null, startsAt: { gt: new Date(), lte: new Date(Date.now() + 30 * 60_000) } },
        take: 100,
      });
      for (const m of soon) {
        await prisma.meeting.update({ where: { id: m.id }, data: { reminderSentAt: new Date() } });
        for (const u of [m.organizerId, m.inviteeId]) {
          await notify(u, 'MEETING_REMINDER', 'Meeting starting soon', `"${m.title}" starts in under 30 minutes.`, { meetingId: m.id, route: '/meetings' });
        }
      }
    } catch (err) {
      logger.warn({ err }, 'Meeting reminder tick failed');
    }
  };
  return setInterval(tick, 60_000);
}

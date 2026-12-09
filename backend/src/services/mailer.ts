import nodemailer from 'nodemailer';
import { env } from '../config/env';
import { logger } from '../utilities/logger';

const transport = env.SMTP_URL ? nodemailer.createTransport(env.SMTP_URL) : null;

export const mailConfigured = Boolean(transport);

/**
 * Sends an email via SMTP when SMTP_URL is configured. Otherwise the message is
 * written to the server log (development only) — it is NOT reported as delivered.
 */
export async function sendMail(to: string, subject: string, text: string): Promise<{ delivered: boolean }> {
  if (!transport) {
    logger.warn({ to, subject, text }, '[dev-mailer] SMTP not configured; email logged instead of sent');
    return { delivered: false };
  }
  await transport.sendMail({ from: env.MAIL_FROM, to, subject, text });
  return { delivered: true };
}

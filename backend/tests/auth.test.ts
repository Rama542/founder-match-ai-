import { beforeAll, describe, expect, it } from 'vitest';
import { prisma } from '../src/services/prisma';
import { api, ensureIndustries, register } from './helpers';

beforeAll(ensureIndustries);

describe('authentication', () => {
  it('registers a user and stores a bcrypt hash (never the plaintext)', async () => {
    const u = await register();
    const row = await prisma.user.findUniqueOrThrow({ where: { id: u.id } });
    expect(row.passwordHash).toMatch(/^\$2[aby]\$/);
    expect(row.passwordHash).not.toContain(u.password);
  });

  it('validates registration input', async () => {
    const r = await api().post('/api/v1/auth/register').send({ fullName: 'X', email: 'bad', password: 'short', acceptTerms: true });
    expect(r.status).toBe(400);
    expect(r.body).toMatchObject({ success: false, error: { code: 'VALIDATION_ERROR' } });
    const noTerms = await api().post('/api/v1/auth/register').send({ fullName: 'Valid Name', email: 'ok@test.dev', password: 'Password123', acceptTerms: false });
    expect(noTerms.status).toBe(400);
  });

  it('rejects duplicate registration', async () => {
    const u = await register();
    const r = await api().post('/api/v1/auth/register').send({ fullName: 'Dup', email: u.email, password: 'Password123', acceptTerms: true });
    expect(r.status).toBe(409);
  });

  it('logs in with valid credentials and rejects invalid ones with a generic error', async () => {
    const u = await register();
    const ok = await api().post('/api/v1/auth/login').send({ email: u.email, password: u.password });
    expect(ok.status).toBe(200);
    expect(ok.body.data.tokens.accessToken).toBeTruthy();
    const bad = await api().post('/api/v1/auth/login').send({ email: u.email, password: 'WrongPass1' });
    const missing = await api().post('/api/v1/auth/login').send({ email: 'nobody@test.dev', password: 'WrongPass1' });
    expect(bad.status).toBe(401);
    expect(missing.status).toBe(401);
    expect(bad.body.error.message).toBe(missing.body.error.message); // no account enumeration
  });

  it('locks the account after repeated failures (brute-force protection)', async () => {
    const u = await register();
    for (let i = 0; i < 5; i++) await api().post('/api/v1/auth/login').send({ email: u.email, password: 'WrongPass1' });
    const r = await api().post('/api/v1/auth/login').send({ email: u.email, password: u.password });
    expect(r.status).toBe(429);
    expect(r.body.error.code).toBe('ACCOUNT_LOCKED');
  });

  it('rejects unauthenticated and malformed tokens', async () => {
    expect((await api().get('/api/v1/profiles/me')).status).toBe(401);
    expect((await api().get('/api/v1/profiles/me').set('Authorization', 'Bearer nope')).status).toBe(401);
  });

  it('rotates refresh tokens and detects reuse (revoking the whole family)', async () => {
    const u = await register();
    const r1 = await api().post('/api/v1/auth/refresh').send({ refreshToken: u.refreshToken }).expect(200);
    const second = r1.body.data.tokens.refreshToken;
    expect(second).not.toBe(u.refreshToken);
    // Re-using the first (already rotated) token is treated as theft.
    const reuse = await api().post('/api/v1/auth/refresh').send({ refreshToken: u.refreshToken });
    expect(reuse.status).toBe(401);
    expect(reuse.body.error.code).toBe('REFRESH_REUSED');
    // …and the legitimate successor is revoked too.
    expect((await api().post('/api/v1/auth/refresh').send({ refreshToken: second })).status).toBe(401);
  });

  it('logout revokes the session immediately', async () => {
    const u = await register();
    await api().post('/api/v1/auth/logout').set(u.auth).expect(200);
    expect((await api().get('/api/v1/profiles/me').set(u.auth)).status).toBe(401);
    expect((await api().post('/api/v1/auth/refresh').send({ refreshToken: u.refreshToken })).status).toBe(401);
  });

  it('logout-all revokes every session of the user', async () => {
    const u = await register();
    const second = await api().post('/api/v1/auth/login').send({ email: u.email, password: u.password });
    await api().post('/api/v1/auth/logout-all').set(u.auth).expect(200);
    expect((await api().get('/api/v1/profiles/me').set('Authorization', `Bearer ${second.body.data.tokens.accessToken}`)).status).toBe(401);
  });

  it('web clients receive the refresh token only as an HttpOnly cookie', async () => {
    const u = await register();
    const r = await api().post('/api/v1/auth/login').set('X-FM-Client', 'web').send({ email: u.email, password: u.password }).expect(200);
    expect(r.body.data.tokens.refreshToken).toBeUndefined();
    const cookie = String(r.headers['set-cookie']);
    expect(cookie).toMatch(/fm_rt=.+HttpOnly/i);
    const refreshed = await api().post('/api/v1/auth/refresh').set('X-FM-Client', 'web').set('Cookie', cookie.split(';')[0]).expect(200);
    expect(refreshed.body.data.tokens.accessToken).toBeTruthy();
  });

  it('verifies email with the 6-digit code', async () => {
    const email = `v${Date.now()}@test.dev`;
    const r = await api().post('/api/v1/auth/register').send({ fullName: 'Verify Me', email, password: 'Password123', acceptTerms: true }).expect(201);
    const code = r.body.data.dev.verificationCode;
    await api().post('/api/v1/auth/verify-email').send({ email, code: code === '000000' ? '111111' : '000000' }).expect(400);
    await api().post('/api/v1/auth/verify-email').send({ email, code }).expect(200);
    const me = await api().get('/api/v1/profiles/me').set('Authorization', `Bearer ${r.body.data.tokens.accessToken}`);
    expect(me.body.data.account.emailVerified).toBe(true);
  });

  it('password reset is enumeration-safe, single-use and signs out all sessions', async () => {
    const u = await register();
    const unknown = await api().post('/api/v1/auth/forgot-password').send({ email: 'ghost@test.dev' }).expect(200);
    const known = await api().post('/api/v1/auth/forgot-password').send({ email: u.email }).expect(200);
    expect(unknown.body.message).toBe(known.body.message);
    const token = known.body.data.dev.resetToken;
    await api().post('/api/v1/auth/reset-password').send({ token, password: 'NewPassword9' }).expect(200);
    await api().post('/api/v1/auth/reset-password').send({ token, password: 'Another999' }).expect(400);
    expect((await api().get('/api/v1/profiles/me').set(u.auth)).status).toBe(401);
    await api().post('/api/v1/auth/login').send({ email: u.email, password: 'NewPassword9' }).expect(200);
  });

  it('external providers report NOT_CONFIGURED instead of simulating success', async () => {
    const r = await api().post('/api/v1/auth/google').send({ idToken: 'x'.repeat(20) });
    expect(r.status).toBe(503);
    expect(r.body.error.code).toBe('NOT_CONFIGURED');
  });

  it('deletes the account and all personal data', async () => {
    const u = await register();
    await api().delete('/api/v1/auth/account').set(u.auth).send({ password: u.password, confirm: 'DELETE' }).expect(200);
    expect(await prisma.user.findUnique({ where: { id: u.id } })).toBeNull();
  });
});

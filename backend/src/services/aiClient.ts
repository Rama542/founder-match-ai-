import { env } from '../config/env';
import { AppError, Errors } from '../utilities/http';
import { logger } from '../utilities/logger';

/**
 * Internal client for the Python FastAPI AI service. The AI service is never exposed
 * to public clients; Node performs authentication/authorization first and calls it
 * with a shared service token.
 */
export async function aiPost<T>(path: string, payload: unknown, timeoutMs = env.AI_TIMEOUT_MS): Promise<T> {
  const ctrl = new AbortController();
  const timer = setTimeout(() => ctrl.abort(), timeoutMs);
  let res: Response;
  try {
    res = await fetch(`${env.AI_SERVICE_URL}${path}`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', 'x-internal-token': env.AI_SERVICE_TOKEN },
      body: JSON.stringify(payload),
      signal: ctrl.signal,
    });
  } catch (err) {
    logger.warn({ err, path }, 'AI service unreachable');
    throw Errors.unavailable('The AI service is currently unavailable. Please try again later.');
  } finally {
    clearTimeout(timer);
  }
  const json: any = await res.json().catch(() => ({}));
  if (!res.ok) {
    const detail = json?.detail;
    if (detail?.code) throw new AppError(res.status >= 500 ? 503 : 400, detail.code, detail.message ?? 'AI request failed');
    throw Errors.unavailable('The AI service returned an error');
  }
  return json as T;
}

export async function aiHealthy(): Promise<boolean> {
  try {
    const res = await fetch(`${env.AI_SERVICE_URL}/health`, { signal: AbortSignal.timeout(2000) });
    return res.ok;
  } catch {
    return false;
  }
}

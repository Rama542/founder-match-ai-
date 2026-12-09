# Security & privacy

| Control | Implementation |
|---|---|
| Password storage | bcrypt cost 12; plaintext never logged (pino redaction of password/token/authorization/cookie). |
| Sessions | 15-min JWT bound to a DB session row; refresh tokens stored as SHA-256 hashes; rotation with family revocation on reuse; logout, logout-all and per-session revoke. |
| Brute force | Per-account lockout (5 failures / 15 min) plus IP rate limits on auth (30 / 15 min), global (600 / min) and AI (60 / h / user). |
| Enumeration | Generic login errors, timing-equalised unknown-user path, identical forgot-password responses. |
| Authorisation | Role from the DB on every request (`requireRole`); resource ownership checks (startups, posts, comments, meetings, pipeline, uploads); conversation membership + active match + not-blocked on every REST and socket event. |
| Confidential data | Startup financials and pitch decks default to **Matches only**; owners can choose Everyone / Matches / Only me. Redaction happens server-side (`startupDto`, `assessmentDto`). Revenue filters only use public metrics. |
| Investor notes | Queries are scoped to `investorId = current user`; founders get 403 (role) and other investors 404. |
| Input validation | Zod on every body and query; Prisma (parameterised) for all queries; raw full-text SQL uses tagged templates with `Prisma.join`, and boolean-mode input is sanitised. |
| Files | Type detected from magic bytes (JPEG/PNG/WebP/GIF/PDF); size limits (8 MB images, 25 MB PDF); random UUID filenames; per-purpose public/private split; private files only via HMAC-signed URLs that expire in 10 minutes, issued after an authorisation check; `nosniff`; path traversal guard. |
| Transport / browser | Helmet headers, CORS allowlist (localhost dev origins only outside production), `trust proxy` for correct client IPs, HttpOnly + SameSite cookies, `Secure` when `COOKIE_SECURE`/production. Debug Android builds allow cleartext to the dev API; release builds require HTTPS. |
| CSRF | The only cookie-authenticated endpoint (refresh) requires a custom header, which forces a CORS preflight. |
| Abuse | Blocking (hides users everywhere, cancels meetings and requests, removes follows), reporting with auto-hide after 3 open reports, basic spam/solicitation filter, admin review queue, account suspension. |
| Audit | `audit_logs` for register, login, password changes, logout-all, blocks, account deletion and admin actions. |
| AI | AI service reachable only with an internal token; Node performs all user authorisation; consent required before sending data to an external LLM; uploaded content treated as untrusted (prompt-injection guard). |
| Secrets | Only in `.env` files (git-ignored); `.env.example` documents them. API keys never reach the client. |
| Privacy | Online status and read receipts are opt-out; lock-screen previews are hidden by default; data export (`GET /me/export`); hard account deletion. |

**Not claimed:** end-to-end encryption (messages are encrypted in transit with HTTPS/WSS in production and stored server-side), penetration testing, or compliance certification.

## Production checklist
- Set long random `JWT_ACCESS_SECRET`, `FILE_SIGNING_SECRET` and `AI_SERVICE_TOKEN`.
- Set `NODE_ENV=production`, `COOKIE_SECURE=true`, a strict `CORS_ORIGINS` list, and `DEV_EXPOSE_TOKENS=false`.
- Serve the API over HTTPS behind a reverse proxy, and use S3/Cloudinary instead of local storage.
- Use a Redis store for rate limits and the Socket.IO adapter when running multiple instances.

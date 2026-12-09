# Architecture

## Monorepo
```
foundermatch-ai/
  mobile/          Flutter app (Android, iOS, Web) — the primary deliverable
  backend/         Node.js + Express + TypeScript API, Prisma/MySQL, Socket.IO
  ai-service/      Python FastAPI: rubric assessment, compatibility ranking, pitch assistant, ML pipeline
  docs/            This documentation
  scripts/         Icon generation, AI contract smoke test
  .github/workflows/ci.yml
  docker-compose.yml   MySQL, Redis, API, AI service
```
The optional `admin-dashboard/` (React) was **not built**. The admin REST API (`/api/v1/admin/*`, ADMIN role only) exists so a dashboard can be added later.

## Request path
1. The Flutter app calls `/api/v1/*` with a short-lived JWT, and opens one authenticated Socket.IO connection.
2. Express middleware runs Helmet, the CORS allowlist, rate limiting, JSON parsing and `authenticate`. `authenticate` loads the session from MySQL, so revoked sessions fail immediately, and it reads the user's role from the database, never from the token alone.
3. Route handlers validate input with Zod, check resource ownership and blocking, then use Prisma, with transactions for multi-row invariants such as matches, likes and comment counters.
4. AI features call the FastAPI service over HTTP with `x-internal-token`. The AI service has no user context and no database access.
5. Side effects (notifications) are persisted, emitted to `user:<id>` socket rooms, and pushed via FCM when configured.

## Key design decisions
| Decision | Why |
|---|---|
| Separate AI service in Python | Lets the scikit-learn/Pandas ecosystem be used for TF-IDF and ML, and isolates AI provider keys from the public API. |
| Rubric engine over an LLM for scoring | Deterministic, explainable and reproducible scores with no fabricated evidence; an LLM is used only in the assistant, after consent. |
| Opaque refresh tokens stored as SHA-256 hashes plus session rows | Enables revocation, logout-everywhere and reuse detection. |
| Access JWT verified **and** session checked per request | Logout takes effect instantly, at the cost of one PK lookup. |
| Ordered `(userAId, userBId)` unique key on matches | Guarantees one match per pair; creation happens inside a transaction. |
| `(senderId, clientId)` unique key on messages | Client retries and socket/REST fallback can never duplicate a message. |
| Signed, expiring URLs for private files | Lets `Image.network` and browsers load files without auth headers, without ever exposing a permanent public link. |
| Compatibility computed per request (top 200 candidates) | Simple and always fresh at demo scale. For large scale, precompute into `recommendation_history` with a job queue (Redis is already in docker-compose). |
| In-memory rate-limit and presence stores | Fine for one instance. Use the Redis adapter for Socket.IO and `rate-limit-redis` when scaling horizontally. |

## Backend module map
`src/modules/<feature>/*.routes.ts` (HTTP), `*.service.ts` (domain logic). Shared services sit in `src/services`: `prisma`, `tokens`, `storage`, `notifier`, `aiClient`, `safety`, `mailer`. Socket gateway: `src/sockets`.

## AI service map
`app/main.py` (routes and internal auth), `services/assessment_engine.py`, `services/matchmaking_engine.py`, `services/evidence_validator.py`, `services/pitch_assistant.py`, `ml/*` (optional outcome modelling), and `rubric.json` (configurable weights and benchmarks).

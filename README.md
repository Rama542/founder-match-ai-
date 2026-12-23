# FounderMatch AI

**Great Ideas. Right Investors. Limitless Possibilities.**

FounderMatch AI is a cross-platform Flutter app that matches startup founders with investors. It combines swipe matchmaking, professional networking, transparent AI startup assessments, real-time messaging and investor deal-flow tools. It was built as a portfolio project for a Flutter mobile development internship.

> Portfolio project. All seeded profiles are fictional and labelled **Demo** in the UI. AI scores are heuristic decision aids, not predictions of success or investment advice.

| Layer | Technology |
|---|---|
| App (Android, iOS, Web) | **Flutter 3.44 / Dart 3.12**, Riverpod 3, GoRouter 18, Dio, Socket.IO client, fl_chart |
| API | Node.js, Express 5, TypeScript, Zod, Prisma 6, Socket.IO |
| Database | MySQL 8 (49 tables, versioned Prisma migrations, full-text indexes) |
| AI service | Python 3.13, FastAPI, Pydantic, scikit-learn (TF-IDF, ML pipeline) |
| Push | Firebase Cloud Messaging (optional, configuration-gated) |

---

## Contents
- [Problem & vision](#problem--vision)
- [Features](#features)
- [Architecture](#architecture)
- [Flutter implementation](#flutter-implementation)
- [AI methodology & limitations](#ai-methodology--limitations)
- [Security](#security)
- [Run it locally](#run-it-locally)
- [Testing](#testing)
- [Builds](#builds)
- [Known limitations](#known-limitations)
- Detailed docs: [`docs/`](docs)

## Problem & vision
Early-stage founders spend months cold-emailing investors whose thesis, stage and ticket size don't fit. Investors face the mirror problem: unstructured inbound deal flow. FounderMatch AI makes the fit explicit:
1. An **explainable compatibility score** ranks investor ↔ startup pairs using industry, stage, ticket size, thesis and geography.
2. **Mutual interest** (a swipe from both sides) unlocks a private conversation, so no one gets cold-messaged.
3. A **transparent rubric assessment** tells founders what's missing and gives investors a consistent first-pass view, with every point explained.

## Features
- **Onboarding & auth:** animated splash with real session restore, 3-page onboarding, email/password with OTP verification, password reset, Google and Apple sign-in (server-verified, configuration-gated), refresh-token rotation, logout everywhere, session list, account deletion and data export.
- **Profile wizards:** 6-step founder wizard and 5-step investor wizard, with draft saving at every step, media uploads with progress and retry, completion tracking, and confidentiality controls for financials and pitch deck.
- **Discovery:** a custom physics-based swipe engine, stacked premium cards, server-side filters (industry, stage, investor type, amount, revenue, location, verified, activity, minimum compatibility), saved filters, three modes (Recommended, Recently Active, Shortlisted), undo, bookmark and keyboard shortcuts on web.
- **Matching:** transactional, idempotent mutual matching, a professional match celebration, connection requests, shortlist, unmatch, report and block.
- **Messaging:** Socket.IO real-time chat, optimistic sends with idempotent client IDs, ack plus REST fallback, retry, typing indicators, delivered and read receipts (privacy-aware), unread badges, image and PDF attachments behind signed URLs, message search, pagination, offline cache, and split view on tablet and desktop.
- **AI:** rubric assessment dashboard (animated score ring, 7 categories, same-rubric category score changes, evidence sources, strengths, risks, recommendations, history chart, investor recommendations) an **AI founder interview** (nine investor questions with adaptive follow-ups and a scored clarity report, no API key needed), and an AI pitch assistant (OpenAI, Gemini, Anthropic or an open-source model) that requires explicit consent before sending startup data.
- **Community:** feed categories, posts with images and polls, likes, comments and replies, bookmarks, follows, share, edit/delete, reporting with auto-hide, and blocking.
- **Investor tools:** a pipeline Kanban (drag and drop on wide screens), private notes, reminders, and side-by-side comparison of up to 3 startups.
- **Meetings:** request, accept, decline, reschedule and cancel; conflict detection; UTC storage; `.ics` export and add-to-calendar; reminders.
- **Notifications:** in-app centre with deep links, live badge, preferences, lock-screen privacy and FCM device tokens.
- **Search:** unified MySQL full-text search with suggestions and history.
- **Responsive:** floating bottom bar on phones, NavigationRail on tablets, premium sidebar plus right-hand panels on desktop web, path URLs with refresh and deep-link support.

## Architecture
```mermaid
flowchart LR
  subgraph Clients
    A[Flutter Android/iOS] --- W[Flutter Web]
  end
  A & W -- HTTPS REST /api/v1 + JWT --> API[Node.js Express API]
  A & W -- Socket.IO (JWT) --> API
  API -- Prisma --> DB[(MySQL 8)]
  API -- internal token --> AI[FastAPI AI service]
  AI -. optional .-> LLM[(OpenAI / Gemini / Anthropic)]
  API -. optional .-> FCM[Firebase Cloud Messaging]
  API --> FS[(Object storage / local adapter)]
```
The AI service is never exposed to clients. The API authenticates and authorises every request first, then calls the AI service with a shared internal token.

### Flutter app architecture
```mermaid
flowchart TB
  UI[Screens & widgets<br/>features/*/presentation] --> P[Riverpod Notifiers / FutureProviders]
  P --> R[Repositories<br/>features/*/data]
  R --> C[ApiClient (Dio)<br/>auth interceptor + single-flight refresh]
  P --> S[SocketService<br/>realtimeEventsProvider]
  C --> T[TokenStorage<br/>secure storage / web cookie]
  P --> L[LocalCache<br/>offline read-only]
  G[GoRouter + sessionRedirect guards] --> UI
  DS[core/design_system + core/widgets] --> UI
```

### Authentication flow
```mermaid
sequenceDiagram
  participant App
  participant API
  participant DB
  App->>API: POST /auth/login
  API->>DB: verify bcrypt hash, create session (refresh hash)
  API-->>App: access JWT (15 min) + refresh (mobile body / web HttpOnly cookie)
  App->>API: request with Bearer JWT
  API->>DB: session not revoked? role from DB
  Note over App,API: on 401 → one shared refresh call
  App->>API: POST /auth/refresh
  API->>DB: rotate (old marked used); reuse ⇒ revoke whole family
```

### Matchmaking flow
```mermaid
sequenceDiagram
  participant F as Founder
  participant API
  participant AI as AI service
  participant I as Investor
  F->>API: POST /swipes INTERESTED
  API->>API: upsert swipe (idempotent)
  I->>API: POST /swipes INTERESTED
  API->>AI: compatibility(founder startup, investor prefs)
  API->>API: TRANSACTION: reciprocal? → unique match + conversation + pipeline=MATCHED
  API-->>I: matched + compatibility reasons
  API-->>F: notification (socket + FCM)
```

### AI assessment workflow
```mermaid
flowchart LR
  S[Startup + metrics + founder data] --> V{Essential info present?<br/>completeness ≥ 35%}
  V -- no --> X[INSUFFICIENT_DATA<br/>no overall score + what to add]
  V -- yes --> R[7 rubric categories<br/>stage-relative benchmarks]
  R --> E[Evidence labelled:<br/>founder-reported / verified / missing / AI interpretation]
  E --> O[Score, stars, confidence,<br/>strengths, risks, recommendations]
  O --> C[Evidence validator<br/>consistency risks]
```

### Real-time messaging
```mermaid
sequenceDiagram
  participant A as Sender app
  participant S as Socket.IO gateway
  participant DB
  participant B as Recipient app
  A->>A: optimistic bubble (clientId uuid, "sending")
  A->>S: message:send {conversationId, clientId, body}
  S->>S: authorise member + active match + not blocked
  S->>DB: insert (unique senderId+clientId ⇒ retries never duplicate)
  S-->>A: ack {message} → "sent"
  S-->>B: message:new
  B->>S: conversation:read → A receives message:read (if receipts enabled)
```

### Database relationships (core)
```mermaid
erDiagram
  users ||--o| founder_profiles : has
  users ||--o| investor_profiles : has
  users ||--o{ startups : owns
  startups ||--o{ startup_metrics : snapshots
  startups ||--o{ ai_assessments : assessed
  ai_assessments ||--o{ ai_assessment_details : categories
  users ||--o{ swipes : makes
  users ||--o{ matches : "userA/userB"
  matches ||--o| conversations : opens
  conversations ||--o{ messages : contains
  users ||--o{ posts : writes
  posts ||--o{ comments : has
  users ||--o{ investment_pipelines : tracks
  investment_pipelines ||--o{ pipeline_notes : private
  users ||--o{ blocked_users : blocks
```
See [docs/DATABASE_SCHEMA.md](docs/DATABASE_SCHEMA.md).

## Flutter implementation
- **Design system** (`lib/core/design_system`, `lib/core/widgets`): the Premium Purple & White tokens (colours, gradient, 8-pt spacing, radii, shadows), Plus Jakarta Sans bundled offline, and reusable components (`AppPrimaryButton`, `AppTextField`, `AppCard`, `AppAvatar`, `AIScoreRing`, `CompatibilityBadge`, `AppEmptyState`/`AppErrorState`/`AppOfflineState`, skeletons and more).
- **Custom swipe engine** (`features/discovery/presentation/widgets/swipe_deck.dart`), built from raw `GestureDetector` and `AnimationController`, with no swipe package:
  - Translation, plus rotation proportional to horizontal offset.
  - Completion past a 28%-width distance threshold or a 900 px/s fling.
  - Return-to-centre via `SpringSimulation`, seeded with the release velocity.
  - Next-card scale-up driven by drag progress.
  - INTERESTED/PASS stamps and haptics on threshold crossing.
  - Upward gesture opens the profile.
  - A `SwipeDeckController` lets action buttons trigger the same animation.
  - ←/→/↑ keyboard shortcuts, reduced-motion support and `RepaintBoundary` per card.
- **State management:** Riverpod 3 `Notifier`s for long-lived state (session, discovery deck, chat per conversation, feed) and `FutureProvider`s for reads. Business logic lives in controllers and repositories, not widgets.
- **Navigation:** GoRouter with a pure, unit-tested `sessionRedirect`, which handles:
  - Splash restore with deep-link return.
  - Onboarding.
  - Role → email verification → profile wizard gates.
  - Role guards (pipeline is investor-only; AI dashboard is founder-only).
  - `StatefulShellRoute` keeps per-tab state.
- **Networking:** Dio with auth injection and **single-flight token refresh**, which prevents duplicate refreshes that would trip reuse detection. Typed `ApiException` drives UI error, offline and configuration-required states.
- **Offline:** a connectivity banner, plus cached matches and conversations for read-only viewing. Writes are never faked while offline.

## AI methodology & limitations
- **Rubric (v1.0.0, configurable in `ai-service/app/rubric.json`):** Problem & solution 15, Market 20, Traction 20, Business model 15, Differentiation 10, Team 10, Financial 10. Stars: 85+★5, 70+★4, 55+★3, 40+★2, otherwise ★1.
- **Stage-relative:** idea and pre-seed companies aren't penalised for having no revenue. Benchmarks for customers, MRR, team size and product maturity scale by stage.
- **No score without essentials:** a missing problem, solution, stage or description (or evidence completeness under 35%) returns `INSUFFICIENT_DATA`.
- **Evidence labels:** each sub-score lists its sources as founder-reported, verified, missing or AI interpretation. Confidence is capped at MEDIUM without verified data.
- **Compatibility:** industry 30%, stage 25%, amount 20%, thesis (TF-IDF cosine) 15%, geography 10%, plus eligibility filters and human-readable reasons. It does not guarantee investor interest.
- **Outcome ML pipeline (optional):** logistic regression vs random forest, temporal split, cross-validation, calibration, model registry and a sensitive-attribute guard. **No model is trained or shipped**, because no licensed historical dataset is included; synthetic models are refused at inference.

Full detail: [docs/AI_METHODOLOGY.md](docs/AI_METHODOLOGY.md).

## Security
bcrypt (cost 12), 15-minute JWTs bound to DB sessions (instant revocation), refresh rotation with reuse detection, HttpOnly cookie refresh on web, lockout after 5 failures, enumeration-safe reset, role and resource checks server-side, Zod validation, parameterised SQL, magic-byte file sniffing, HMAC-signed expiring URLs for private files, Helmet, CORS allowlist, rate limits, audit log, blocking enforced across discovery, search, feed, messaging and meetings. See [docs/SECURITY.md](docs/SECURITY.md).

## Run it locally
Prerequisites: Node 22+, Python 3.12+, MySQL 8, Flutter 3.44+.

```bash
# 1. Database user (MySQL as root)
CREATE USER 'foundermatch'@'localhost' IDENTIFIED BY 'foundermatch_dev';
GRANT ALL PRIVILEGES ON *.* TO 'foundermatch'@'localhost';   # needed for Prisma's shadow DB

# 2. AI service
cd ai-service && python -m venv .venv && .venv/Scripts/pip install -r requirements.txt
cp .env.example .env            # set INTERNAL_TOKEN (and optionally an assistant provider key)
.venv/Scripts/uvicorn app.main:app --port 8000

# 3. Backend
cd backend && npm ci && cp .env.example .env   # set secrets; AI_SERVICE_TOKEN = INTERNAL_TOKEN
npx prisma migrate deploy && npm run db:seed
npm run dev                     # http://localhost:3000  ·  docs at /docs

# 4. Flutter
cd mobile && flutter pub get
flutter run -d chrome --web-port 5000          # web → http://localhost:3000/api/v1
flutter run -d emulator-5554                   # Android emulator → http://10.0.2.2:3000/api/v1
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:3000/api/v1   # physical device
```
Or run `docker compose up -d --build` for MySQL, Redis, the API and the AI service.

**Demo accounts (development only, fictional):** `founder@demo.foundermatch.dev` and `investor@demo.foundermatch.dev`, password `DemoPass123` (override with `SEED_DEMO_PASSWORD`).

Environment variables are documented in `backend/.env.example` and `ai-service/.env.example`; see also [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md).

## Testing
```bash
cd mobile && flutter analyze && flutter test        # 37 unit + widget tests
cd ai-service && pytest                              # 28 tests
cd backend && npm run lint && npm run build && npm test   # integration tests (need MySQL)
node scripts/smoke-ai-contract.mjs                   # live Node↔AI contract check
```
Actual results: [docs/TEST_REPORT.md](docs/TEST_REPORT.md).

## Builds
```bash
flutter build apk --debug                       # mobile/build/app/outputs/flutter-apk/app-debug.apk
flutter build web --release --dart-define=API_BASE_URL=https://api.example.com/api/v1   # mobile/build/web
```
Release APK/AAB signing and iOS builds need credentials or macOS; see [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md).

## Known limitations
See [IMPLEMENTATION_STATUS.md](IMPLEMENTATION_STATUS.md) for the full, honest checklist. The headline items:
- Google, Apple, phone OTP, SMTP and FCM need credentials.
- The pitch assistant needs a provider key.
- No validated outcome model ships.
- The optional React admin dashboard was not built; its admin API exists.
- iOS hasn't been compiled (Windows environment).

## Licence
MIT (see LICENSE). Plus Jakarta Sans is under the SIL Open Font License (`mobile/assets/google_fonts/OFL.txt`).

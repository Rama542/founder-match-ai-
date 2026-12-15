# Implementation status

Last updated: 2026-12-09. Legend:
- ✅ implemented and verified by an executed test or build.
- 🟡 implemented, but not yet executed end-to-end (see the blocker).
- ⛔ blocked by missing credentials or environment.
- ⬜ not implemented.

**Database:** the system MySQL80 user could not authenticate, so the project uses a private MySQL 8 instance on `127.0.0.1:3307` (data in git-ignored `.mysql-dev/`). Start it with `scripts/start-dev-db.ps1`. Migrations are applied, demo data is seeded and **all 40 backend integration tests pass**. The live 43-check e2e acceptance run passes, and every logged-in screen has been clicked through in headless Chrome (see `docs/TEST_REPORT.md`).

## Phase 1 — Foundation
- ✅ Monorepo, git, `.gitignore`, docker-compose, CI workflow (CI not yet run on GitHub)
- ✅ Flutter project (Android/iOS/Web), design system, responsive shell — `flutter analyze` clean, widget tests pass
- ✅ Backend TypeScript build (`npm run build`)
- ✅ Prisma schema (49 tables) validated; initial SQL migration generated offline
- ✅ Migration applied to MySQL (private instance on :3307)

## Phase 2 — Authentication
- ✅ Register, login, refresh rotation and reuse detection, logout and logout-all, email OTP, reset, change password, sessions, account deletion — backend tests pass (`tests/auth.test.ts`)
- ✅ Flutter auth screens, OTP UI, guards (router redirect unit tests pass)
- ⛔ Google, Apple and phone OTP — integration code present; needs provider credentials
- ⛔ SMTP delivery — logged in development until `SMTP_URL` is set

## Phase 3 — Profiles
- 🟡 Founder 6-step and investor 5-step wizards, mentor setup, uploads with progress and retry, completion, visibility controls — API verified by e2e; the multi-step wizard UI has not been clicked through with a new account

## Phase 4 — Matchmaking
- ✅ Custom swipe engine (7 widget tests: threshold, fling, spring-back, up-swipe, buttons, overlay)
- ✅ Compatibility engine (7 pytest tests plus a live contract smoke test)
- ✅ Discovery API with server-side filters, mutual matching transaction, undo, shortlist, connections, match celebration (widget-tested UI)

## Phase 5 — Communication
- ✅ Socket.IO messaging (auth, typing, delivered and read, presence, idempotent sends, attachments, search)
- ✅ Notifications centre, preferences, deep links; meetings with conflict checks, `.ics` and reminders
- ⛔ FCM push — needs Firebase project files and a service account

## Phase 6 — AI
- ✅ Rubric assessment engine (13 tests), evidence validator, internal auth (7 API tests)
- ✅ ML pipeline mechanics (synthetic-data test; no real model, by design)
- ✅ AI dashboard, history, investor recommendations, and same-rubric category score changes end-to-end
- ✅ Assistant retries preserve saved answers; unconfirmed sends return to editable draft state
- ⛔ Pitch assistant answers — needs `ASSISTANT_PROVIDER` and a key; the "configuration required" path is verified

## Phase 7 — Community & search
- ✅ Feed, posts with media and polls, likes, comments and replies, bookmarks, follows, reports with auto-hide, full-text search

## Phase 8 — Investment management
- ✅ Pipeline (Kanban and list), private notes, reminders, comparison

## Phase 9 — QA
- ✅ Flutter: 62 tests pass; `flutter analyze` clean
- ✅ AI service: 28 tests pass
- ✅ Backend: 40 integration tests pass; live e2e acceptance 43/43
- ✅ UI walkthrough in headless Chrome: all founder and investor screens, chat, swipe/undo, phone layout, bad deep links
- ⬜ Flutter `integration_test` on an emulator; no emulator session was run

## Phase 10 — Deliverables
- ✅ Flutter web release build → `mobile/build/web`
- See `docs/TEST_REPORT.md` for the Android APK result
- ✅ README, docs/*, OpenAPI (122 operations), Mermaid diagrams
- ⬜ Screenshots (need the running stack)
- ⬜ Optional React admin dashboard (the admin API exists)
- ⛔ iOS build (needs macOS/Xcode); release signing (needs a keystore)

## Next steps
1. Run on the Android emulator (`Medium_Phone_API_37.0`) and add an `integration_test/` happy path.
2. Capture screenshots for the README.
3. Provider credentials to enable the ⛔ items: Google/Apple sign-in, SMTP, FCM, and an AI assistant key (`ASSISTANT_PROVIDER`).

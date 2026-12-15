# Test report

Environment: Windows 11, Flutter 3.44.6 / Dart 3.12.2, Node 26.13.1, Python 3.13, MySQL 8.0.46 (private instance on 127.0.0.1:3307, see `scripts/start-dev-db.ps1`). Last full run: 2026-12-09.

Only executed results are recorded. "Not run" means the test exists but was not executed.

## Follow-up audit run (2026-12-09)

| Check | Result |
|---|---|
| Backend lint / TypeScript check | PASS — `npm run lint`. |
| Backend production compile | PASS — TypeScript compiled successfully to a temporary output directory. The normal `npm run build` could not overwrite the existing `backend/dist` files in this environment (`EPERM`); no generated output was retained. |
| Backend integration tests | BLOCKED — the configured test database at `127.0.0.1:3307` was not reachable, so Prisma setup failed before tests ran. |
| AI service tests | PASS — `pytest -q -p no:cacheprovider --basetemp ..\.pytest-verify`: **28 passed**. The explicit temporary directory avoids a Windows access-denied error in the default pytest temp location. One Starlette test-client deprecation warning remains. |
| Render Blueprint / personal MCP config syntax | PASS — Render YAML and personal Codex TOML parsed; the Blueprint contains the four expected services. |
| Database URL construction | PASS — verified host, port, database name, and percent-encoding for reserved credential characters. |
| Flutter checks / Docker image builds | NOT RUN — Flutter SDK and Docker CLI are not available on PATH in this environment. |
| Deployment | NOT RUN — no Docker CLI, valid GitHub CLI token, or hosting login is available. |

## Automated suites
| Suite | Command | Result |
|---|---|---|
| Flutter static analysis | `flutter analyze` | ✅ No issues |
| Flutter unit + widget tests | `flutter test` | ✅ **62 passed**, 0 failed (includes assessment category deltas, assistant retry/delete behavior, and dashboard disposal coverage) |
| **Live end-to-end acceptance (spec §50)** | `cd backend && node --experimental-strip-types scripts/e2e-acceptance.ts` | ✅ **43/43** checks passed (founder, investor, real-time Socket.IO chat, community, security) |
| AI service | `pytest` | ✅ **28 passed**, 0 failed (1 deprecation warning from Starlette's test client) |
| Node ↔ AI contract smoke | `node scripts/smoke-ai-contract.mjs` (live uvicorn) | ✅ 8/8 checks passed |
| Backend type check / build | `npm run lint` / `npm run build` | ✅ clean |
| Backend tests + seed type check | `tsc --noEmit` on `tests/*.ts`, `prisma/seed.ts` | ✅ clean |
| Prisma schema | `prisma validate` | ✅ valid |
| Backend integration tests | `npm test` (private MySQL 8 on :3307) | ✅ **40 passed**, 0 failed, including provider-failure retry and answer-preservation checks |
| Migrations + seed | `prisma migrate deploy`, `npm run db:seed` | ✅ applied; 15 founders, 15 investors, 8 posts, 15 rubric assessments (from the live AI service) |
| Post-login API flow | demo founder login → cookie refresh → profile → discovery → conversations → AI history | ✅ discovery ranked by compatibility (82%, 66%…); assessment 75/100 ★4 |

**Bug found when first starting the API:** `express-rate-limit` v8 refused the AI limiter's custom key generator (`ERR_ERL_KEY_GEN_IPV6`), which crashed startup. Fixed with `ipKeyGenerator`.

### Flutter tests (62)
- `test/unit/router_redirect_test.dart`: session restoration and deep-link return, onboarding, login, role/verification/profile gates, role guards (pipeline investor-only, AI dashboard founder-only), edit-mode wizards.
- `test/unit/validators_format_models_test.dart`: email, password policy and strength, URL validation; ₹ lakh/crore formatting; ChatMessage, DiscoveryCard and Assessment models.
- `test/unit/assessment_category_deltas_test.dart`: nearest older completed assessment on the same rubric, matching category key and max score, and hiding incomparable changes.
- `test/widget/ai_assistant_retry_test.dart`: retrying confirmed saved messages, restoring unconfirmed drafts, protecting an existing answer, and serialising delete/send actions.
- `test/widget/ai_dashboard_lifecycle_test.dart`: delayed assessment completion after dashboard disposal.
- `test/widget/swipe_deck_test.dart`: right drag → INTERESTED; left drag → PASS; short drag springs back; fast fling completes below the distance threshold; up drag opens details; controller-driven button swipes; INTERESTED overlay while dragging.
- `test/widget/components_test.dart`: match celebration (copy, compatibility, both buttons); AI assessment completed state and insufficient-data state (no fabricated score); score ring semantics; offline vs configuration-required error states; navigation bar badge and tab taps.

**Bug found and fixed by the tests:** `MatchCelebrationOverlay` created its confetti `AnimationController` lazily, so with reduced motion it was first created inside `dispose()` and crashed. It's now created in `initState`.

### AI service tests (28)
- Assessment: rubric sums to 100; score bounds and star mapping; reproducibility; insufficient data gives no score; idea stage isn't penalised for no revenue; seed stage flags missing MRR; evidence source labels; confidence capping; runway risk; invalid input rejected; ARR consistency check; no "success probability" fields.
- Matchmaking: weights sum to 1; aligned pair ≥ 85 with reasons; sector + stage mismatch ineligible; ticket-size mismatch; USD conversion; neutral unspecified preferences; adjacent-stage credit; determinism and bounds.
- API: health; internal token required; 422 on invalid input; structured insufficient-data result; honest `AI_PROVIDER_NOT_CONFIGURED`; ML pipeline mechanics on synthetic data (labelled synthetic, refused at inference); sensitive attributes rejected.

### Contract smoke test (live)
- An aligned investor scored 92 (eligible, 5 reasons); a misaligned one scored 13 (ineligible).
- A full seed-stage profile was assessed COMPLETED at 69/100, ★3, confidence MEDIUM (no verified data).
- The assistant returned 503 `AI_PROVIDER_NOT_CONFIGURED` (no key configured).
- The internal endpoint returned 401 without a token.

### Backend integration tests (40 — passing, see the table above)
- `tests/auth.test.ts` (14): hashing; validation; duplicate email; generic invalid-credential errors; lockout; token rejection; refresh rotation and reuse detection; logout; logout-all; web HttpOnly cookie refresh; email OTP; enumeration-safe single-use reset; NOT_CONFIGURED providers; account deletion.
- `tests/matchmaking.test.ts` (10): role/profile gates; role permissions; startup ownership; discovery filters; confidential traction; mutual match uniqueness, idempotency, notifications and pipeline; PASS and undo; founder ↔ founder rejected; financials after match; unmatch blocks messaging.
- `tests/messaging_and_safety.test.ts` (15): persistence, retries, unread and read; non-member access; attachment authorisation; magic-byte validation; signed-URL tampering; blocking; report auto-hide; meeting permissions and conflicts; private pipeline notes; community likes, comments and author-only edits; AI provider-failure retry ownership; saved-answer preservation across regeneration failure; consent required; assessment ownership.

## Builds
| Target | Command | Result |
|---|---|---|
| Flutter Web (release) | `flutter build web --release --dart-define=API_BASE_URL=https://api.example.com/api/v1` | ✅ Built `mobile/build/web` (190 s). WebAssembly dry run reported an incompatibility in `socket_io_common`; the standard JavaScript build succeeded. |
| Android debug APK | `flutter build apk --debug` | ✅ Built `mobile/build/app/outputs/flutter-apk/app-debug.apk` (178 MB debug build; first Gradle build ~29 min). Not yet installed on an emulator. |
| iOS | — | ⛔ Not possible on Windows |

**Bugs found and fixed on 2026-12-02 (UI walkthrough):**
- The e2e acceptance script never removed its users, so every run put a test startup ("KisanLens …", "Vikram Investor") at the top of the demo discovery deck, with 1×1 transparent images that rendered as black blocks. The script now deletes its three users through the account-deletion API, on success and on crash (`E2E_KEEP_DATA=1` keeps them). The 9 leftover accounts were purged.
- Founder profiles showed "Profile 0% complete": the seed hard-coded completion for startups and investors but never set it for founder profiles. The seed now calls the app's own `recomputeCompletion` (founders 93–96 %, investors 87–93 %).
- Opening `/compare` with no selection (refresh, bookmark) showed a raw validation error ("startupIds: Invalid input…"). It now shows "Pick startups to compare" with a link to the pipeline.
- Deep links to a deleted or mistyped profile, post, assessment or chat showed "Something went wrong / Try again", and a missing post kept its comment box and an endless comments skeleton. A 404 now shows "We couldn't find that" with Go back / Go home, and the composers are hidden. Unknown URLs get the same page instead of bare text.
- Phone layout: industry chips on investor cards were cut in half at the card edge; the AI dashboard subtitle was squeezed into three lines beside its button; the "picked for you" banner text was cut mid-sentence.

**Bugs found and fixed earlier on 2026-12-02:**
- New members had no activity timestamp until their next login, so they sank to the bottom of "Recently Active". Registration and publishing now record activity (regression test added).
- Two discovery tests assumed a fresh database (first page only); they now page through all results.
- `scripts/start-dev-db.ps1` passed `-h127.0.0.1`, which PowerShell split into two arguments; it now uses `--host=`.

## Acceptance criteria (spec §50) — executed via the API + Socket.IO against the live stack
| Journey | Status |
|---|---|
| Founder journey (register → OTP → login → profile → startup → media → real AI assessment 71/100 ★4 → dashboard → discovery 86% → swipe persisted) | ✅ 14/14 |
| Investor journey (register → preferences → discover → confidential data hidden → redacted assessment → mutual match → both notified) | ✅ 9/9 |
| Communication journey (live socket messages, typing, de-duplicated retry, read receipts and unread counts, PDF attachment, persistence across sessions, meeting request + accept, shortlist, pipeline + private note) | ✅ 11/11 |
| Community journey (post with image, visible to others, idempotent like, comment, author-only edit/delete, report) | ✅ 6/6 |
| Security journey (invalid credentials, unauthenticated, notes privacy, unmatched messaging, blocking, private deck, logout revocation) | ✅ 7/7 |
| Cross-platform: Flutter web | ✅ Release build served at http://localhost:5000 (SPA fallback, deep links); onboarding rendered in headless Edge at desktop and phone width |
| Cross-platform: Android | ✅ Debug APK built; ⬜ not yet installed on an emulator |
| Logged-in screens clicked through in a browser | ✅ Headless Chrome (Playwright) on the release web build: real login form for both demo accounts; all 20 founder and 20 investor screens at 1440 px with no console errors or failed API calls; chat send; swipe by drag + undo; phone layout at 390 px; bad deep links |

# Demo guide (≈ 8 minutes)

All demo profiles are **fictional** and show a "Demo" badge. Avatars and logos are generated illustrations (DiceBear), not photos of real people.

Setup:
1. Start the AI service, then run `npm run db:seed` so assessments are produced by the real rubric.
2. Start the API.
3. Open two clients side by side, e.g. Chrome and the Android emulator.

| Account | Email | Password |
|---|---|---|
| Founder (Ravi, AgroAI) | founder@demo.foundermatch.dev | DemoPass123 |
| Investor (Meera, Lotus Ventures) | investor@demo.foundermatch.dev | DemoPass123 |

## Script
1. **Brand & onboarding:** cold start → animated splash → three onboarding pages → registration with the password strength meter → email OTP (the dev code is shown when SMTP is off) → role selection.
2. **Founder wizard** (new account): walk through the 6 steps, show draft saving (quit and resume), the logo upload with progress, and the "Matches only" financial visibility setting, then publish.
3. **AI dashboard** (founder demo): Run New Assessment, then show:
   - the animated score ring
   - the 7 category bars, and tapping a category to see evidence labels (founder-reported / missing / AI interpretation)
   - the risks and recommendations
   - the history chart (tap a point)
   - investor recommendations with reasons
   - the methodology sheet ("not a prediction of success")
4. **Signature swipe:** on Discover, drag a card slowly to show the rotation, the INTERESTED/PASS stamps, the next card scaling up and the spring-back on release. Then:
   - fling a card
   - use the buttons, Undo and Bookmark
   - on desktop web, use the arrow keys and show the right-hand "Why this match" panel
   - open filters and apply Seed + AgriTech (server-side; the active count shows on the button)
5. **Mutual match:** two seeded investors (Tanvi Shah and Nikhil Arora) have already expressed interest in the founder demo account, so swiping right on either triggers the **It's a Match!** celebration with compatibility reasons. Tap **Send a Message**. (Likewise, two seeded founders have already liked the investor demo account.)
6. **Real-time chat** (two clients): typing indicator, instant delivery, double ticks turning purple on read, attachment of a PDF (signed link), unread badge on the nav, then restart the app to show messages persisted.
7. **Meeting:** from the chat header, schedule a meeting → accept it on the other client → add it to the calendar.
8. **Investor tools** (investor demo): Pipeline Kanban (drag between stages on wide screens), add a private note and a reminder, select 2–3 startups → **Compare** (confidential cells show 🔒).
9. **Community:** create a post with an image or poll, like and comment from the other account, edit and delete it, then report a post.
10. **Safety & settings:** block a user (they vanish from discovery and chat), privacy toggles, sessions list, logout everywhere.
11. **Responsive:** resize the browser through phone → tablet (NavigationRail, split chat) → desktop (sidebar). Refresh on `/messages/<id>` to show deep links survive.

## Talking points for an interview
- Why the swipe engine is custom: spring physics, velocity thresholds and programmatic control are hard to get from packages, and it's fully tested (7 widget tests).
- Single-flight token refresh plus reuse detection: a concurrency bug that's easy to get wrong.
- Idempotency keys: chat `clientId`, swipe upserts, the unique match pair. Retries are safe.
- Honest AI: no score without evidence, labelled sources, and a configuration-required state instead of fake output.

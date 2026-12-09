# Database schema (MySQL 8 via Prisma)

Source of truth: `backend/prisma/schema.prisma`. The initial migration is `backend/prisma/migrations/20261201000000_init/migration.sql` (49 tables, with foreign keys, unique constraints, composite and full-text indexes).

Conventions:
- `cuid` string primary keys.
- `DATETIME(3)` timestamps stored in UTC.
- Money is `DECIMAL(18,2)`, with currency in a separate `VARCHAR(3)` column.
- Percentages are `DECIMAL`.
- JSON is used only for small lists (skills, stages, reasons).
- Deleting a user cascades their personal data; audit rows keep `actorId = NULL`.

| Area | Tables |
|---|---|
| Identity | `users`, `user_sessions` (refresh hash, family, revoked/rotated), `external_auth_accounts` (unique provider+subject), `email_verifications`, `password_reset_tokens` |
| Profiles | `founder_profiles`, `investor_profiles`, `mentor_profiles`, `industries`, `investor_industries`, `investor_preferences` (saved discovery filters, all roles) |
| Startups | `startups`, `startup_industries`, `startup_members`, `startup_metrics` (snapshot history, `verified` flag), `startup_documents`, `uploads` |
| Matching | `swipes` (unique actor+target), `matches` (unique ordered pair), `connection_requests`, `shortlists`, `recommendation_history` |
| AI | `ai_assessments`, `ai_assessment_details` (per category, rationale, evidence), `ai_conversations`, `ai_messages` |
| Messaging | `conversations` (1:1 with match), `conversation_members` (lastReadAt), `messages` (unique sender+clientId, full-text body), `message_attachments` |
| Community | `posts` (denormalised like/comment counts, full-text), `post_media`, `poll_options`, `poll_votes`, `comments` (self-relation replies), `post_likes` (PK post+user), `follows`, `bookmarks` |
| Meetings | `meetings` (UTC `startsAt`, IANA `timezone`, status, reminderSentAt) |
| Notifications | `notifications`, `device_tokens`, `notification_preferences` |
| Investor tools | `investment_pipelines` (unique investor+startup), `pipeline_notes` |
| Trust & safety | `verification_requests`, `blocked_users`, `reports`, `audit_logs`, `search_history` |

## Integrity guarantees in the schema
- One match per user pair: `@@unique([userAId, userBId])`, with IDs ordered before insert.
- One swipe per actor/target, so repeated swipes are updates, never duplicates.
- One like per user per post, using a composite primary key.
- Message idempotency: `@@unique([senderId, clientId])`.
- One pipeline row per investor/startup.

## Indexes for hot paths
- `users(role, status, discoverable)`, `users(lastActiveAt)` for discovery.
- `messages(conversationId, createdAt)` for chat pagination.
- `posts(createdAt)` and `posts(category, createdAt)` for feeds.
- `notifications(userId, createdAt)` and `notifications(userId, readAt)`.
- `swipes(targetUserId, direction)` for reciprocal lookups.
- `FULLTEXT` on users(fullName, headline), investor_profiles(firmName, thesis), startups(name, tagline, description), posts(body) and messages(body).

## Commands
```bash
npx prisma migrate deploy      # apply migrations
npx prisma migrate dev         # create new migrations in development
npm run db:seed                # fictional demo data (refuses in production)
npm run db:reset               # drop, re-migrate and re-seed (development)
```

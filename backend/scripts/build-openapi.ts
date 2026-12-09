/**
 * Generates backend/openapi.json (served at /docs). Run: npx tsx scripts/build-openapi.ts
 * Request validation itself lives in the Zod schemas next to each route; this file documents them.
 */
import fs from 'node:fs';
import path from 'node:path';

type Field = string; // "name:type" | "name?:type"
type Route = [method: string, path: string, summary: string, tag: string, body?: Field[], auth?: boolean];

const R: Route[] = [
  // Auth
  ['post', '/auth/register', 'Register with email & password', 'Auth', ['fullName:string', 'email:string', 'password:string', 'acceptTerms:boolean'], false],
  ['post', '/auth/login', 'Sign in (web clients get refresh token as HttpOnly cookie when X-FM-Client: web)', 'Auth', ['email:string', 'password:string'], false],
  ['post', '/auth/google', 'Sign in with a Google ID token (verified server-side)', 'Auth', ['idToken:string'], false],
  ['post', '/auth/apple', 'Sign in with an Apple identity token (verified against Apple JWKS)', 'Auth', ['identityToken:string', 'fullName?:string'], false],
  ['post', '/auth/refresh', 'Rotate refresh token (body for mobile, cookie for web)', 'Auth', ['refreshToken?:string'], false],
  ['post', '/auth/logout', 'Revoke the current session', 'Auth'],
  ['post', '/auth/logout-all', 'Revoke all sessions', 'Auth'],
  ['post', '/auth/verify-email', 'Verify email with link token or 6-digit code', 'Auth', ['token?:string', 'email?:string', 'code?:string'], false],
  ['post', '/auth/resend-verification', 'Send a new verification code', 'Auth'],
  ['post', '/auth/forgot-password', 'Request password reset (enumeration-safe)', 'Auth', ['email:string'], false],
  ['post', '/auth/reset-password', 'Reset password with a single-use token', 'Auth', ['token:string', 'password:string'], false],
  ['post', '/auth/change-password', 'Change password (signs out other sessions)', 'Auth', ['currentPassword?:string', 'newPassword:string']],
  ['get', '/auth/sessions', 'List active sessions', 'Auth'],
  ['delete', '/auth/sessions/{id}', 'Revoke a session', 'Auth'],
  ['get', '/auth/providers', 'Which sign-in providers are configured', 'Auth', undefined, false],
  ['delete', '/auth/account', 'Permanently delete the account', 'Auth', ['password?:string', 'confirm:string']],
  // Profiles & startups
  ['get', '/profiles/me', 'Current account + full own profile', 'Profiles'],
  ['patch', '/profiles/me', 'Update basics and privacy settings', 'Profiles', ['fullName?:string', 'headline?:string', 'bio?:string', 'location?:string', 'linkedinUrl?:string', 'website?:string', 'avatarUrl?:string', 'discoverable?:boolean', 'showOnlineStatus?:boolean', 'showReadReceipts?:boolean', 'aiProcessingConsent?:boolean']],
  ['post', '/profiles/me/role', 'Select role (FOUNDER | INVESTOR | MENTOR)', 'Profiles', ['role:string']],
  ['patch', '/profiles/me/founder', 'Save founder wizard draft', 'Profiles', ['education?:string', 'experience?:string', 'skills?:array', 'wizardStep?:integer']],
  ['patch', '/profiles/me/investor', 'Save investor wizard draft & preferences', 'Profiles', ['firmName?:string', 'investorType?:string', 'thesis?:string', 'minInvestment?:number', 'maxInvestment?:number', 'preferredStages?:array', 'industries?:array', 'preferredGeographies?:array']],
  ['post', '/profiles/me/publish', 'Publish profile (validates required fields)', 'Profiles'],
  ['get', '/profiles/{id}', 'Public profile (confidential data filtered by match status)', 'Profiles'],
  ['get', '/industries', 'Industry list', 'Profiles', undefined, false],
  ['post', '/startups', 'Create startup (founders)', 'Startups', ['name:string', 'industries?:array', 'stage?:string', 'fundingRequired?:number', 'metrics?:object', 'financialsVisibility?:string', 'pitchDeckVisibility?:string']],
  ['get', '/startups/mine', 'Own startup', 'Startups'],
  ['get', '/startups/{id}', 'Startup detail (visibility-aware)', 'Startups'],
  ['patch', '/startups/{id}', 'Update startup (owner only)', 'Startups', ['name?:string', 'metrics?:object']],
  ['post', '/startups/{id}/documents', 'Attach uploaded document', 'Startups', ['uploadId:string', 'kind:string', 'title?:string', 'visibility?:string']],
  ['delete', '/startups/{id}/documents/{docId}', 'Remove document', 'Startups'],
  ['post', '/uploads?purpose=avatar|cover|logo|post|product|pitch_deck|document|chat|verification', 'Multipart upload (field "file"); type sniffed from content', 'Uploads'],
  ['get', '/uploads/{id}/url', 'Fresh signed URL for an authorised private file', 'Uploads'],
  ['delete', '/uploads/{id}', 'Delete own upload', 'Uploads'],
  // Discovery & matching
  ['get', '/discovery', 'Discovery deck (mode, filters, cursor) ranked by AI compatibility', 'Discovery'],
  ['get', '/discovery/recommendations', 'Recommendation history', 'Discovery'],
  ['get', '/discovery/preferences', 'Saved filters', 'Discovery'],
  ['put', '/discovery/preferences', 'Save filters', 'Discovery'],
  ['post', '/swipes', 'Record swipe; mutual INTERESTED creates a match (idempotent)', 'Matching', ['targetUserId:string', 'direction:string']],
  ['post', '/swipes/undo', 'Undo latest non-matching swipe (10 min window)', 'Matching'],
  ['get', '/matches', 'Active matches (?q= search)', 'Matching'],
  ['get', '/matches/{id}', 'Match detail', 'Matching'],
  ['delete', '/matches/{id}', 'Unmatch', 'Matching'],
  ['get', '/shortlists', 'Shortlist', 'Matching'],
  ['post', '/shortlists', 'Add to shortlist', 'Matching', ['targetUserId:string']],
  ['delete', '/shortlists/{targetUserId}', 'Remove from shortlist', 'Matching'],
  ['get', '/connections', 'Connection requests (?box=incoming|outgoing)', 'Matching'],
  ['post', '/connections', 'Send connection request', 'Matching', ['toUserId:string', 'message?:string']],
  ['post', '/connections/{id}/{action}', 'accept | decline | cancel', 'Matching'],
  // Messaging
  ['get', '/conversations', 'Conversation list with unread counts', 'Messaging'],
  ['get', '/conversations/unread-count', 'Unread totals', 'Messaging'],
  ['get', '/conversations/{id}/messages', 'Paginated history (?before=&limit=)', 'Messaging'],
  ['post', '/conversations/{id}/messages', 'Send (clientId = idempotency key)', 'Messaging', ['clientId:string', 'body:string', 'attachmentUploadIds?:array']],
  ['post', '/conversations/{id}/read', 'Mark read (emits read receipt if allowed)', 'Messaging'],
  ['get', '/conversations/{id}/search', 'Search messages (?q=)', 'Messaging'],
  // Community
  ['get', '/posts', 'Feed (?feed=for_you|following|startups|investors|funding|launches|insights|bookmarks)', 'Community'],
  ['post', '/posts', 'Create post', 'Community', ['body:string', 'category?:string', 'mediaUploadIds?:array', 'pollOptions?:array']],
  ['get', '/posts/{id}', 'Post detail', 'Community'],
  ['patch', '/posts/{id}', 'Edit own post', 'Community', ['body?:string', 'category?:string']],
  ['delete', '/posts/{id}', 'Delete own post', 'Community'],
  ['post', '/posts/{id}/like', 'Like (idempotent)', 'Community'],
  ['delete', '/posts/{id}/like', 'Unlike', 'Community'],
  ['post', '/posts/{id}/bookmark', 'Bookmark', 'Community'],
  ['delete', '/posts/{id}/bookmark', 'Remove bookmark', 'Community'],
  ['post', '/posts/{id}/poll/vote', 'Vote in poll', 'Community', ['optionId:string']],
  ['get', '/posts/{id}/comments', 'Comments', 'Community'],
  ['post', '/posts/{id}/comments', 'Comment / reply', 'Community', ['body:string', 'parentId?:string']],
  ['delete', '/comments/{id}', 'Delete comment', 'Community'],
  ['post', '/users/{id}/follow', 'Follow', 'Community'],
  ['delete', '/users/{id}/follow', 'Unfollow', 'Community'],
  ['get', '/users/{id}/followers', 'Followers', 'Community'],
  // Meetings / notifications / pipeline
  ['get', '/meetings', 'Meetings (?scope=upcoming|pending|past|all)', 'Meetings'],
  ['post', '/meetings', 'Request meeting with a match', 'Meetings', ['inviteeId:string', 'title:string', 'startsAt:string', 'durationMinutes:integer', 'timezone:string', 'agenda?:string', 'meetingLink?:string']],
  ['patch', '/meetings/{id}', 'Update / reschedule', 'Meetings'],
  ['post', '/meetings/{id}/{action}', 'accept | decline | cancel', 'Meetings'],
  ['get', '/meetings/{id}/ics', 'iCalendar export', 'Meetings'],
  ['get', '/notifications', 'Notification history (cursor)', 'Notifications'],
  ['get', '/notifications/unread-count', 'Unread count', 'Notifications'],
  ['post', '/notifications/{id}/read', 'Mark read', 'Notifications'],
  ['post', '/notifications/read-all', 'Mark all read', 'Notifications'],
  ['get', '/notifications/preferences', 'Preferences', 'Notifications'],
  ['put', '/notifications/preferences', 'Update preferences', 'Notifications'],
  ['post', '/notifications/device-tokens', 'Register FCM token', 'Notifications', ['token:string', 'platform:string']],
  ['delete', '/notifications/device-tokens', 'Unregister FCM token', 'Notifications', ['token:string']],
  ['get', '/pipeline', 'Investor pipeline (investors only)', 'Pipeline'],
  ['post', '/pipeline', 'Add startup', 'Pipeline', ['startupId:string', 'stage?:string']],
  ['patch', '/pipeline/{id}', 'Move stage / set reminder', 'Pipeline', ['stage?:string', 'reminderAt?:string']],
  ['delete', '/pipeline/{id}', 'Remove', 'Pipeline'],
  ['get', '/pipeline/{id}/notes', 'Private notes', 'Pipeline'],
  ['post', '/pipeline/{id}/notes', 'Add private note', 'Pipeline', ['body:string']],
  ['delete', '/pipeline/{id}/notes/{noteId}', 'Delete note', 'Pipeline'],
  ['get', '/comparison', 'Compare 2–3 startups (?startupIds=a,b,c)', 'Pipeline'],
  // Search / safety / AI / admin
  ['get', '/search', 'Unified full-text search (?q=&type=)', 'Search'],
  ['get', '/search/suggestions', 'Suggestions & recent searches', 'Search'],
  ['get', '/search/history', 'Search history', 'Search'],
  ['delete', '/search/history', 'Clear search history', 'Search'],
  ['get', '/blocks', 'Blocked users', 'Safety'],
  ['post', '/blocks', 'Block user', 'Safety', ['userId:string']],
  ['delete', '/blocks/{userId}', 'Unblock', 'Safety'],
  ['post', '/reports', 'Report user/post/comment/message', 'Safety', ['targetType:string', 'targetId:string', 'reason:string', 'details?:string']],
  ['post', '/verification', 'Request verification (reviewed by admin)', 'Safety', ['uploadId?:string', 'note?:string']],
  ['get', '/verification/me', 'My verification requests', 'Safety'],
  ['post', '/ai/assessments', 'Run rubric assessment (startup owner)', 'AI', ['startupId:string']],
  ['get', '/ai/assessments/{id}', 'Assessment (redacted for unauthorised viewers)', 'AI'],
  ['get', '/ai/startups/{id}/history', 'Assessment history', 'AI'],
  ['get', '/ai/startups/{id}/investor-recommendations', 'Top compatible investors (owner)', 'AI'],
  ['get', '/ai/status', 'AI service / assistant provider status', 'AI'],
  ['post', '/ai/pitch-assistant', 'Chat with the pitch assistant', 'AI', ['message:string', 'conversationId?:string', 'includeStartupContext?:boolean']],
  ['get', '/ai/conversations', 'Assistant conversations', 'AI'],
  ['get', '/ai/conversations/{id}', 'Assistant conversation', 'AI'],
  ['delete', '/ai/conversations/{id}', 'Delete assistant conversation', 'AI'],
  ['delete', '/ai/conversations', 'Clear all assistant conversations', 'AI'],
  ['post', '/ai/conversations/{id}/regenerate', 'Regenerate last reply', 'AI', ['includeStartupContext?:boolean']],
  ['get', '/me/export', 'Personal data export (JSON)', 'Profiles'],
  ['get', '/admin/stats', 'Platform statistics (ADMIN)', 'Admin'],
  ['get', '/admin/users', 'Users (ADMIN)', 'Admin'],
  ['patch', '/admin/users/{id}/status', 'Suspend / reactivate (ADMIN)', 'Admin', ['status:string']],
  ['get', '/admin/reports', 'Reports queue (ADMIN)', 'Admin'],
  ['patch', '/admin/reports/{id}', 'Review report (ADMIN)', 'Admin', ['status:string', 'hideContent?:boolean']],
  ['get', '/admin/verification', 'Pending verifications (ADMIN)', 'Admin'],
  ['post', '/admin/verification/{id}', 'Approve / reject verification (ADMIN)', 'Admin', ['decision:string', 'reviewNote?:string']],
  ['get', '/admin/audit-logs', 'Audit log (ADMIN)', 'Admin'],
  ['get', '/health', 'Health check (DB + AI service)', 'System', undefined, false],
];

const schemaOf = (fields: Field[]) => {
  const properties: Record<string, object> = {};
  const required: string[] = [];
  for (const f of fields) {
    const [rawName, type] = f.split(':');
    const optional = rawName.endsWith('?');
    const name = rawName.replace('?', '');
    properties[name] = type === 'array' ? { type: 'array', items: { type: 'string' } } : { type };
    if (!optional) required.push(name);
  }
  return { type: 'object', properties, ...(required.length ? { required } : {}) };
};

const paths: Record<string, Record<string, object>> = {};
for (const [method, rawPath, summary, tag, body, auth = true] of R) {
  const p = rawPath.split('?')[0];
  const params = [...p.matchAll(/\{(\w+)\}/g)].map((m) => ({ name: m[1], in: 'path', required: true, schema: { type: 'string' } }));
  paths[p] ??= {};
  paths[p][method] = {
    tags: [tag],
    summary,
    ...(params.length ? { parameters: params } : {}),
    ...(auth ? { security: [{ bearerAuth: [] }] } : { security: [] }),
    ...(body ? { requestBody: { required: true, content: { 'application/json': { schema: schemaOf(body) } } } } : {}),
    responses: {
      '200': { description: 'Success', content: { 'application/json': { schema: { $ref: '#/components/schemas/Success' } } } },
      '400': { $ref: '#/components/responses/Error' },
      '401': { $ref: '#/components/responses/Error' },
      '403': { $ref: '#/components/responses/Error' },
      '404': { $ref: '#/components/responses/Error' },
    },
  };
}

const spec = {
  openapi: '3.0.3',
  info: {
    title: 'FounderMatch AI API',
    version: '1.0.0',
    description: 'REST API under /api/v1. Real-time messaging uses Socket.IO (events: message:send, typing, conversation:read → message:new, message:read, message:delivered, typing, presence, notification:new).',
  },
  servers: [{ url: '/api/v1' }],
  components: {
    securitySchemes: { bearerAuth: { type: 'http', scheme: 'bearer', bearerFormat: 'JWT' } },
    schemas: {
      Success: { type: 'object', properties: { success: { type: 'boolean', example: true }, data: {}, message: { type: 'string' } } },
      Error: { type: 'object', properties: { success: { type: 'boolean', example: false }, error: { type: 'object', properties: { code: { type: 'string', example: 'VALIDATION_ERROR' }, message: { type: 'string' }, details: {} } } } },
    },
    responses: { Error: { description: 'Error', content: { 'application/json': { schema: { $ref: '#/components/schemas/Error' } } } } },
  },
  paths,
};

const out = path.resolve(__dirname, '..', 'openapi.json');
fs.writeFileSync(out, JSON.stringify(spec, null, 2));
console.log(`Wrote ${Object.keys(paths).length} paths (${R.length} operations) to ${out}`);

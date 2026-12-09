# Authentication

## Email & password (always available)
- Passwords: minimum 8 characters, at least one letter and one number. Hashed with **bcrypt** (cost 12).
- Login failures return a generic `Invalid email or password`. A dummy hash comparison equalises timing for unknown emails.
- 5 failed attempts lock the account for 15 minutes. Auth routes are rate-limited (30 requests / 15 min / IP).
- **Email verification:** a 6-digit code plus a link token, both SHA-256 hashed, expiring after 30 minutes, single use. The app's OTP screen supports paste and autofill and has a resend countdown. Without SMTP, the code is only logged; with `DEV_EXPOSE_TOKENS=true` (never in production) it's also returned to the app and shown with a "Development mode" label.
- **Password reset:** the response is identical whether or not the email exists. The token is hashed, lasts 30 minutes and is single use. A successful reset revokes all sessions.

## Sessions & tokens
| Token | Lifetime | Storage (mobile) | Storage (web) |
|---|---|---|---|
| Access JWT (`sub`, `role`, `sid`) | 15 min | memory | memory |
| Refresh token (opaque, 48 random bytes) | 30 days | `flutter_secure_storage` (Keychain / Keystore) | HttpOnly `fm_rt` cookie, `SameSite=Lax`, path `/api/v1/auth`, `Secure` in production |

- Each request verifies the JWT **and** loads the session row. Logout, logout-all, password change and admin suspension take effect immediately.
- **Rotation with reuse detection:** every refresh marks the old session as rotated and creates a new one in the same family. Presenting an already-rotated token revokes the whole family, which handles token theft.
- The Flutter `ApiClient` shares one in-flight refresh among concurrent 401s, so legitimate parallel requests don't trigger reuse detection.
- **Web CSRF defence:** cookie-based refresh requires the custom `X-FM-Client: web` header. That forces a CORS preflight, and only allow-listed origins pass it. The access token is never stored in `localStorage`.
- "Remember me" off: the refresh token is kept only in memory, so closing the app ends the session.

## External providers (configuration required)
| Provider | Server config | App config | Verification |
|---|---|---|---|
| Google | `GOOGLE_CLIENT_IDS` (comma-separated audiences) | `--dart-define=GOOGLE_SERVER_CLIENT_ID=…` (+ `GOOGLE_CLIENT_ID` on iOS), `google-services.json` / reversed client ID URL scheme | `google-auth-library` `verifyIdToken` (signature, audience, expiry) |
| Apple | `APPLE_CLIENT_IDS` (bundle/service IDs) | `--dart-define=APPLE_SIGN_IN_ENABLED=true`, Sign in with Apple capability | `jose` against Apple's JWKS (issuer + audience) |
| Phone OTP | not implemented | — | Returns `NOT_CONFIGURED`; needs an SMS provider (Twilio, Firebase Phone Auth) |

Account linking: an existing provider link signs the user in. A verified provider email that matches an existing account links to it. An unverified email that matches an existing account is refused (`LINK_REQUIRES_VERIFIED_EMAIL`), so no duplicate accounts are created for the same verified identity.

When a provider isn't configured, the API returns HTTP 503 `NOT_CONFIGURED` and the app explains this. **Successful external sign-in is never simulated.**

## Roles
`FOUNDER`, `INVESTOR` and `MENTOR` are chosen after registration (`POST /profiles/me/role`), and the role locks once the profile is published. `ADMIN` can only be set directly in the database. The client is told to refresh its token after a role change; the server always re-reads the role from the DB anyway.

# Deployment & configuration

## Local (without Docker)
See the README "Run it locally" section. The ports are:
- API: 3000
- AI service: 8000
- Flutter web dev server: 5000 (`flutter run -d chrome --web-port 5000`)

## Docker Compose
```bash
cp backend/.env.example backend/.env && cp ai-service/.env.example ai-service/.env   # fill secrets
docker compose up -d --build
docker compose exec backend npx tsx prisma/seed.ts   # optional demo data (dev only)
```
Services: `mysql` (8.0), `redis` (reserved for scaling), `ai-service`, `backend` (runs `prisma migrate deploy` on start). The Flutter app runs separately.

## Separate production services (Render)

`render.yaml` describes four separate services: the public Flutter web app, public Node API, private AI service, and private MySQL with a persistent disk. The web container builds Flutter with the API URL supplied from the API service, and Nginx serves Flutter routes with an SPA fallback. The backend entrypoint constructs its internal database and AI URLs from Render's private service references, waits for MySQL migrations, then starts the API.

To deploy, push this repository to GitHub, create a Render Blueprint from that repository, and sync the `render.yaml` Blueprint. The API and web public URLs are assigned by Render during service creation; check each service's dashboard for the live URLs. The AI service and database remain private. The MySQL persistent disk requires a paid Render plan. Configure `ASSISTANT_PROVIDER` and the matching provider API key on the AI service to enable hosted-model answers; the built-in assessment and matching endpoints do not require an external model key.

The deployment has not been run from this checkout because Docker and hosting credentials are not available in the local environment.

## API base URL per platform
| Target | URL |
|---|---|
| Android emulator | `http://10.0.2.2:3000/api/v1` (debug default) |
| Flutter web (local) | `http://localhost:3000/api/v1` (debug default) |
| iOS simulator | `http://localhost:3000/api/v1` |
| Physical device | `--dart-define=API_BASE_URL=http://<LAN-IP>:3000/api/v1` (debug) or HTTPS |
| Release builds | **must** pass `--dart-define=API_BASE_URL=https://…`; otherwise the app shows a configuration error instead of using a dev URL |

## Optional integrations
| Integration | Backend env | Flutter | Notes |
|---|---|---|---|
| SMTP email | `SMTP_URL`, `MAIL_FROM` | — | Without it, emails are logged (dev) |
| Google Sign-In | `GOOGLE_CLIENT_IDS` | `--dart-define=GOOGLE_SERVER_CLIENT_ID=… [GOOGLE_CLIENT_ID=…]`, Android SHA-1 in Firebase/Google Cloud, iOS URL scheme | Web Google button not implemented |
| Sign in with Apple | `APPLE_CLIENT_IDS` | `--dart-define=APPLE_SIGN_IN_ENABLED=true`, Xcode capability | iOS/macOS only |
| Push (FCM) | `FIREBASE_SERVICE_ACCOUNT_PATH` | `--dart-define=FIREBASE_ENABLED=true`, `android/app/google-services.json` + Google Services Gradle plugin, `ios/Runner/GoogleService-Info.plist`, APNs key | In-app notifications work without it |
| AI assistant | `ai-service/.env`: `ASSISTANT_PROVIDER` + key | — | Without a key the app shows "Configuration required" |
| Object storage | swap `backend/src/services/storage.ts` adapter | — | Local disk adapter ships; keep private files behind signed URLs |

## Builds
```bash
cd mobile
flutter build apk --debug
flutter build apk --release        # needs android/key.properties + keystore (not included)
flutter build appbundle --release  # same
flutter build web --release --dart-define=API_BASE_URL=https://api.example.com/api/v1
flutter build ipa                  # macOS + Xcode + Apple signing only
```
Serve `mobile/build/web` from any static host. Configure SPA fallback (all paths → `index.html`) so deep links and refresh work with the path URL strategy.

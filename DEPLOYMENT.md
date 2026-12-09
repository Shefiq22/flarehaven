# Deployment

## Backend (Node.js + MongoDB)

Requirements: Node 18+, MongoDB 6+ (self-hosted or Atlas).

```bash
cd backend
npm ci
cp .env.example .env
```

Environment variables (`.env`):

| Var | Required | Notes |
|---|---|---|
| `MONGODB_URI` | yes | e.g. `mongodb+srv://user:pass@cluster/db` or `mongodb://127.0.0.1:27017/flarehaven` |
| `JWT_SECRET` | yes | long random string — tokens are invalidated if changed |
| `PORT` | no | default `3000` |
| `BASE_URL` | yes in prod | public URL of the API (used in password-reset links) |
| `CLINICIAN_CODE` | yes | shared code clinicians must enter at sign-up — change it! |
| `SMTP_HOST/PORT/USER/PASS` | for email resets | without SMTP, reset links are printed to the server log |
| `NODE_ENV=production` | recommended | hides dev reset tokens |

Run under a process manager:

```bash
NODE_ENV=production node index.js          # or: pm2 start index.js --name flarehaven
```

The API listens on `/api/*`. Health check: `GET /api/health`.

### Before real patients

- The model in `model.json` is trained on **synthetic** data (see `M.note` /
  `/api/health`). Retrain on ≥300 real labelled records exported via the
  clinician CSV export before clinical use.
- Put the API behind HTTPS (reverse proxy: nginx/Caddy). The app sends bearer
  tokens; cleartext HTTP only works for local development (`usesCleartextTraffic`
  is enabled in the Android manifest for that reason — disable it for release).
- Set a strong `JWT_SECRET` and `CLINICIAN_CODE`; consider replacing the shared
  clinician code with an admin approval flow for larger deployments.
- Rate limiting is in-memory per instance — use a shared store (e.g. Redis)
  if running multiple replicas.

## Flutter app

```bash
cd frontend
flutter build apk --release --dart-define=API_URL=https://api.example.com
flutter build appbundle --release --dart-define=API_URL=https://api.example.com
```

iOS (macOS + Xcode required):

```bash
flutter create --platforms ios .
flutter build ipa --dart-define=API_URL=https://api.example.com
```

Notes:

- `API_URL` defaults to `http://localhost:3000`. For the Android emulator use
  `http://10.0.2.2:3000`; physical devices need the machine's LAN IP or the
  deployed HTTPS URL.
- Offline mode: check-ins are queued in `SharedPreferences` and synced when
  connectivity returns; scoring falls back to the bundled `/api/model` weights.
- Notifications: Android 13+ requests `POST_NOTIFICATIONS` at runtime;
  exact-alarm permission is requested by the plugin where supported (we schedule
  inexact alarms, so it is not strictly required).

## Retraining loop

1. Clinicians record confirmed diagnoses in the app (patient detail → Confirmed diagnosis).
2. Clinician exports `flarehaven_labelled.csv` (consented, `research=true` patients only).
3. `cd ml && python3 train.py ../flarehaven_labelled.csv` → writes `backend/model.json`.
4. Restart the backend; new assessments record `modelVersion` so results stay comparable.

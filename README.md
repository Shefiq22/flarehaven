# FlareHaven

Pelvic-health screening app for endometriosis risk. Three parts:

```
fh/
├── backend/    Node.js + Express + MongoDB REST API (auth, assessments, clinician tools, diary, CSV export)
├── frontend/   Flutter mobile app (Android; iOS folder can be generated on a Mac with Xcode)
└── ml/         Python training pipeline → exports model.json consumed by the backend
```

## Quick start

### 1. Backend

```bash
cd backend
npm install
cp .env.example .env          # set MONGODB_URI, JWT_SECRET, CLINICIAN_CODE
npm start                     # needs MongoDB running (local or Atlas)
```

Seed demo data (optional): `node seed.js` (uses `BASE_URL`, default `http://localhost:3000`).

### 2. ML model

```bash
cd ml
pip install pandas scikit-learn
python3 train.py                                  # retrain on synthetic data → ../backend/model.json
python3 train.py ../flarehaven_labelled.csv       # retrain on real clinician-labelled export
```

### 3. Flutter app

```bash
cd frontend
flutter pub get
flutter run                      # defaults to http://localhost:3000
flutter run --dart-define=API_URL=http://10.0.2.2:3000   # Android emulator
flutter run --dart-define=API_URL=https://api.example.com # production
```

iOS: on a Mac with Xcode run `flutter create --platforms ios .` inside `frontend/`, then `flutter run`.

## Tests

```bash
cd backend && npm test     # node:test unit tests for scoring/cleaning (no DB needed)
cd frontend && flutter test
flutter analyze            # run from frontend/
```

## Features

- 6-step symptom questionnaire with explainable risk result (band + drivers)
- Patient dashboard: check-in history, clinician notes, care tips
- Pain & cycle diary (daily pain 0–10, bleeding, notes) — stored per user
- Clinician dashboard: clinic-scoped patient list, confirmed-diagnosis capture,
  clinical notes, anonymised CSV export of labelled data for retraining
- Offline check-ins: queued locally and synced when back online; model scores
  locally when the API is unreachable
- Monthly check-in reminders (local notifications, no server needed)
- In-app PDF screening report (share/print)
- Localisation: English, Français, Kiswahili, Español (profile → Language)
- Security: rate-limited auth, login lockout, security headers, change password,
  account deletion, consent + 18+ check at sign-up, clinic-scoped data

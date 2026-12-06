# Valify biometrics demo

Hands-on demo for **[VIDV Biometrics](https://valify.gitbook.io/valify-ios-sdk-documentation/biometrics-sdk-recommended/overview)** (standalone liveness / face match) plus a **client Q&A** tab that ties it to the **[Auth SDK](https://valify.gitbook.io/auth-sdk)** identity flows.

Use this before your client integrates so you can show a real SDK session and answer questions about tokens, flows, and result handling.

## What’s in the repo

| Path | Purpose |
|------|---------|
| `backend/` | Small **BFF** — mints OAuth access tokens and `client_assertion` JWTs (secrets stay on the server). |
| `demo_app/` | **Flutter** app — launches the native biometrics SDK on a **physical** Android/iOS device. |
| `docs/CLIENT_QA.md` | Talking points for client meetings. |

## Prerequisites

- Python 3.10+
- Flutter 3.x
- Valify **staging** credentials (bundle key, API user/password, client id/secret)
- **Physical phone** with a front camera (simulators are not supported for camera liveness)

## 1. Start the BFF

```powershell
cd backend
python -m venv .venv
.\.venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env
# Fill .env from Valify’s integration email (see table in backend/.env.example)
uvicorn main:app --reload --host 0.0.0.0 --port 8000
```

Check: [http://localhost:8000/health](http://localhost:8000/health)

### Endpoints

- `POST /api/biometrics/access-token` — OAuth token for the Biometrics SDK (`grant_type=client_credentials`, same as Postman)
- `GET /api/oauth-check` — quick OAuth smoke test
- `POST /api/auth/client-assertion` — HS256 JWT for **VIDV Auth SDK 4.1.x** (native Android/iOS)
- `GET /config/public` — `bundle_key` and base URLs for the app (no secrets)

## 2. Run the Flutter demo

```powershell
cd demo_app
flutter pub get
flutter devices
```

On a **physical device**, set the **BFF base URL** in the app to your PC’s LAN address, for example `http://192.168.1.50:8000` (not `localhost`).

```powershell
flutter run
```

1. Open **Run SDK** → **Test BFF** (green cloud icon).
2. Choose **Active** or **Passive** liveness.
3. Tap **Start liveness check** and complete the SDK UI.

### OCR + face match + liveness

Use the **OCR+Match** tab:

1. Capture **NID front** and **back** (rear camera).
2. Tap **Run OCR → liveness → face match** — BFF calls `api/v1.4/ocr/`, then the SDK runs active liveness with `facematch_ocr_transactionId`.
3. Use the **same OAuth token** for OCR and biometrics (handled by BFF) so same-session face match works.
4. Review the JSON result (state, codes, `transactionId`, audit flags).

## Auth SDK vs Biometrics SDK

| | Biometrics SDK (this demo) | Auth SDK |
|--|---------------------------|----------|
| Use case | Liveness ± face match only | Full registration, login, KYC, FRA checks |
| App credentials | OAuth `access_token` + `bundle_key` + services `base_url` | `client_assertion` + `bundle_key` + DI `base_url` (+ optional `user_reference_id` or SSO grant) |
| Biometrics role | Entire session | KYC step + login fallback when geo &gt; 80 km |

Native Auth integration (4.1.5): see [Auth SDK Android implementation guide](https://valify.gitbook.io/auth-sdk). Mint `client_assertion` via `POST /api/auth/client-assertion` or `backend/mint_client_assertion.py`.

The bundled Flutter Auth plugin (`crossplatform_flutter_vidvauth`) targets an older `client_id` API; for Auth SDK demos, prefer **native Android/iOS** until the Flutter bridge is updated.

## Android notes

- Valify Artifactory is configured in `demo_app/android/build.gradle.kts` (`sdk` / `sdk123456`).
- `minSdk` is **24**.
- Register nested host activities when integrating **VIDV Auth** (see Auth SDK installation guide). The biometrics Flutter plugin merges its own host activity.

## Security

- Do **not** commit `backend/.env`.
- Do **not** put `client_secret` or API passwords in the mobile app.
- Request a **fresh** biometrics access token per SDK session; reuse only within Valify’s 10-minute / 3-call OAuth limits.

## Docs

- [Auth SDK overview](https://valify.gitbook.io/auth-sdk)
- [Biometrics SDK overview](https://valify.gitbook.io/valify-ios-sdk-documentation/biometrics-sdk-recommended/overview)
- [OAuth token API](https://valify.gitbook.io/documentation/introduction/oauth-token)
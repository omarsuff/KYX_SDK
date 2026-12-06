# Client Q&A — Valify biometrics & Auth SDK

## “Where does biometrics fit in Auth SDK?”

In **[Auth SDK](https://valify.gitbook.io/auth-sdk)**:

1. **Registration (KYC)** — after ID scan, users complete **liveness + face match** against the NID photo (configured on Valify’s backend).
2. **Returning login (3-factor)** — factor 2 is **biometric**: primary signal is **geolocation within 80 km**; fallback is **liveness + face match** (same underlying capability as the standalone Biometrics SDK).

You don’t reorder those steps in app code — Valify configures flow order and breakpoints on the backend.

## “Standalone Biometrics SDK vs Auth?”

Use **standalone VIDV Biometrics** when you only need:

- Passive or active liveness
- Optional face match to a **reference image** or **OCR transaction ID**

Use **Auth SDK** when you need the full regulated journey (OTP, NID, government checks, account creation, login).

This repo’s Flutter app demonstrates **standalone** biometrics; the BFF also mints **`client_assertion`** for native Auth SDK trials.

## “What must our backend do?”

| SDK | Backend responsibility |
|-----|------------------------|
| Biometrics | `POST` Valify OAuth token (`grant_type=password`) — hand `access_token` to the app immediately before `startBiometrics`. |
| Auth 4.1.x | Mint **new** `client_assertion` (HS256, `aud` = `https://di.valifystage.com` or prod DI URL) per `start()`. Never ship `client_secret` in the app. |

Reference: [Pre-integration backend configuration](https://valify.gitbook.io/auth-sdk).

## “Active or passive liveness?”

| Flow | UX | When to recommend |
|------|-----|-------------------|
| Passive | Hold still ~2.5s | Speed, low friction |
| Active | Still capture + head movements (configurable count/timer) | Higher assurance, anti-spoofing |

## “Face match failed but liveness passed?”

With face match enabled, both must succeed. Typical codes:

- **7106** — not live  
- **7105** — live but face did not match  
- **7107** — neither live nor matched  

Liveness-only sessions always report `faceMatched: false` on success.

## “What about permissions?”

- **Camera** — required; SDK prompts at runtime. Denial → **7011**.  
- **Location** — required for **Auth SDK** `/auth/start`; optional for biometrics if `collect_user_info` is true → **7012** if denied.

## “Can we customize the UI?”

Yes — primary color, logo, language (`en` / `ar` / `fr`), bright/dark capture chrome, voice-over, instruction count, excluded head directions. Server may gate some options (e.g. removing Valify logo).

## “How do we handle user cancel?”

Expect exactly **one** terminal callback per session. `UserExit` / `EXIT` — user closed the flow; partial `data` may still be present. Do not call `start` again until the previous callback fires.

## “What should we log?”

Log `state`, `code`, `message`, `transactionId`, audit flags — **not** Base64 face images or video frames.

## “Backend-to-backend verification?”

Valify supports **server-side inquiry** so the final decision isn’t trusted from the client alone. Mention this for regulated clients who need tamper-proof outcomes.
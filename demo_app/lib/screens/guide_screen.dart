import 'package:material_ui/material_ui.dart';

class GuideScreen extends StatelessWidget {
  const GuideScreen({super.key});

  @override
  Widget build(BuildContext context) {
    const authSdkUrl = 'https://valify.gitbook.io/auth-sdk';
    const bioSdkUrl =
        'https://valify.gitbook.io/valify-ios-sdk-documentation/biometrics-sdk-recommended/overview';

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Client Q&A cheat sheet',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 12),
        _card(
          context,
          title: 'Two ways to use biometrics',
          body: '''
1. **VIDV Biometrics SDK** (this demo) — liveness ± face match as a standalone API. You pass `base_url`, `bundle_key`, and a backend-minted OAuth access token per session.

2. **VIDV Auth SDK** ([Auth SDK]($authSdkUrl)) — full FRA identity journey. Biometrics runs inside registration/KYC and as the **second auth factor** when geolocation is outside 80 km (liveness + face match vs ID photo).''',
        ),
        _card(
          context,
          title: 'Active vs passive liveness',
          body: '''
- **Passive** — user holds still ~2.5s; fastest, lower friction.
- **Active** — passive capture, brief pause, then 1–10 head actions (left/right/up/down) with per-action timers; stronger anti-spoofing.

Typical active order: tutorial → face in oval → passive frames → head instructions → process API → callback.''',
        ),
        _card(
          context,
          title: 'Face match modes (optional)',
          body: '''
- **Liveness only** — proves a live person at the device.
- **vs OCR transaction ID** — match live face to a prior Valify document capture.
- **vs reference image** — match to JPEG bytes you supply.

Never set more than one face-match mode. Success with face match requires both live + matched (codes 7105–7107).''',
        ),
        _card(
          context,
          title: 'Security (what to tell integrators)',
          body: '''
- Never ship `client_secret` or API passwords in the mobile app.
- Biometrics: OAuth access token from your BFF on each SDK entry (10 min / 3 API calls reuse rules).
- Auth SDK 4.1.x: fresh `client_assertion` (HS256 JWT) per `start()` — see `backend/mint_client_assertion.py`.
- Do not log Base64 `livenessImage` / `videoFrames` in production.''',
        ),
        _card(
          context,
          title: 'Common result states',
          body: '''
- **SUCCESS** — verification passed; check `transactionId`, audit flags.
- **FAILURE / ServiceFailure** — ran but user did not pass (e.g. 7106 not live, 7105 live but not matched).
- **EXIT / UserExit** — user closed the flow.
- **ERROR / BuilderError** — config issue (7031 missing token) or permissions (7011 camera, 7012 location).''',
        ),
        const SizedBox(height: 8),
        Text(
          'Docs: $bioSdkUrl',
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    );
  }

  Widget _card(BuildContext context, {required String title, required String body}) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 8),
            Text(body),
          ],
        ),
      ),
    );
  }
}
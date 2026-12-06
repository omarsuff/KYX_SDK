import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:image_picker/image_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:vidvbiometrics_flutter_plugin/vidvbiometrics_flutter_plugin.dart';

import '../biometrics_response.dart';
import '../error_code_hints.dart';
import '../services/bff_client.dart';

/// OCR (NID) → transaction_id → active liveness with face match to ID photo.
class OcrFaceMatchScreen extends StatefulWidget {
  const OcrFaceMatchScreen({super.key, required this.initialBffUrl});

  final String initialBffUrl;

  @override
  State<OcrFaceMatchScreen> createState() => _OcrFaceMatchScreenState();
}

class _OcrFaceMatchScreenState extends State<OcrFaceMatchScreen> {
  late final TextEditingController _bffUrlController;
  late final TextEditingController _manualTxnController;
  final _picker = ImagePicker();

  bool _loading = false;
  bool _bffOnline = false;
  bool _sameSession = false;
  String? _servicesBaseUrl;
  String? _bundleKey;
  XFile? _front;
  XFile? _back;
  OcrSessionResult? _ocrSession;
  BiometricsOutcome? _lastOutcome;
  String _statusLine = 'Start with Test BFF, then scan the ID.';

  @override
  void initState() {
    super.initState();
    _bffUrlController = TextEditingController(text: widget.initialBffUrl);
    _manualTxnController = TextEditingController();
    _refreshBff();
  }

  @override
  void dispose() {
    _bffUrlController.dispose();
    _manualTxnController.dispose();
    super.dispose();
  }

  BffClient get _bff => BffClient(_bffUrlController.text.trim());

  String? get _faceMatchTxnId {
    final manual = _manualTxnController.text.trim();
    if (manual.isNotEmpty) return manual;
    return _ocrSession?.transactionId;
  }

  String? get _biometricsToken => _ocrSession?.accessToken;

  Future<void> _refreshBff() async {
    setState(() => _loading = true);
    try {
      final online = await _bff.healthCheck();
      Map<String, dynamic>? config;
      if (online) config = await _bff.fetchPublicConfig();
      if (!mounted) return;
      setState(() {
        _bffOnline = online;
        _servicesBaseUrl = config?['services_base_url'] as String?;
        _bundleKey = config?['bundle_key'] as String?;
        _statusLine = online ? 'BFF OK — scan NID front & back.' : 'BFF offline';
      });
    } catch (e) {
      setState(() {
        _bffOnline = false;
        _statusLine = 'BFF error';
        _lastOutcome = BiometricsOutcome.apiError(e.toString());
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _pick(bool front) async {
    final file = await _picker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.rear,
      imageQuality: 85,
    );
    if (file == null || !mounted) return;
    setState(() {
      if (front) {
        _front = file;
      } else {
        _back = file;
      }
      _ocrSession = null;
      _statusLine = 'Photos captured — tap Step 1: Run OCR.';
    });
  }

  Future<void> _runOcrOnly() async {
    if (!_bffOnline || _front == null || _back == null) {
      _toast('Test BFF and capture NID front + back first.');
      return;
    }
    setState(() {
      _loading = true;
      _lastOutcome = null;
      _ocrSession = null;
      _statusLine = 'Calling Valify OCR on BFF…';
    });
    try {
      final ocr = await _bff.runEgyNidOcr(
        frontImgBase64: base64Encode(await _front!.readAsBytes()),
        backImgBase64: base64Encode(await _back!.readAsBytes()),
      );
      if (!mounted) return;
      setState(() {
        _ocrSession = ocr;
        _manualTxnController.text = ocr.transactionId;
        _statusLine =
            'Step 1 done — OCR txn ${ocr.transactionId}. Now Step 2: your face (same person as ID).';
        _lastOutcome = null;
      });
    } catch (e) {
      setState(() {
        _statusLine = 'OCR failed — see Last result';
        _lastOutcome = BiometricsOutcome.apiError(e.toString());
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _runFaceMatchLiveness() async {
    final txn = _faceMatchTxnId;
    final token = _biometricsToken;
    if (txn == null || txn.isEmpty) {
      _toast('Complete Step 1 (OCR) or paste an OCR transaction ID.');
      return;
    }
    if (token == null || token.isEmpty) {
      _toast('Need OAuth token from Step 1 — run OCR again.');
      return;
    }
    if (_bundleKey == null || _servicesBaseUrl == null) {
      _toast('Test BFF first.');
      return;
    }

    setState(() {
      _loading = true;
      _lastOutcome = null;
      _statusLine = 'Opening SDK — liveness + match to OCR txn $txn…';
    });

    try {
      final params = <String, dynamic>{
        'base_url': _servicesBaseUrl,
        'access_token': token,
        'bundle_key': _bundleKey,
        'language': 'en',
        'flow': 'activeLiveness',
        'liveness_number_of_instructions': 3,
        'liveness_time_per_action': 10,
        'enable_voiceover': true,
        'show_error_message': true,
        'bright_ui': true,
        'primary_color': '#1A7F7A',
        'facematch_ocr_transactionId': txn,
        'facematch_same_session_constraint': _sameSession,
      };

      final raw = await VidvbiometricsFlutterPlugin.startBiometrics(params);
      if (raw == null || raw.isEmpty) {
        setState(() {
          _statusLine = 'SDK returned empty';
          _lastOutcome = BiometricsOutcome.apiError('SDK returned empty response');
        });
        return;
      }
      final outcome = BiometricsOutcome.parse(raw);
      setState(() {
        _lastOutcome = outcome;
        if (outcome.state == 'SUCCESS') {
          _statusLine = outcome.faceMatched == true
              ? 'Success — live + face matched ID photo.'
              : 'SDK finished SUCCESS — check faceMatched below (needs face-match mode).';
        } else {
          _statusLine = 'Step 2 ended: ${outcome.state}';
        }
      });
    } on PlatformException catch (e) {
      setState(() {
        _statusLine = 'Platform error';
        _lastOutcome = BiometricsOutcome.platformError(e.code, e.message);
      });
    } catch (e) {
      setState(() {
        _statusLine = 'Error';
        _lastOutcome = BiometricsOutcome.apiError(e.toString());
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _toast(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final txnReady = _faceMatchTxnId != null && _faceMatchTxnId!.isNotEmpty;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('How this demo maps to KYC', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        const Card(
          child: Padding(
            padding: EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('① Scan National ID (OCR) → Valify returns a transaction ID + ID photo.'),
                SizedBox(height: 6),
                Text('② Liveness (active) → proves you are live at the phone.'),
                SizedBox(height: 6),
                Text('③ Face match → SDK compares live face to the photo from step ①.'),
                SizedBox(height: 8),
                Text(
                  'You need the same person on the ID and in front of the selfie camera.',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Material(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Text(_statusLine),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _bffUrlController,
          decoration: InputDecoration(
            labelText: 'BFF base URL',
            suffixIcon: Icon(
              _bffOnline ? Icons.cloud_done : Icons.cloud_off,
              color: _bffOnline ? Colors.green : Colors.red,
            ),
          ),
        ),
        const SizedBox(height: 8),
        FilledButton.tonal(
          onPressed: _loading ? null : _refreshBff,
          child: const Text('Test BFF'),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _loading ? null : () => _pick(true),
                icon: const Icon(Icons.credit_card),
                label: Text(_front == null ? '① Front' : '① Front ✓'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _loading ? null : () => _pick(false),
                icon: const Icon(Icons.credit_card),
                label: Text(_back == null ? '② Back' : '② Back ✓'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        FilledButton.tonalIcon(
          onPressed: _loading ? null : _runOcrOnly,
          icon: const Icon(Icons.document_scanner),
          label: const Text('Step 1 — Run OCR (get transaction ID)'),
        ),
        const SizedBox(height: 8),
        TextField(
          controller: _manualTxnController,
          decoration: const InputDecoration(
            labelText: 'OCR transaction ID (from Step 1)',
            hintText: 'e.g. 894900',
          ),
        ),
        SwitchListTile(
          title: const Text('Same-session constraint'),
          subtitle: const Text(
            'Leave OFF for this BFF+OCR demo. Turn ON only if Valify requires it for your bundle.',
          ),
          value: _sameSession,
          onChanged: _loading ? null : (v) => setState(() => _sameSession = v),
        ),
        const SizedBox(height: 8),
        FilledButton.icon(
          onPressed: _loading || !txnReady ? null : _runFaceMatchLiveness,
          icon: const Icon(Icons.face),
          label: const Text('Step 2 — Liveness + face match'),
        ),
        const SizedBox(height: 24),
        Text('Last result', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (_lastOutcome != null)
          _OcrResultCard(outcome: _lastOutcome!, ocrTxn: _ocrSession?.transactionId)
        else
          const Text('Results and error codes appear here.'),
      ],
    );
  }
}

class _OcrResultCard extends StatelessWidget {
  const _OcrResultCard({required this.outcome, this.ocrTxn});

  final BiometricsOutcome outcome;
  final String? ocrTxn;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'State: ${outcome.state} (${outcome.source})',
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
            if (ocrTxn != null) Text('OCR transaction: $ocrTxn'),
            if (outcome.faceMatched != null)
              Text(
                'faceMatched: ${outcome.faceMatched}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  color: outcome.faceMatched == true ? Colors.green.shade700 : Colors.orange.shade800,
                ),
              ),
            if (outcome.code != null) Text('Code: ${outcome.code}'),
            if (outcome.message != null) Text('Message: ${outcome.message}'),
            if (hintForBiometricsCode(outcome.code) != null)
              Text(
                hintForBiometricsCode(outcome.code)!,
                style: TextStyle(color: Theme.of(context).colorScheme.primary),
              ),
            if (outcome.transactionId != null)
              Text('Biometrics transaction: ${outcome.transactionId}'),
            if (outcome.rawJson != null)
              SelectableText(
                outcome.rawJson!,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                maxLines: 16,
              ),
          ],
        ),
      ),
    );
  }
}
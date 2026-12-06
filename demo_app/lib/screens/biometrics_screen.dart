import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:vidvbiometrics_flutter_plugin/vidvbiometrics_flutter_plugin.dart';

import '../biometrics_response.dart';
import '../error_code_hints.dart';
import '../services/bff_client.dart';

class BiometricsScreen extends StatefulWidget {
  const BiometricsScreen({super.key, required this.initialBffUrl});

  final String initialBffUrl;

  @override
  State<BiometricsScreen> createState() => _BiometricsScreenState();
}

class _BiometricsScreenState extends State<BiometricsScreen> {
  late final TextEditingController _bffUrlController;
  late final TextEditingController _userRefController;

  bool _loading = false;
  bool _bffOnline = false;
  String _flow = 'activeLiveness';
  int _instructions = 3;
  int _secondsPerAction = 10;
  bool _collectUserInfo = false;
  String? _servicesBaseUrl;
  String? _bundleKey;
  BiometricsOutcome? _lastOutcome;

  @override
  void initState() {
    super.initState();
    _bffUrlController = TextEditingController(text: widget.initialBffUrl);
    _userRefController = TextEditingController(text: 'demo-user-001');
    _refreshBffStatus();
  }

  @override
  void dispose() {
    _bffUrlController.dispose();
    _userRefController.dispose();
    super.dispose();
  }

  BffClient get _bff => BffClient(_bffUrlController.text.trim());

  Future<void> _refreshBffStatus() async {
    setState(() => _loading = true);
    try {
      final online = await _bff.healthCheck();
      Map<String, dynamic>? config;
      if (online) {
        config = await _bff.fetchPublicConfig();
      }
      if (!mounted) return;
      setState(() {
        _bffOnline = online;
        _servicesBaseUrl = config?['services_base_url'] as String?;
        _bundleKey = config?['bundle_key'] as String?;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _bffOnline = false;
        _servicesBaseUrl = null;
        _bundleKey = null;
      });
      setState(() {
        _lastOutcome = BiometricsOutcome.apiError(e.toString());
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _runBiometrics() async {
    if (!_bffOnline) {
      _snack(
        'BFF unreachable. 1) Run backend\\start.ps1 on PC  '
        '2) Set URL to http://<PC-LAN-IP>:8000 (same Wi‑Fi as phone)  '
        '3) Tap Test BFF',
      );
      return;
    }
    if (_servicesBaseUrl == null || _bundleKey == null || _bundleKey!.isEmpty) {
      _snack('BFF config incomplete — check backend .env');
      return;
    }

    setState(() {
      _loading = true;
      _lastOutcome = null;
    });

    try {
      final accessToken = await _bff.fetchBiometricsAccessToken();
      final userRef = _userRefController.text.trim();

      final params = <String, dynamic>{
        'base_url': _servicesBaseUrl,
        'access_token': accessToken,
        'bundle_key': _bundleKey,
        'language': 'en',
        'flow': _flow,
        'liveness_number_of_instructions': _instructions,
        'liveness_time_per_action': _secondsPerAction,
        'collect_user_info': _collectUserInfo,
        'enable_voiceover': true,
        'show_error_message': true,
        'bright_ui': true,
        'primary_color': '#1A7F7A',
        if (userRef.isNotEmpty) 'user_reference_id': userRef,
        if (userRef.isNotEmpty)
          'headers': {'X-Valify-reference-userid': userRef},
      };

      final raw = await VidvbiometricsFlutterPlugin.startBiometrics(params);
      if (raw == null || raw.isEmpty) {
        setState(() {
          _lastOutcome = BiometricsOutcome.apiError('SDK returned empty response');
        });
        return;
      }
      final outcome = BiometricsOutcome.parse(raw);
      if (!mounted) return;
      setState(() => _lastOutcome = outcome);
      _snack('Finished: ${outcome.state}${outcome.code != null ? ' (${outcome.code})' : ''}');
    } on PlatformException catch (e) {
      setState(() {
        _lastOutcome =
            BiometricsOutcome.platformError(e.code, e.message);
      });
    } catch (e) {
      setState(() {
        _lastOutcome = BiometricsOutcome.apiError(e.toString());
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'VIDV Biometrics (staging)',
          style: Theme.of(context).textTheme.headlineSmall,
        ),
        const SizedBox(height: 4),
        Text(
          'Physical device required. Emulator camera is not supported.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _bffUrlController,
          decoration: InputDecoration(
            labelText: 'BFF base URL',
            hintText: 'http://192.168.1.x:8000',
            suffixIcon: Icon(
              _bffOnline ? Icons.cloud_done : Icons.cloud_off,
              color: _bffOnline ? Colors.green : Colors.red,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            FilledButton.tonal(
              onPressed: _loading ? null : _refreshBffStatus,
              child: const Text('Test BFF'),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _bundleKey != null && _bundleKey!.isNotEmpty
                    ? 'Bundle: ${_bundleKey!.substring(0, 8)}…'
                    : 'Bundle key not loaded',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _userRefController,
          decoration: const InputDecoration(
            labelText: 'User reference ID (optional)',
          ),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          initialValue: _flow,
          decoration: const InputDecoration(labelText: 'Liveness flow'),
          items: const [
            DropdownMenuItem(value: 'activeLiveness', child: Text('Active (recommended)')),
            DropdownMenuItem(value: 'passiveLiveness', child: Text('Passive only')),
          ],
          onChanged: _loading
              ? null
              : (v) => setState(() => _flow = v ?? 'activeLiveness'),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: _instructions,
                decoration: const InputDecoration(labelText: 'Head actions'),
                items: List.generate(
                  10,
                  (i) => DropdownMenuItem(value: i + 1, child: Text('${i + 1}')),
                ),
                onChanged: _loading || _flow == 'passiveLiveness'
                    ? null
                    : (v) => setState(() => _instructions = v ?? 3),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<int>(
                initialValue: _secondsPerAction,
                decoration: const InputDecoration(labelText: 'Sec / action'),
                items: const [5, 8, 10, 15, 20, 30]
                    .map((s) => DropdownMenuItem(value: s, child: Text('$s')))
                    .toList(),
                onChanged: _loading
                    ? null
                    : (v) => setState(() => _secondsPerAction = v ?? 10),
              ),
            ),
          ],
        ),
        SwitchListTile(
          title: const Text('Collect user info (location)'),
          subtitle: const Text('SDK requests location permission when enabled'),
          value: _collectUserInfo,
          onChanged: _loading ? null : (v) => setState(() => _collectUserInfo = v),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: _loading ? null : _runBiometrics,
          icon: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.face_retouching_natural),
          label: const Text('Start liveness check'),
        ),
        const SizedBox(height: 24),
        Text('Last result', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        if (_lastOutcome != null)
          _ResultCard(outcome: _lastOutcome!)
        else
          Text(
            'Errors and SDK codes appear here after Test BFF or Start liveness.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }
}

class _ResultCard extends StatelessWidget {
  const _ResultCard({required this.outcome});

  final BiometricsOutcome outcome;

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
            if (outcome.code != null) Text('Code: ${outcome.code}'),
            if (outcome.message != null) Text('Message: ${outcome.message}'),
            if (hintForBiometricsCode(outcome.code) != null)
              Padding(
                padding: const EdgeInsets.only(top: 4),
                child: Text(
                  hintForBiometricsCode(outcome.code)!,
                  style: TextStyle(color: Theme.of(context).colorScheme.primary),
                ),
              ),
            if (outcome.step != null) Text('Step: ${outcome.step}'),
            if (outcome.transactionId != null) Text('Transaction: ${outcome.transactionId}'),
            if (outcome.auditRequired || outcome.auditCaseCreated)
              Text(
                'Audit — required: ${outcome.auditRequired}, case: ${outcome.auditCaseCreated}',
              ),
            const SizedBox(height: 8),
            if (outcome.rawJson != null)
              SelectableText(
                outcome.rawJson!,
                style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                maxLines: 12,
              ),
          ],
        ),
      ),
    );
  }
}
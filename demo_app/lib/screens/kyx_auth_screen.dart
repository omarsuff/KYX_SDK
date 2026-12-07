import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:permission_handler/permission_handler.dart';

import '../services/bff_client.dart';
import '../services/vidv_auth_channel.dart';

class KyxAuthScreen extends StatefulWidget {
  const KyxAuthScreen({super.key, required this.initialBffUrl});

  final String initialBffUrl;

  @override
  State<KyxAuthScreen> createState() => _KyxAuthScreenState();
}

class _KyxAuthScreenState extends State<KyxAuthScreen> {
  late final TextEditingController _bffUrlController;
  late final TextEditingController _userRefController;

  bool _loading = false;
  bool _bffOnline = false;
  VidvAuthResult? _lastResult;
  String? _lastError;

  String _language = 'en';
  String _securityType = 'password';
  String _recoveryType = 'security_question';
  String _docType = 'egy_nid';

  @override
  void initState() {
    super.initState();
    _bffUrlController = TextEditingController(text: widget.initialBffUrl);
    _userRefController = TextEditingController(text: _newUserReferenceId());
    _refreshBffStatus();
  }

  String _newUserReferenceId() {
    final suffix = Random().nextInt(999999).toString().padLeft(6, '0');
    return 'kyx-user-$suffix';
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
      if (!mounted) return;
      setState(() => _bffOnline = online);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _ensureLocation() async {
    var status = await Permission.locationWhenInUse.status;
    if (!status.isGranted) {
      status = await Permission.locationWhenInUse.request();
    }
    if (!status.isGranted) {
      _snack('Location is required for VIDV Auth /auth/start (enable in Settings).');
      return false;
    }
    final serviceStatus = await Permission.location.serviceStatus;
    if (!serviceStatus.isEnabled) {
      _snack('Turn on device location (GPS) and try again.');
      return false;
    }
    return true;
  }

  Future<void> _startKyx() async {
    if (!Platform.isAndroid) {
      _snack('KYX Auth is wired on Android in this demo.');
      return;
    }
    if (!_bffOnline) {
      _snack('BFF offline — run backend/start.ps1 and set your PC LAN URL.');
      return;
    }
    final userRef = _userRefController.text.trim();
    if (userRef.isEmpty) {
      _snack('User reference ID is required (non-SSO Scenario A).');
      return;
    }
    if (!await _ensureLocation()) return;

    setState(() {
      _loading = true;
      _lastResult = null;
      _lastError = null;
    });

    try {
      final launch = await _bff.fetchAuthLaunchConfig(userReferenceId: userRef);

      final assertion = launch['client_assertion'] as String?;
      final diBase = launch['di_base_url'] as String?;
      final bundleKey = launch['bundle_key'] as String?;
      if (assertion == null || assertion.isEmpty || diBase == null || bundleKey == null) {
        throw Exception('BFF returned incomplete Auth launch config');
      }

      final outcome = await VidvAuthChannel.startPasswordFlow(
        VidvAuthPasswordLaunch(
          baseUrl: diBase,
          bundleKey: bundleKey,
          clientAssertion: assertion,
          userReferenceId: userRef,
          language: _language,
          securityType: _securityType,
          recoveryType: _recoveryType,
          docType: _docType,
        ),
      );

      if (!mounted) return;
      setState(() => _lastResult = outcome);

      switch (outcome.type) {
        case 'success':
          _snack('Signed in — registration or login completed.');
        case 'exit':
          _snack('User exited at: ${outcome.step ?? "unknown"}');
        case 'builderError':
        case 'serviceFailure':
          _showServiceMessage(outcome);
        default:
          _snack('Result: ${outcome.type}');
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      setState(() => _lastError = '${e.code}: ${e.message}');
      _snack(e.message ?? e.code);
    } catch (e) {
      if (!mounted) return;
      setState(() => _lastError = e.toString());
      _snack(e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _showServiceMessage(VidvAuthResult outcome) {
    final msg = outcome.message ?? '';
    if (outcome.code == 401 &&
        (msg.toLowerCase().contains('unknown client') || msg.contains('401'))) {
      _snack('DI rejected client (401). Check /api/auth/di-smoke on BFF.');
    } else if (outcome.code == 503 &&
        (msg.toLowerCase().contains('resolve') || msg.contains('identity_lookup'))) {
      _snack(
        'DI identity lookup failed (503). Try a new user reference ID; '
        'if it persists Valify must fix staging identity for password mode.',
      );
    } else {
      _snack('${outcome.type}: ${outcome.code} $msg');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('KYX — Auth SDK 4.1 (password)', style: Theme.of(context).textTheme.headlineSmall),
        const SizedBox(height: 8),
        Text(
          'Non-SSO Scenario A per Valify implementation guide: fresh client_assertion, '
          'user_reference_id, then server-driven login, registration, or KYC.',
          style: Theme.of(context).textTheme.bodyMedium,
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _bffUrlController,
          decoration: InputDecoration(
            labelText: 'BFF URL',
            suffixIcon: IconButton(
              icon: Icon(_bffOnline ? Icons.cloud_done : Icons.cloud_off),
              onPressed: _loading ? null : _refreshBffStatus,
              tooltip: 'Test BFF',
            ),
          ),
          keyboardType: TextInputType.url,
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _userRefController,
          decoration: InputDecoration(
            labelText: 'User reference ID (required)',
            suffixIcon: IconButton(
              icon: const Icon(Icons.refresh),
              tooltip: 'New ID for registration test',
              onPressed: _loading
                  ? null
                  : () => setState(() {
                      _userRefController.text = _newUserReferenceId();
                    }),
            ),
          ),
        ),
        const SizedBox(height: 16),
        _sectionTitle(context, 'Language'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'en', label: Text('EN')),
            ButtonSegment(value: 'ar', label: Text('AR')),
          ],
          selected: {_language},
          onSelectionChanged: _loading ? null : (s) => setState(() => _language = s.first),
        ),
        const SizedBox(height: 12),
        _sectionTitle(context, 'Credential UI'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'password', label: Text('Password')),
            ButtonSegment(value: 'passcode', label: Text('Passcode')),
          ],
          selected: {_securityType},
          onSelectionChanged: _loading ? null : (s) => setState(() => _securityType = s.first),
        ),
        const SizedBox(height: 12),
        _sectionTitle(context, 'Forgot-password recovery'),
        SegmentedButton<String>(
          segments: const [
            ButtonSegment(value: 'security_question', label: Text('Security Q')),
            ButtonSegment(value: 'national_id', label: Text('NID')),
          ],
          selected: {_recoveryType},
          onSelectionChanged: _loading ? null : (s) => setState(() => _recoveryType = s.first),
        ),
        const SizedBox(height: 12),
        _sectionTitle(context, 'KYC document type'),
        DropdownMenu<String>(
          initialSelection: _docType,
          enabled: !_loading,
          dropdownMenuEntries: const [
            DropdownMenuEntry(value: 'egy_nid', label: 'Egypt NID'),
            DropdownMenuEntry(value: 'passport', label: 'Passport'),
            DropdownMenuEntry(value: 'epassport', label: 'ePassport'),
            DropdownMenuEntry(value: 'dza_nid', label: 'Algeria NID'),
            DropdownMenuEntry(value: 'tun_nid', label: 'Tunisia NID'),
          ],
          onSelected: (v) {
            if (v != null) setState(() => _docType = v);
          },
        ),
        const SizedBox(height: 20),
        FilledButton.icon(
          onPressed: _loading ? null : _startKyx,
          icon: _loading
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.verified_user_outlined),
          label: Text(_loading ? 'Running…' : 'Start password KYX flow'),
        ),
        if (_lastError != null) ...[
          const SizedBox(height: 16),
          Text('Error', style: Theme.of(context).textTheme.titleMedium),
          SelectableText(_lastError!),
        ],
        if (_lastResult != null) ...[
          const SizedBox(height: 16),
          Text('Last result', style: Theme.of(context).textTheme.titleMedium),
          SelectableText(_formatResult(_lastResult!)),
        ],
      ],
    );
  }

  Widget _sectionTitle(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(text, style: Theme.of(context).textTheme.titleSmall),
    );
  }

  String _formatResult(VidvAuthResult r) {
    final buf = StringBuffer()
      ..writeln('type: ${r.type}')
      ..writeln('code: ${r.code}')
      ..writeln('message: ${r.message}')
      ..writeln('step: ${r.step}');
    final data = r.data;
    if (data != null) {
      buf.writeln('data:');
      for (final e in data.entries) {
        final v = e.value;
        if (e.key.toLowerCase().contains('token') && v is String && v.length > 24) {
          buf.writeln('  ${e.key}: ${v.substring(0, 12)}…');
        } else {
          buf.writeln('  ${e.key}: $v');
        }
      }
    }
    return buf.toString();
  }
}
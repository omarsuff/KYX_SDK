import 'dart:convert';

import 'package:http/http.dart' as http;

class OcrSessionResult {
  OcrSessionResult({
    required this.accessToken,
    required this.transactionId,
    this.fullName,
    this.frontNid,
    this.trialsRemaining,
  });

  final String accessToken;
  final String transactionId;
  final String? fullName;
  final String? frontNid;
  final int? trialsRemaining;

  factory OcrSessionResult.fromJson(Map<String, dynamic> json) {
    final preview = json['ocr_preview'] as Map<String, dynamic>?;
    return OcrSessionResult(
      accessToken: json['access_token'] as String,
      transactionId: json['transaction_id'].toString(),
      fullName: preview?['full_name'] as String?,
      frontNid: preview?['front_nid'] as String?,
      trialsRemaining: json['trials_remaining'] as int?,
    );
  }
}

class BffClient {
  BffClient(this.baseUrl);

  final String baseUrl;

  Uri _uri(String path) => Uri.parse('${baseUrl.replaceAll(RegExp(r'/+$'), '')}$path');

  Future<bool> healthCheck() async {
    try {
      final resp = await http.get(_uri('/health')).timeout(const Duration(seconds: 5));
      return resp.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  Future<Map<String, dynamic>> fetchPublicConfig() async {
    final resp = await http.get(_uri('/config/public'));
    if (resp.statusCode != 200) {
      throw Exception('Config failed: ${resp.statusCode} ${resp.body}');
    }
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  Future<String> fetchBiometricsAccessToken() async {
    final resp = await http.post(_uri('/api/biometrics/access-token'));
    if (resp.statusCode != 200) {
      throw Exception('Token failed: ${resp.statusCode} ${resp.body}');
    }
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    final token = body['access_token'];
    if (token is! String || token.isEmpty) {
      throw Exception('No access_token in response');
    }
    return token;
  }

  Future<Map<String, dynamic>> fetchAuthLaunchConfig({String? userReferenceId}) async {
    final resp = await http.post(
      _uri('/api/auth/client-assertion'),
      headers: {'Content-Type': 'application/json'},
      body: userReferenceId != null && userReferenceId.isNotEmpty
          ? jsonEncode({'user_reference_id': userReferenceId})
          : '{}',
    );
    if (resp.statusCode != 200) {
      throw Exception('Auth config failed: ${resp.statusCode} ${resp.body}');
    }
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  Future<OcrSessionResult> runEgyNidOcr({
    required String frontImgBase64,
    required String backImgBase64,
    String lang = 'en',
  }) async {
    final resp = await http.post(
      _uri('/api/ocr/egy-nid'),
      headers: {'Content-Type': 'application/json'},
      body: jsonEncode({
        'front_img': frontImgBase64,
        'back_img': backImgBase64,
        'lang': lang,
        'verify_document': false,
      }),
    );
    if (resp.statusCode != 200) {
      throw Exception('OCR failed: ${resp.statusCode} ${resp.body}');
    }
    return OcrSessionResult.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }
}
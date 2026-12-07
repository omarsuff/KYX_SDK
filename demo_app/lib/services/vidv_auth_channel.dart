import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

class VidvAuthResult {
  VidvAuthResult({
    required this.type,
    this.code,
    this.message,
    this.step,
    this.data,
  });

  final String type;
  final int? code;
  final String? message;
  final String? step;
  final Map<String, dynamic>? data;

  bool get isSuccess => type == 'success';

  factory VidvAuthResult.fromJson(Map<String, dynamic> json) {
    return VidvAuthResult(
      type: json['type'] as String? ?? 'unknown',
      code: json['code'] as int?,
      message: json['message'] as String?,
      step: json['step'] as String?,
      data: json['data'] as Map<String, dynamic>?,
    );
  }
}

/// Non-SSO (Scenario A) options matching [VIDV Auth implementation guide](https://valify.gitbook.io/auth-sdk/android-sdk/implementation-guide).
class VidvAuthPasswordLaunch {
  const VidvAuthPasswordLaunch({
    required this.baseUrl,
    required this.bundleKey,
    required this.clientAssertion,
    required this.userReferenceId,
    this.language = 'en',
    this.securityType = 'password',
    this.recoveryType = 'security_question',
    this.docType = 'egy_nid',
    this.primaryColor = '#1A7F7A',
    this.traceId,
  });

  final String baseUrl;
  final String bundleKey;
  final String clientAssertion;
  final String userReferenceId;
  final String language;
  final String securityType;
  final String recoveryType;
  final String docType;
  final String primaryColor;
  final String? traceId;
}

class VidvAuthChannel {
  static const _channel = MethodChannel('com.valify.demo/vidv_auth');

  static bool get isSupported => Platform.isAndroid;

  static Future<VidvAuthResult> startPasswordFlow(VidvAuthPasswordLaunch launch) async {
    if (!isSupported) {
      throw UnsupportedError('VIDV Auth is integrated on Android only in this demo.');
    }
    if (launch.userReferenceId.trim().isEmpty) {
      throw ArgumentError('user_reference_id is required for non-SSO Auth');
    }

    final raw = await _channel.invokeMethod<String>('startAuth', {
      'base_url': launch.baseUrl,
      'bundle_key': launch.bundleKey,
      'client_assertion': launch.clientAssertion,
      'language': launch.language,
      'user_reference_id': launch.userReferenceId.trim(),
      'security_type': launch.securityType,
      'recovery_type': launch.recoveryType,
      'doc_type': launch.docType,
      'primary_color': launch.primaryColor,
      if (launch.traceId != null && launch.traceId!.isNotEmpty) 'trace_id': launch.traceId,
    });

    if (raw == null || raw.isEmpty) {
      throw Exception('Empty response from VIDV Auth');
    }

    return VidvAuthResult.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }
}
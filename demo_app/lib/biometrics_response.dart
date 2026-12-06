import 'dart:convert';

class BiometricsOutcome {
  BiometricsOutcome({
    required this.state,
    this.code,
    this.message,
    this.step,
    this.transactionId,
    this.auditRequired = false,
    this.auditCaseCreated = false,
    this.faceMatched,
    this.source = 'sdk',
    this.rawJson,
  });

  final String state;
  final int? code;
  final String? message;
  final String? step;
  final String? transactionId;
  final bool auditRequired;
  final bool auditCaseCreated;
  final bool? faceMatched;
  final String source;
  final String? rawJson;

  static BiometricsOutcome parse(String raw) {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      return BiometricsOutcome(state: 'UNKNOWN', rawJson: raw);
    }

    final pairs = _pairs(decoded);
    final state = (pairs['state'] ?? 'UNKNOWN').toString().toUpperCase();
    final code = _asInt(pairs['errorCode'] ?? pairs['code']);
    final message =
        pairs['errorMessage']?.toString() ?? pairs['message']?.toString();
    final step = pairs['step']?.toString();

    final bio = pairs['biometricsResult'];
    final data = bio is Map<String, dynamic>
        ? bio
        : bio is Map
            ? Map<String, dynamic>.from(bio)
            : pairs['data'] is Map
                ? Map<String, dynamic>.from(pairs['data'] as Map)
                : null;

    var transactionId = data?['transactionId']?.toString() ??
        data?['transaction_id']?.toString();
    var auditRequired =
        data?['auditRequired'] == true || data?['audit_required'] == true;
    var auditCaseCreated = data?['auditCaseCreated'] == true ||
        data?['audit_case_created'] == true;
    final faceMatched = data?['faceMatched'] as bool?;

    return BiometricsOutcome(
      state: state,
      code: code,
      message: message,
      step: step,
      transactionId: transactionId,
      auditRequired: auditRequired,
      auditCaseCreated: auditCaseCreated,
      faceMatched: faceMatched,
      rawJson: const JsonEncoder.withIndent('  ').convert(decoded),
    );
  }

  static BiometricsOutcome apiError(String message, {int? code}) {
    return BiometricsOutcome(
      state: 'ERROR',
      code: code,
      message: message,
      source: 'bff',
    );
  }

  static BiometricsOutcome platformError(String code, String? message) {
    return BiometricsOutcome(
      state: 'ERROR',
      code: int.tryParse(code),
      message: message ?? code,
      source: 'platform',
    );
  }

  static Map<String, dynamic> _pairs(Map decoded) {
    final root = Map<String, dynamic>.from(decoded);
    if (root['nameValuePairs'] is Map) {
      return Map<String, dynamic>.from(root['nameValuePairs'] as Map);
    }
    final result = root['result'];
    if (result is Map) {
      return Map<String, dynamic>.from(result);
    }
    return root;
  }

  static int? _asInt(dynamic value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }
}
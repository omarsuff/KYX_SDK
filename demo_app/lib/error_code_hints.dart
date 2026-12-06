/// Short client-demo explanations for VIDV Biometrics SDK codes (70xx–71xx).
String? hintForBiometricsCode(int? code) {
  if (code == null) return null;
  return switch (code) {
    7001 => 'No network connectivity.',
    7003 => 'Rooted device blocked by policy.',
    7005 => 'Access token expired or invalid — fetch a new token from BFF.',
    7011 => 'Camera permission denied.',
    7012 => 'Location permission denied (collect user info enabled).',
    7031 => 'Missing or blank baseUrl, accessToken, or bundleKey.',
    7038 => 'Conflicting face-match configuration.',
    7103 => 'No face detected (or audit timeout without auditing).',
    7105 => 'Live face did not match reference.',
    7106 => 'Liveness failed — not considered live.',
    7107 => 'Not live and face did not match.',
    _ => code >= 7000 && code < 7200
        ? 'SDK/runtime error — see Valify biometrics SDK response docs.'
        : null,
  };
}
/// Accepts only the exact six-digit POS authorization payload.
/// Whitespace around a QR payload is harmless; prefixed or decorated payloads
/// are rejected so a random QR cannot be mistaken for wallet authorization.
String? posAuthCodeFromQr(String? rawValue) {
  final value = rawValue?.trim() ?? '';
  return RegExp(r'^\d{6}$').hasMatch(value) ? value : null;
}

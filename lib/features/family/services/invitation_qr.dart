import 'invitation_code.dart';

/// The text inside an invitation's QR code.
///
/// A private format, not a web address: another scanner app shows harmless
/// text instead of opening a page, and the code never reaches a URL or a
/// browser history. Scanning only fills in the code; the person still reviews
/// who invited them and accepts, exactly as after typing it.
class InvitationQr {
  const InvitationQr._();

  static const String prefix = 'guardian-invite:v1:';

  /// [code] in any typed form. Throws [ArgumentError] when it isn't a code.
  static String encode(String code) {
    final String? canonical = InvitationCode.normalize(code);
    if (canonical == null) throw ArgumentError('Not an invitation code.');
    return '$prefix$canonical';
  }

  /// The canonical code in a scanned [text], or null for anything that isn't
  /// a Guardian invitation (a web link, a Wi-Fi code, a bare code).
  static String? decode(String text) {
    final String trimmed = text.trim();
    if (!trimmed.startsWith(prefix)) return null;
    return InvitationCode.normalize(trimmed.substring(prefix.length));
  }
}

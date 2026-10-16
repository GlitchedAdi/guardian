import 'dart:convert';
import 'dart:math';

import 'package:crypto/crypto.dart';

/// Family invitation codes.
///
/// A code is 20 characters of Crockford base-32 (no I, L, O or U), about 100
/// bits from a cryptographically secure generator, so it can't be guessed or
/// enumerated. It is never stored: Firestore only holds `sha256(code)` as the
/// invitation's document id, which only a holder of the code can compute.
class InvitationCode {
  const InvitationCode._();

  /// Crockford base-32: digits and letters without I, L, O and U.
  static const String alphabet = '0123456789ABCDEFGHJKMNPQRSTVWXYZ';

  /// 20 × 5 bits = 100 bits of entropy.
  static const int length = 20;

  /// How long a code can be redeemed (enforced by the Firestore rules from
  /// the server's createdAt).
  static const Duration validity = Duration(days: 7);

  /// A new random code (unformatted).
  static String generate([Random? random]) {
    final Random source = random ?? Random.secure();
    return String.fromCharCodes(
      List<int>.generate(length, (_) => alphabet.codeUnitAt(source.nextInt(alphabet.length))),
    );
  }

  /// The canonical form of what a person typed, or null when it can't be a
  /// code. Case, spaces and dashes don't matter; the commonly confused
  /// letters O, I and L read as 0, 1 and 1 (Crockford's rule).
  static String? normalize(String input) {
    final StringBuffer out = StringBuffer();
    for (final int rune in input.toUpperCase().runes) {
      final String c = String.fromCharCode(rune);
      if (c == ' ' || c == '-' || c == ' ') continue;
      final String mapped = switch (c) { 'O' => '0', 'I' || 'L' => '1', _ => c };
      if (!alphabet.contains(mapped)) return null;
      out.write(mapped);
    }
    final String code = out.toString();
    return code.length == length ? code : null;
  }

  /// Groups of four for reading aloud and typing: ABCD-EFGH-…
  static String format(String code) {
    final List<String> groups = <String>[];
    for (int i = 0; i < code.length; i += 4) {
      groups.add(code.substring(i, min(i + 4, code.length)));
    }
    return groups.join('-');
  }

  /// The invitation's Firestore id: the SHA-256 hex digest of the canonical
  /// code. Only this is stored; the code itself never is.
  static String idFor(String normalizedCode) =>
      sha256.convert(utf8.encode(normalizedCode)).toString();

  /// For screen readers: characters spoken one by one, a pause per group.
  static String spokenForm(String code) =>
      format(code).split('-').map((String g) => g.split('').join(' ')).join(', ');
}

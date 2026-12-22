import 'package:flutter_test/flutter_test.dart';

import 'package:guardian/features/family/services/invitation_code.dart';

void main() {
  group('InvitationCode', () {
    test('generates 20 characters of Crockford base-32 (about 100 bits)', () {
      expect(InvitationCode.alphabet.length, 32);
      expect(InvitationCode.length, 20); // 20 × log2(32) = 100 bits
      for (int i = 0; i < 200; i++) {
        final String code = InvitationCode.generate();
        expect(code.length, 20);
        expect(code.split('').every(InvitationCode.alphabet.contains), isTrue, reason: code);
        for (final String ambiguous in <String>['I', 'L', 'O', 'U']) {
          expect(code.contains(ambiguous), isFalse);
        }
      }
    });

    test('codes do not repeat (secure random source)', () {
      final Set<String> codes = <String>{
        for (int i = 0; i < 5000; i++) InvitationCode.generate(),
      };
      expect(codes, hasLength(5000));
    });

    test('normalize: case, spaces and dashes don\'t matter; O/I/L read as 0/1/1', () {
      const String code = 'K7Q2M9XW4DPV8RTZ3HNB';
      expect(InvitationCode.normalize('k7q2-m9xw-4dpv-8rtz-3hnb'), code);
      expect(InvitationCode.normalize(' K7Q2 M9XW 4DPV 8RTZ 3HNB '), code);
      expect(InvitationCode.normalize('O1IL-0000-0000-0000-0000'), '0111000000000000' '0000');
    });

    test('normalize rejects anything that can\'t be a code', () {
      expect(InvitationCode.normalize(''), isNull);
      expect(InvitationCode.normalize('K7Q2-M9XW'), isNull); // too short
      expect(InvitationCode.normalize('K7Q2M9XW4DPV8RTZ3HNBX'), isNull); // too long
      expect(InvitationCode.normalize('K7Q2M9XW4DPV8RTZ3HNU'), isNull); // U is not used
      expect(InvitationCode.normalize('K7Q2M9XW4DPV8RTZ3HN*'), isNull);
    });

    test('format groups of four for reading and typing', () {
      expect(InvitationCode.format('K7Q2M9XW4DPV8RTZ3HNB'), 'K7Q2-M9XW-4DPV-8RTZ-3HNB');
    });

    test('the stored id is the SHA-256 of the canonical code, never the code', () {
      const String code = 'K7Q2M9XW4DPV8RTZ3HNB';
      final String id = InvitationCode.idFor(code);
      // Independently computed (Python hashlib).
      expect(id, '589448508419d6b2519fe4fdf1778377be7639fe15b2cc8c7e5eb56f17f63aff');
      expect(id, matches(RegExp(r'^[0-9a-f]{64}$')));
      expect(id.contains(code), isFalse);
      // Every way of typing the same code reaches the same invitation.
      expect(InvitationCode.idFor(InvitationCode.normalize('k7q2-m9xw-4dpv-8rtz-3hnb')!), id);
    });

    test('spoken form reads characters one by one, pausing per group', () {
      expect(InvitationCode.spokenForm('K7Q2M9XW4DPV8RTZ3HNB'),
          'K 7 Q 2, M 9 X W, 4 D P V, 8 R T Z, 3 H N B');
    });

    test('validity is 7 days (enforced by the rules from server time)', () {
      expect(InvitationCode.validity, const Duration(days: 7));
    });
  });
}

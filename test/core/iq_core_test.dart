import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:shlonkum_chat_iq/src/core/iq_core.dart';

void main() {
  mediaSecurityTests();
  group('search normalization', () {
    test('matches Arabic variants and Arabic-Indic digits', () {
      expect(iqMatchesSearch('أحمد 123456789', 'احمد ١٢٣'), isTrue);
      expect(iqMatchesSearch('فاطمة', 'فاطمه'), isTrue);
      expect(iqMatchesSearch('بغداد', 'بصرة'), isFalse);
    });

    test('cleans control and bidi characters', () {
      expect(iqCleanDisplayText('  علي\u202E  محمد  '), 'علي محمد');
    });
  });

  group('validation', () {
    test('personal number is exactly nine digits', () {
      expect(iqIsPersonalNumber('123456789'), isTrue);
      expect(iqIsPersonalNumber('12345678'), isFalse);
      expect(iqIsPersonalNumber('12345678a'), isFalse);
    });

    test('password policy keeps current composition rules', () {
      expect(iqIsStrongPassword('Abcdef1!'), isTrue);
      expect(iqIsStrongPassword('abcdef1!'), isFalse);
      expect(iqIsStrongPassword('Ab1!'), isFalse);
    });

    test('secure id has 128-bit base64url shape', () {
      final id = iqSecureId(Random(7));
      expect(id.length, 22);
      expect(RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(id), isTrue);
    });
  });

  group('session renewal classification', () {
    test('recognizes valid, invalid and unknown results', () {
      expect(iqClassifyRenewResult(true), IqSessionCheck.valid);
      expect(iqClassifyRenewResult({'ok': true}), IqSessionCheck.valid);
      expect(iqClassifyRenewResult(false), IqSessionCheck.invalid);
      expect(iqClassifyRenewResult(null), IqSessionCheck.invalid);
      expect(iqClassifyRenewResult({'ok': false}), IqSessionCheck.invalid);
      expect(iqClassifyRenewResult({'unexpected': 1}), IqSessionCheck.unknown);
    });

    test('explicit session errors are distinguished from network errors', () {
      expect(iqIsExplicitSessionError('invalid_session', null), isTrue);
      expect(iqIsExplicitSessionError('network_error', 503), isFalse);
      expect(iqIsExplicitSessionError('anything', 401), isTrue);
    });
  });

  group('snakes transition', () {
    test('ladder, snake, overshoot and exact win', () {
      expect(iqSnakesTransition(1, 3).to, 25);
      expect(iqSnakesTransition(1, 3).event, 'ladder');
      expect(iqSnakesTransition(96, 3).to, 41);
      expect(iqSnakesTransition(96, 3).event, 'snake');
      expect(iqSnakesTransition(95, 6).to, 95);
      expect(iqSnakesTransition(95, 6).event, 'overshoot');
      expect(iqSnakesTransition(94, 6).to, 100);
      expect(iqSnakesTransition(94, 6).event, 'win');
    });

    test('all board transitions stay in range', () {
      for (var from = 1; from < 100; from++) {
        for (var dice = 1; dice <= 6; dice++) {
          final t = iqSnakesTransition(from, dice);
          expect(t.to, inInclusiveRange(1, 100));
          expect(t.landed, inInclusiveRange(1, 100));
        }
      }
    });
  });

  test('Baghdad day rolls over at UTC+3', () {
    expect(iqBaghdadDay(DateTime.utc(2026, 12, 16, 20, 59)), '2026-12-16');
    expect(iqBaghdadDay(DateTime.utc(2026, 12, 16, 21, 0)), '2026-12-17');
  });
}

void mediaSecurityTests() {
  group('private media paths', () {
    const owner = '072012345678';
    const objectName = 'abcdefghijklmnopqrstuv.jpg';

    test('accepts only owner-bound private chat/profile paths', () {
      expect(
        iqIsChatMediaPathFor('iq-media/$owner/$objectName', owner),
        isTrue,
      );
      expect(
        iqIsProfileMediaPathFor('iq-profiles/$owner/$objectName', owner),
        isTrue,
      );
      expect(
        iqIsChatMediaPathFor('iq-media/$owner/$objectName', '072087654321'),
        isFalse,
      );
      expect(
        iqIsProfileMediaPathFor('iq-media/$owner/$objectName', owner),
        isFalse,
      );
    });

    test('rejects legacy/public/ambiguous paths', () {
      for (final path in [
        objectName,
        'iq-images/$objectName',
        'iq-files/$owner/$objectName',
        'iq-media/$objectName',
        'iq-media/$owner/../$objectName',
        'iq-media/$owner/short.jpg',
        'https://example.invalid/iq-media/$owner/$objectName',
      ]) {
        expect(iqParsePrivateStoragePath(path), isNull, reason: path);
      }
    });

    test('signed URL TTL stays short', () {
      expect(iqSignedUrlTtlSeconds, inInclusiveRange(300, 900));
    });
  });

  group('account scope isolation', () {
    test('pending work cannot cross logout or account switch', () {
      const before = IqAccountScope(
        personalNumber: '072012345678',
        generation: 4,
      );
      expect(before.matches('072012345678', 4), isTrue);
      expect(before.matches('072087654321', 5), isFalse);
      expect(before.matches('072012345678', 5), isFalse);
      expect(before.matches('', 6), isFalse);
    });

    test('signed-url cache keys are account and generation scoped', () {
      const a = IqAccountScope(personalNumber: '072012345678', generation: 1);
      const b = IqAccountScope(personalNumber: '072087654321', generation: 2);
      const path = 'iq-media/072012345678/abcdefghijklmnopqrstuv.jpg';
      expect(a.cacheKey(path), isNot(b.cacheKey(path)));
    });
  });
}

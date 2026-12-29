// اختبارات وحدة E2EE للوسائط — المرحلة 1 (تعمل محلياً وبـCI).
// تستخدم chunkSize: 64 لتغطية تعدّد الأجزاء بسرعة.
//
// تشغيل محلي: flutter test test/iq_e2ee_test.dart

import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shlonkum_chat_iq/crypto/iq_e2ee.dart';

Stream<List<int>> _streamOf(List<int> bytes, int piece) async* {
  for (var i = 0; i < bytes.length; i += piece) {
    final end = (i + piece) > bytes.length ? bytes.length : (i + piece);
    yield bytes.sublist(i, end);
    // إفساح المجال لميكروفيرتيلات Dart — يحاكي قراءة ملف حقيقي من القرص.
    await Future<void>.delayed(Duration.zero);
  }
}

Future<Uint8List> _collect(Stream<Uint8List> s) async {
  final out = BytesBuilder(copy: false);
  await for (final c in s) {
    out.add(c);
  }
  return out.toBytes();
}

void main() {
  final e2ee = IqE2ee();

  group('مفاتيح الأجهزة', () {
    test('توليد مفاتيح جديدة: 32 بايت لكل من العام والخاص', () async {
      final k = await e2ee.newDeviceKeys();
      expect(k.publicKey.length, 32);
      expect(k.privateKey.length, 32);
    });

    test('إعادة بناء المفاتيح من الخاص يعطي نفس العام', () async {
      final k = await e2ee.newDeviceKeys();
      final k2 = await e2ee.deviceKeysFromPrivate(k.privateKey);
      expect(k2.publicKey, k.publicKey);
    });

    test('البصمة صيغة hex مجمّعة كل 4', () async {
      final k = await e2ee.newDeviceKeys();
      final fp = await e2ee.fingerprint(k.publicKey);
      expect(fp, matches(RegExp(r'^([0-9A-F]{4} ){3}[0-9A-F]{4}$')));
    });
  });

  group('تشفير/فك ملف — مستقبِل واحد', () {
    test('دورة كاملة 1:1 مع تعدّد أجزاء (chunkSize=64)', () async {
      final sender = await e2ee.newDeviceKeys();
      final rec = await e2ee.newDeviceKeys();

      // بيانات أكبر من جزء واحد: 200 بايت مع chunkSize=64 -> 4 أجزاء.
      final plain = Uint8List.fromList(
        List.generate(200, (i) => i % 251),
      );

      final blob = await e2ee.encryptFile(
        source: _streamOf(plain, 30),
        fileName: 'photo.jpg',
        mimeType: 'image/jpeg',
        senderPrivateKey: sender.privateKey,
        senderPublicKey: sender.publicKey,
        recipientPublicKeys: [rec.publicKey],
        chunkSize: 64,
      );

      expect(blob.length, greaterThan(plain.length));
      // الماجيك IQE1 في البداية.
      expect(blob[0], 0x49);
      expect(blob[1], 0x51);
      expect(blob[2], 0x45);
      expect(blob[3], 0x31);

      final res = await e2ee.decryptFile(
        blob: blob,
        myPublicKey: rec.publicKey,
        myPrivateKey: rec.privateKey,
      );

      expect(res.manifest.fileName, 'photo.jpg');
      expect(res.manifest.mimeType, 'image/jpeg');
      expect(res.manifest.fileSize, 200);
      expect(res.manifest.chunkHashes.length, 4);

      final out = await _collect(res.plaintextChunks);
      expect(out, plain);
    });
  });

  group('متعدد المستقبِلين', () {
    test('جهازان يفكّان نفس الملف', () async {
      final sender = await e2ee.newDeviceKeys();
      final a = await e2ee.newDeviceKeys();
      final b = await e2ee.newDeviceKeys();

      final plain = Uint8List.fromList(
        List.generate(100, (i) => (i * 7) % 256),
      );

      final blob = await e2ee.encryptFile(
        source: _streamOf(plain, 25),
        fileName: 'clip.mp4',
        mimeType: 'video/mp4',
        senderPrivateKey: sender.privateKey,
        senderPublicKey: sender.publicKey,
        recipientPublicKeys: [a.publicKey, b.publicKey],
        chunkSize: 64,
      );

      final resA = await e2ee.decryptFile(
        blob: blob,
        myPublicKey: a.publicKey,
        myPrivateKey: a.privateKey,
      );
      expect(await _collect(resA.plaintextChunks), plain);

      final resB = await e2ee.decryptFile(
        blob: blob,
        myPublicKey: b.publicKey,
        myPrivateKey: b.privateKey,
      );
      expect(await _collect(resB.plaintextChunks), plain);
    });

    test('جهاز ثالث ليس مستقبِلاً — يُرفض بـnot_recipient', () async {
      final sender = await e2ee.newDeviceKeys();
      final rec = await e2ee.newDeviceKeys();
      final stranger = await e2ee.newDeviceKeys();

      final plain = Uint8List.fromList(List.generate(80, (i) => i));

      final blob = await e2ee.encryptFile(
        source: _streamOf(plain, 80),
        fileName: 'secret.dat',
        mimeType: 'application/octet-stream',
        senderPrivateKey: sender.privateKey,
        senderPublicKey: sender.publicKey,
        recipientPublicKeys: [rec.publicKey],
        chunkSize: 64,
      );

      await expectLater(
        e2ee.decryptFile(
          blob: blob,
          myPublicKey: stranger.publicKey,
          myPrivateKey: stranger.privateKey,
        ),
        throwsA(
          isA<IqE2eeException>().having(
            (e) => e.code,
            'code',
            'not_recipient',
          ),
        ),
      );
    });
  });

  group('كشف العبث', () {
    test('تعديل بايت في جزء مشفر — يرمي خطأ', () async {
      final sender = await e2ee.newDeviceKeys();
      final rec = await e2ee.newDeviceKeys();

      final plain = Uint8List.fromList(List.generate(150, (i) => i % 200));

      final blob = await e2ee.encryptFile(
        source: _streamOf(plain, 50),
        fileName: 'tamper.bin',
        mimeType: 'application/octet-stream',
        senderPrivateKey: sender.privateKey,
        senderPublicKey: sender.publicKey,
        recipientPublicKeys: [rec.publicKey],
        chunkSize: 64,
      );

      final evil = Uint8List.fromList(blob);
      evil[evil.length - 10] ^= 0xFF; // قلب بايت داخل آخر جزء

      await expectLater(
        e2ee.decryptFile(
          blob: evil,
          myPublicKey: rec.publicKey,
          myPrivateKey: rec.privateKey,
        ),
        throwsA(isA<IqE2eeException>()),
      );
    });

    test('إلحاق بيانات بعد آخر جزء — يُرفض بـtrailing_data', () async {
      final sender = await e2ee.newDeviceKeys();
      final rec = await e2ee.newDeviceKeys();

      final plain = Uint8List.fromList(List.generate(70, (i) => i));

      final blob = await e2ee.encryptFile(
        source: _streamOf(plain, 70),
        fileName: 'tr.bin',
        mimeType: 'application/octet-stream',
        senderPrivateKey: sender.privateKey,
        senderPublicKey: sender.publicKey,
        recipientPublicKeys: [rec.publicKey],
        chunkSize: 64,
      );

      final padded = Uint8List.fromList([...blob, 0x00, 0x01, 0x02]);

      await expectLater(
        e2ee.decryptFile(
          blob: padded,
          myPublicKey: rec.publicKey,
          myPrivateKey: rec.privateKey,
        ),
        throwsA(
          isA<IqE2eeException>().having(
            (e) => e.code,
            'code',
            'trailing_data',
          ),
        ),
      );
    });
  });

  group('المدخلات غير الصالحة', () {
    test('chunkSize أصغر من 64 — يُرفض', () async {
      final sender = await e2ee.newDeviceKeys();
      final rec = await e2ee.newDeviceKeys();

      await expectLater(
        e2ee.encryptFile(
          source: _streamOf(const [1, 2, 3], 3),
          fileName: 'x',
          mimeType: 'application/octet-stream',
          senderPrivateKey: sender.privateKey,
          senderPublicKey: sender.publicKey,
          recipientPublicKeys: [rec.publicKey],
          chunkSize: 63,
        ),
        throwsA(isA<IqE2eeException>()),
      );
    });

    test('بدون مستقبِلين — يُرفض بـno_recipients', () async {
      final sender = await e2ee.newDeviceKeys();

      await expectLater(
        e2ee.encryptFile(
          source: _streamOf(const [1], 1),
          fileName: 'x',
          mimeType: 'application/octet-stream',
          senderPrivateKey: sender.privateKey,
          senderPublicKey: sender.publicKey,
          recipientPublicKeys: const [],
          chunkSize: 64,
        ),
        throwsA(
          isA<IqE2eeException>().having(
            (e) => e.code,
            'code',
            'no_recipients',
          ),
        ),
      );
    });
  });
}

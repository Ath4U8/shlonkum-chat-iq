// ============================================================================
// شلونكم چات IQ — وحدة التشفير تام الفعالية للوسائط (مرحلة 1)
// معزولة تماماً: لا تربط بمسارات الرفع/العرض بعد — الربط بعد اكتمال عمل
// إصلاح المكالمات/الرسائل وبعد موافقة أثير ومراجعة كنوش.
//
// البناء التشفيري (انظر docs/e2ee_media_design.md):
//   - مفتاح ملف عشوائي DEK (32B) لكل ملف
//   - تشفير الملف على أجزاء (chunks) بـ AES-256-GCM، nonce لكل جزء
//     مشتق من nonce رئيسي + رقم الجزء (HMAC-SHA256)، وكل جزء موثق
//     بـ AAD يحوي رقم الجزء وعدد الأجزاء (منع إعادة الترتيب/الحذف/الاقتطاع)
//   - manifest (الاسم/النوع/الحجم/المصغرة/هاشات الأجزاء) مشفر بنفس DEK
//     — الخادم لا يرى أي بيانات وصفية
//   - DEK يُغلَّف لكل جهاز مستقبِل: X25519(senderPriv, recipientPub)
//     ثم HKDF-SHA256 (salt = senderPub||recipientPub) ثم AES-GCM
//   - المفتاح الخاص لا يخرج من الجهاز إطلاقاً
//
// صيغة الملف المشفر:
//   [0..3]  magic 'IQE1'
//   [4]     version = 1
//   [5..20] masterNonce (16B)
//   [21..52] senderPublicKey (32B)
//   [53..54] recipientCount (u16 LE)
//   لكل مستقبِل: pub(32) + nonce(12) + wrappedLen(u16 LE) + wrapped(...)
//   ثم manifestLen (u32 LE) + manifestBox = cipherText||mac(16)
//   ثم الأجزاء بالترتيب: cipherText||mac(16) — أحجامها من manifest
// ============================================================================

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

const int iqE2eeDefaultChunkSize = 4 * 1024 * 1024; // 4MB
const int iqE2eeMacBytes = 16;
const int iqE2eeNonceBytes = 12;
const int iqE2eeKeyBytes = 32;
const int iqE2eeMaxRecipients = 512;

class IqE2eeException implements Exception {
  final String code;
  final String detail;
  IqE2eeException(this.code, [this.detail = '']);
  @override
  String toString() => 'IqE2eeException($code): $detail';
}

/// زوج مفاتيح الجهاز: الخاص لا يخرج من الجهاز، العام يُنشر في iq_user_keys.
class IqDeviceKeys {
  final Uint8List publicKey; // 32B — يُنشر
  final Uint8List privateKey; // 32B — يبقى في الجهاز (Keystore)
  const IqDeviceKeys({required this.publicKey, required this.privateKey});
}

/// بيانات وصفية مشفرة داخل manifest — الخادم لا يراها.
class IqE2eeManifest {
  final int version;
  final String fileName;
  final String mimeType;
  final int fileSize;
  final int chunkSize;
  final List<Uint8List> chunkHashes; // SHA-256 لكل جزء
  final String? thumbnailBase64;
  const IqE2eeManifest({
    required this.version,
    required this.fileName,
    required this.mimeType,
    required this.fileSize,
    required this.chunkSize,
    required this.chunkHashes,
    this.thumbnailBase64,
  });

  Map<String, dynamic> toJson() => {
        'v': version,
        'name': fileName,
        'mime': mimeType,
        'size': fileSize,
        'chunkSize': chunkSize,
        'hashes': chunkHashes.map((h) => base64Encode(h)).toList(),
        'thumb': thumbnailBase64,
      };

  static IqE2eeManifest fromJson(Map<String, dynamic> j) {
    final hashes = (j['hashes'] as List)
        .map((e) => Uint8List.fromList(base64Decode(e as String)))
        .toList();
    return IqE2eeManifest(
      version: (j['v'] as num).toInt(),
      fileName: j['name'] as String,
      mimeType: j['mime'] as String,
      fileSize: (j['size'] as num).toInt(),
      chunkSize: (j['chunkSize'] as num).toInt(),
      chunkHashes: hashes,
      thumbnailBase64: j['thumb'] as String?,
    );
  }
}

/// نتيجة فك التشفير: بيانات وصفية + دفق أجزاء النص الأصلي بالترتيب.
class IqDecryptResult {
  final IqE2eeManifest manifest;
  final Stream<Uint8List> plaintextChunks;
  const IqDecryptResult({required this.manifest, required this.plaintextChunks});
}

class IqE2ee {
  static const List<int> _magic = [0x49, 0x51, 0x45, 0x31]; // 'IQE1'
  static const int _version = 1;
  static const int _masterNonceBytes = 16;
  static const int _headerFixedLen = 55; // 4+1+16+32+2

  static final X25519 _x25519 = X25519();
  static final AesGcm _aesGcm = AesGcm.with256bits();
  static final Random _secure = Random.secure();

  // ---------------------------------------------------------------- المفاتيح

  /// توليد زوج مفاتيح جديد للجهاز.
  Future<IqDeviceKeys> newDeviceKeys() async {
    final kp = await _x25519.newKeyPair();
    final pub = await kp.extractPublicKey();
    final priv = await kp.extractPrivateKeyBytes();
    return IqDeviceKeys(
      publicKey: Uint8List.fromList(pub.bytes),
      privateKey: Uint8List.fromList(priv),
    );
  }

  /// إعادة بناء زوج المفاتيح من الخاص (مثلاً بعد استرجاع محفوظ مشفراً).
  Future<IqDeviceKeys> deviceKeysFromPrivate(Uint8List privateKey) async {
    if (privateKey.length != iqE2eeKeyBytes) {
      throw IqE2eeException('bad_private_key');
    }
    final kp = await _x25519.newKeyPairFromSeed(privateKey);
    final pub = await kp.extractPublicKey();
    return IqDeviceKeys(
      publicKey: Uint8List.fromList(pub.bytes),
      privateKey: Uint8List.fromList(privateKey),
    );
  }

  /// بصمة مفتاح للعرض البشري (16 بايت من SHA-256 بصيغة hex مجمعة).
  Future<String> fingerprint(Uint8List publicKey) async {
    final h = await Sha256().hash(publicKey);
    final hexStr = h.bytes.sublist(0, 16).map((e) {
      return e.toRadixString(16).padLeft(2, '0');
    }).join().toUpperCase();
    return hexStr
        .replaceAllMapped(RegExp(r'(.{4})'), (m) => '${m[1]} ')
        .trim();
  }

  // ------------------------------------------------------------- التشفير

  /// تشفير ملف: [source] دفق أجزاء النص الأصلي (من الملف على القرص مباشرة
  /// دون تحميل كامل بالذاكرة). يعيد blob مشفراً.
  Future<Uint8List> encryptFile({
    required Stream<List<int>> source,
    required String fileName,
    required String mimeType,
    required Uint8List senderPrivateKey,
    required Uint8List senderPublicKey,
    required List<Uint8List> recipientPublicKeys,
    int chunkSize = iqE2eeDefaultChunkSize,
    String? thumbnailBase64,
  }) async {
    if (chunkSize < 64) throw IqE2eeException('chunk_too_small');
    if (recipientPublicKeys.isEmpty) throw IqE2eeException('no_recipients');
    if (recipientPublicKeys.length > iqE2eeMaxRecipients) {
      throw IqE2eeException('too_many_recipients');
    }
    final senderKeys =
        await deviceKeysFromPrivate(Uint8List.fromList(senderPrivateKey));
    if (!_constEq(senderKeys.publicKey, senderPublicKey)) {
      throw IqE2eeException('sender_key_mismatch');
    }

    final dek = _randomBytes(iqE2eeKeyBytes);
    final masterNonce = _randomBytes(_masterNonceBytes);

    // 1) تجميع الأجزاء من الدفق وتشفيرها بالترتيب.
    final boxes = <SecretBox>[];
    final chunkHashes = <Uint8List>[];
    var totalSize = 0;
    var leftover = Uint8List(0);
    await for (final piece in source) {
      final merged = Uint8List(leftover.length + piece.length)
        ..setRange(0, leftover.length, leftover)
        ..setRange(leftover.length, leftover.length + piece.length, piece);
      var off = 0;
      while (merged.length - off >= chunkSize) {
        final chunk = Uint8List.sublistView(merged, off, off + chunkSize);
        boxes.add(await _encryptChunk(
            dek, masterNonce, boxes.length, chunkSize, chunk));
        chunkHashes.add(Uint8List.fromList((await Sha256().hash(chunk)).bytes));
        totalSize += chunk.length;
        off += chunkSize;
      }
      leftover = Uint8List.sublistView(merged, off);
    }
    if (leftover.isNotEmpty) {
      boxes.add(await _encryptChunk(
          dek, masterNonce, boxes.length, chunkSize, leftover));
      chunkHashes
          .add(Uint8List.fromList((await Sha256().hash(leftover)).bytes));
      totalSize += leftover.length;
    }
    if (totalSize == 0) throw IqE2eeException('empty_input');
    final chunkCount = boxes.length;

    // 2) manifest مشفّر (بيانات وصفية محمية).
    final manifest = IqE2eeManifest(
      version: _version,
      fileName: fileName,
      mimeType: mimeType,
      fileSize: totalSize,
      chunkSize: chunkSize,
      chunkHashes: chunkHashes,
      thumbnailBase64: thumbnailBase64,
    );
    final manifestBox = await _aesGcm.encrypt(
      utf8.encode(jsonEncode(manifest.toJson())),
      secretKey: SecretKey(dek),
      nonce: _randomBytes(iqE2eeNonceBytes),
      aad: utf8.encode('iq-e2ee-manifest/v1'),
    );

    // 3) تغليف DEK لكل جهاز مستقبِل + تجميع الملف النهائي.
    final out = BytesBuilder(copy: false);
    final header = BytesBuilder();
    header.add(_magic);
    header.add([_version]);
    header.add(masterNonce);
    header.add(senderKeys.publicKey);
    header.add(_u16(recipientPublicKeys.length));
    for (final rp in recipientPublicKeys) {
      final w = await _wrapDek(senderKeys, Uint8List.fromList(rp), dek);
      header.add(w.recipientPublicKey);
      header.add(w.nonce);
      header.add(_u16(w.wrapped.length));
      header.add(w.wrapped);
    }
    header.add(_u32(manifestBox.cipherText.length + iqE2eeMacBytes));
    out.add(header.toBytes());
    out.add(manifestBox.cipherText);
    out.add(manifestBox.mac.bytes);
    for (final box in boxes) {
      out.add(box.cipherText);
      out.add(box.mac.bytes);
    }
    return out.toBytes();
  }

  // --------------------------------------------------------------- فك التشفير

  /// فك تشفير blob: يتحقق من كل جزء (GCM + SHA-256 + الترتيب) قبل تسليمه.
  /// إن فشل أي تحقق يتوقف الدفق فوراً بخطأ — لا يُسلَّم جزء غير موثق.
  Future<IqDecryptResult> decryptFile({
    required Uint8List blob,
    required Uint8List myPublicKey,
    required Uint8List myPrivateKey,
  }) async {
    if (blob.length < _headerFixedLen ||
        !_constEq(blob.sublist(0, 4), _magic)) {
      throw IqE2eeException('bad_format');
    }
    final version = blob[4];
    if (version != _version) throw IqE2eeException('bad_version');
    final masterNonce =
        Uint8List.fromList(blob.sublist(5, 5 + _masterNonceBytes));
    final senderPub = Uint8List.fromList(blob.sublist(21, 53));
    final recipCount = _readU16(blob, 53);
    var off = _headerFixedLen;
    Uint8List? wrapped;
    Uint8List? wrapNonce;
    for (var i = 0; i < recipCount; i++) {
      if (off + 46 > blob.length) throw IqE2eeException('bad_format');
      final pub = Uint8List.sublistView(blob, off, off + 32);
      final nonce = Uint8List.sublistView(blob, off + 32, off + 44);
      final wLen = _readU16(blob, off + 44);
      off += 46;
      if (off + wLen > blob.length) throw IqE2eeException('bad_format');
      if (wrapped == null && _constEq(pub, myPublicKey)) {
        wrapped = Uint8List.fromList(blob.sublist(off, off + wLen));
        wrapNonce = Uint8List.fromList(nonce);
      }
      off += wLen;
    }
    if (wrapped == null || wrapNonce == null) {
      throw IqE2eeException('not_recipient');
    }
    if (off + 4 > blob.length) throw IqE2eeException('bad_format');
    final manifestLen = _readU32(blob, off);
    off += 4;
    if (manifestLen < iqE2eeMacBytes || off + manifestLen > blob.length) {
      throw IqE2eeException('bad_format');
    }
    final manifestBox = SecretBox(
      Uint8List.sublistView(blob, off, off + manifestLen - iqE2eeMacBytes),
      nonce: const [],
      mac: Mac(Uint8List.sublistView(
          blob, off + manifestLen - iqE2eeMacBytes, off + manifestLen)),
    );

    final dek = await _unwrapDek(
        senderPub, myPublicKey, myPrivateKey, wrapNonce, wrapped);
    final manifestBytes = await _aesGcm.decrypt(manifestBox,
        secretKey: SecretKey(dek), aad: utf8.encode('iq-e2ee-manifest/v1'));
    final manifest = IqE2eeManifest.fromJson(
        jsonDecode(utf8.decode(manifestBytes)) as Map<String, dynamic>);
    if (manifest.chunkSize < 64) throw IqE2eeException('bad_manifest');

    final chunksStart = off + manifestLen;
    Future<Uint8List> readChunk(int index) async {
      final isLast = index == manifest.chunkHashes.length - 1;
      final plainLen = isLast
          ? manifest.fileSize -
              manifest.chunkSize * (manifest.chunkHashes.length - 1)
          : manifest.chunkSize;
      if (plainLen < 0 || plainLen > manifest.chunkSize) {
        throw IqE2eeException('bad_manifest');
      }
      final boxLen = plainLen + iqE2eeMacBytes;
      final pos = chunksStart +
          index * (manifest.chunkSize + iqE2eeMacBytes);
      if (pos + boxLen > blob.length) throw IqE2eeException('truncated');
      final plain = await _aesGcm.decrypt(
        SecretBox(
          Uint8List.sublistView(blob, pos, pos + plainLen),
          nonce: await _chunkNonce(masterNonce, index),
          mac: Mac(Uint8List.sublistView(blob, pos + plainLen, pos + boxLen)),
        ),
        secretKey: SecretKey(dek),
        aad: _chunkAad(index, manifest.chunkHashes.length),
      );
      final hash = Uint8List.fromList((await Sha256().hash(plain)).bytes);
      if (!_constEq(hash, manifest.chunkHashes[index])) {
        throw IqE2eeException('chunk_hash_mismatch');
      }
      return Uint8List.fromList(plain);
    }

    final Stream<Uint8List> plaintext = () async* {
      for (var i = 0; i < manifest.chunkHashes.length; i++) {
        yield await readChunk(i);
      }
      // تحقق عدم وجود بيانات زائدة بعد آخر جزء.
      final expectedEnd = chunksStart +
          (manifest.chunkHashes.length - 1) *
              (manifest.chunkSize + iqE2eeMacBytes) +
          (manifest.fileSize -
                  manifest.chunkSize * (manifest.chunkHashes.length - 1)) +
          iqE2eeMacBytes;
      if (expectedEnd != blob.length) throw IqE2eeException('trailing_data');
    }();

    return IqDecryptResult(manifest: manifest, plaintextChunks: plaintext);
  }

  // ------------------------------------------------------------------ دوال داخلية

  Future<SecretBox> _encryptChunk(Uint8List dek, Uint8List masterNonce,
      int index, int chunkSize, List<int> chunk) async {
    return _aesGcm.encrypt(
      chunk,
      secretKey: SecretKey(dek),
      nonce: await _chunkNonce(masterNonce, index),
      aad: _chunkAad(index, chunkSize),
    );
  }

  Future<Uint8List> _chunkNonce(Uint8List masterNonce, int index) async {
    final mac = await Hmac.sha256()
        .calculateMac(_u32(index), secretKey: SecretKey(masterNonce));
    return Uint8List.fromList(mac.bytes.sublist(0, iqE2eeNonceBytes));
  }

  static Uint8List _chunkAad(int index, int chunkSize) {
    final b = BytesBuilder();
    b.add(utf8.encode('iq-e2ee-chunk/v1'));
    b.add(_u32(index));
    b.add(_u32(chunkSize));
    return b.toBytes();
  }

  Future<IqWrappedKey> _wrapDek(
      IqDeviceKeys sender, Uint8List recipientPub, Uint8List dek) async {
    if (recipientPub.length != iqE2eeKeyBytes) {
      throw IqE2eeException('bad_recipient_key');
    }
    final wrapKey =
        await _deriveWrapKey(sender.publicKey, recipientPub, sender.privateKey);
    final nonce = _randomBytes(iqE2eeNonceBytes);
    final box = await _aesGcm.encrypt(
      dek,
      secretKey: SecretKey(wrapKey),
      nonce: nonce,
      aad: utf8.encode('iq-e2ee-dek-wrap/v1'),
    );
    return IqWrappedKey(
      recipientPublicKey: recipientPub,
      nonce: nonce,
      wrapped: Uint8List.fromList([...box.cipherText, ...box.mac.bytes]),
    );
  }

  Future<Uint8List> _unwrapDek(Uint8List senderPub, Uint8List myPub,
      Uint8List myPriv, Uint8List nonce, Uint8List wrapped) async {
    if (wrapped.length <= iqE2eeMacBytes) throw IqE2eeException('bad_wrap');
    final wrapKey = await _deriveWrapKey(senderPub, myPub, myPriv);
    final plain = await _aesGcm.decrypt(
      SecretBox(
        Uint8List.sublistView(wrapped, 0, wrapped.length - iqE2eeMacBytes),
        nonce: nonce,
        mac:
            Mac(Uint8List.sublistView(wrapped, wrapped.length - iqE2eeMacBytes)),
      ),
      secretKey: SecretKey(wrapKey),
      aad: utf8.encode('iq-e2ee-dek-wrap/v1'),
    );
    return Uint8List.fromList(plain);
  }

  /// HKDF(X25519(senderPriv, recipientPub), salt=senderPub||recipientPub,
  ///      info='iq-e2ee-dek-wrap/v1') — 32B.
  Future<Uint8List> _deriveWrapKey(
      Uint8List senderPub, Uint8List recipientPub, Uint8List senderPriv) async {
    final kp = await _x25519.newKeyPairFromSeed(senderPriv);
    final shared = await _x25519.sharedSecret(
      keyPair: kp,
      remotePublicKey: SimplePublicKey(recipientPub, type: KeyPairType.x25519),
    );
    final salt = Uint8List.fromList([...senderPub, ...recipientPub]);
    final out = await Hkdf(hmac: Hmac.sha256(), outputLength: iqE2eeKeyBytes)
        .deriveKey(
      secretKey: shared,
      nonce: salt,
      info: utf8.encode('iq-e2ee-dek-wrap/v1'),
    );
    return Uint8List.fromList(await out.extractBytes());
  }

  static Uint8List _randomBytes(int n) =>
      Uint8List.fromList(List.generate(n, (_) => _secure.nextInt(256)));

  static Uint8List _u16(int v) =>
      Uint8List.fromList([v & 0xFF, (v >> 8) & 0xFF]);

  static Uint8List _u32(int v) => Uint8List.fromList([
        v & 0xFF,
        (v >> 8) & 0xFF,
        (v >> 16) & 0xFF,
        (v >> 24) & 0xFF,
      ]);

  static int _readU16(Uint8List b, int off) => b[off] | (b[off + 1] << 8);

  static int _readU32(Uint8List b, int off) =>
      b[off] |
      (b[off + 1] << 8) |
      (b[off + 2] << 16) |
      (b[off + 3] << 24);

  static bool _constEq(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var r = 0;
    for (var i = 0; i < a.length; i++) {
      r |= a[i] ^ b[i];
    }
    return r == 0;
  }
}

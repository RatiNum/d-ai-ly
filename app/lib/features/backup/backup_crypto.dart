import 'dart:convert';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

/// 암호화 백업인데 비밀번호가 없거나 틀린 경우.
/// 파일 형식 오류(FormatException)와 구분해 UI 가 '비밀번호 재입력'을 안내한다.
class BackupPassphraseException implements Exception {
  const BackupPassphraseException();

  @override
  String toString() => 'BackupPassphraseException: wrong or missing passphrase';
}

/// 백업 파일 암호화: PBKDF2(SHA-256, 15만 회, 랜덤 salt 16B) → AES-GCM 256.
/// 비밀번호는 어디에도 저장하지 않으므로 복호화에 필요한 salt/nonce 를 파일에 동봉한다.
/// 포맷: {"fmt":"daily-backup-enc-v1","salt":b64,"nonce":b64,"data":b64(암호문+태그)}
///
/// PBKDF2·AES 는 순수 Dart 라 화면 isolate 에서 돌리면 내보내기·가져오기 동안 화면이
/// 멈췄다 — 계산은 모두 백그라운드 isolate([Isolate.run])에서 한다.
class BackupCrypto {
  static const format = 'daily-backup-enc-v1';
  static const _saltLength = 16;
  static const _macLength = 16; // AES-GCM 인증 태그 — 비밀번호 검증을 겸한다
  static const _iterations = 150000;

  /// 검증값 형식 v2: 'v2:salt:SHA-256(키)'. 예전 형식('salt:키')은 파생 키를 그대로
  /// 보관해, 그 salt 로는 파일을 암호화할 수 없었다(설정값이 곧 파일 키가 된다).
  static const _verifierV2 = 'v2';

  static final _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: _iterations,
    bits: 256,
  );
  static final _aesGcm = AesGcm.with256bits();

  /// PBKDF2 를 돌린 횟수(테스트가 '내보내기 한 번에 한 번'을 확인한다).
  @visibleForTesting
  static int derivations = 0;

  /// 방금 확인을 마친 비밀번호의 파생 키(한 번 쓰고 버린다). 내보내기는 검증값 확인 →
  /// 암호화 순서라, 확인에서 얻은 키를 암호화가 그대로 써 PBKDF2 를 한 번만 돈다.
  static ({String verifier, String passphrase, List<int> key, DateTime at})?
  _unlocked;
  static const _unlockedFor = Duration(minutes: 1);

  /// 문자열이 이 모듈의 암호화 포맷인지(가져오기 시 비밀번호 다이얼로그 분기용).
  static bool isEncrypted(String jsonString) {
    try {
      final decoded = jsonDecode(jsonString);
      return decoded is Map<String, dynamic> && decoded['fmt'] == format;
    } catch (_) {
      return false;
    }
  }

  static List<int> _randomBytes(int length) {
    final rng = Random.secure();
    return List<int>.generate(length, (_) => rng.nextInt(256));
  }

  static Future<List<int>> _deriveKey(String passphrase, List<int> salt) {
    derivations++;
    return Isolate.run(() async {
      final key = await _pbkdf2.deriveKeyFromPassword(
        password: passphrase,
        nonce: salt,
      );
      return key.extractBytes();
    });
  }

  static Future<List<int>> _sha256(List<int> bytes) async =>
      (await Sha256().hash(bytes)).bytes;

  /// 평문 JSON → 암호화 포맷 JSON.
  ///
  /// [verifier] 가 v2 이고 방금 [checkVerifier] 로 같은 비밀번호를 확인했다면 그 salt·키를
  /// 다시 쓴다(PBKDF2 생략). 아니면 새 salt 로 파생한다.
  static Future<String> encrypt(
    String plaintext,
    String passphrase, {
    String? verifier,
  }) async {
    final unlocked = _takeUnlocked(verifier, passphrase);
    final List<int> salt;
    final List<int> key;
    if (unlocked != null) {
      (salt, key) = unlocked;
    } else {
      salt = _randomBytes(_saltLength);
      key = await _deriveKey(passphrase, salt);
    }
    return Isolate.run(() async {
      final box = await _aesGcm.encrypt(
        utf8.encode(plaintext),
        secretKey: SecretKey(key),
      );
      return jsonEncode({
        'fmt': format,
        'salt': base64Encode(salt),
        'nonce': base64Encode(box.nonce),
        'data': base64Encode(box.cipherText + box.mac.bytes),
      });
    });
  }

  /// 암호화 포맷 JSON → 평문 JSON.
  /// 포맷/필드 손상은 FormatException, 비밀번호 불일치(태그 검증 실패)는
  /// BackupPassphraseException 으로 구분한다.
  static Future<String> decrypt(String jsonString, String passphrase) async {
    final decoded = jsonDecode(jsonString);
    if (decoded is! Map<String, dynamic> || decoded['fmt'] != format) {
      throw const FormatException('not an encrypted D-AI-LY backup');
    }
    final List<int> salt;
    final List<int> nonce;
    final List<int> data;
    try {
      salt = base64Decode(decoded['salt'] as String);
      nonce = base64Decode(decoded['nonce'] as String);
      data = base64Decode(decoded['data'] as String);
    } catch (_) {
      throw const FormatException('corrupted encrypted backup');
    }
    if (data.length <= _macLength) {
      throw const FormatException('corrupted encrypted backup');
    }
    final key = await _deriveKey(passphrase, salt);
    // 태그 검증 실패는 isolate 안에서 null 로 돌려 예외 종류를 지킨다.
    final plain = await Isolate.run(() async {
      final box = SecretBox(
        data.sublist(0, data.length - _macLength),
        nonce: nonce,
        mac: Mac(data.sublist(data.length - _macLength)),
      );
      try {
        return utf8.decode(
          await _aesGcm.decrypt(box, secretKey: SecretKey(key)),
        );
      } on SecretBoxAuthenticationError {
        return null;
      }
    });
    if (plain == null) throw const BackupPassphraseException();
    return plain;
  }

  /// 설정 저장용 검증값 생성 — 비밀번호도 파생 키도 아닌 키의 해시(v2:salt:hash)만
  /// 보관해 '평문 저장 금지'를 지키면서 내보내기 시 오타를 걸러낸다.
  static Future<String> makeVerifier(String passphrase) async {
    final salt = _randomBytes(_saltLength);
    final key = await _deriveKey(passphrase, salt);
    return '$_verifierV2:${base64Encode(salt)}:'
        '${base64Encode(await _sha256(key))}';
  }

  /// 입력한 비밀번호가 저장된 검증값과 일치하는지. 일치하면(v2) 파생 키를 잠시 들고
  /// 있다가 바로 이어지는 [encrypt] 가 쓴다.
  static Future<bool> checkVerifier(String passphrase, String verifier) async {
    final parts = verifier.split(':');
    final v2 = parts.length == 3 && parts[0] == _verifierV2;
    if (!v2 && parts.length != 2) return false;
    final List<int> salt;
    final List<int> expected;
    try {
      salt = base64Decode(parts[v2 ? 1 : 0]);
      expected = base64Decode(parts[v2 ? 2 : 1]);
    } catch (_) {
      return false;
    }
    final key = await _deriveKey(passphrase, salt);
    final ok = _sameBytes(v2 ? await _sha256(key) : key, expected);
    _unlocked = ok && v2
        ? (
            verifier: verifier,
            passphrase: passphrase,
            key: key,
            at: DateTime.now(),
          )
        : null;
    return ok;
  }

  /// [checkVerifier] 가 남긴 키를 꺼낸다(한 번만). 검증값·비밀번호가 같고 1분 안일 때만.
  static (List<int>, List<int>)? _takeUnlocked(
    String? verifier,
    String passphrase,
  ) {
    final u = _unlocked;
    _unlocked = null;
    if (u == null ||
        verifier != u.verifier ||
        passphrase != u.passphrase ||
        DateTime.now().difference(u.at) > _unlockedFor) {
      return null;
    }
    return (base64Decode(verifier!.split(':')[1]), u.key);
  }

  /// 상수 시간 비교 — 부분 일치로 조기 종료하지 않게 한다.
  static bool _sameBytes(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

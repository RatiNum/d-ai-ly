import 'dart:convert';
import 'dart:math';

import 'package:cryptography/cryptography.dart';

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
class BackupCrypto {
  static const format = 'daily-backup-enc-v1';
  static const _saltLength = 16;
  static const _macLength = 16; // AES-GCM 인증 태그 — 비밀번호 검증을 겸한다
  static const _iterations = 150000;

  static final _pbkdf2 = Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: _iterations,
    bits: 256,
  );
  static final _aesGcm = AesGcm.with256bits();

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

  static Future<SecretKey> _deriveKey(String passphrase, List<int> salt) =>
      _pbkdf2.deriveKeyFromPassword(password: passphrase, nonce: salt);

  /// 평문 JSON → 암호화 포맷 JSON.
  static Future<String> encrypt(String plaintext, String passphrase) async {
    final salt = _randomBytes(_saltLength);
    final key = await _deriveKey(passphrase, salt);
    final box = await _aesGcm.encrypt(utf8.encode(plaintext), secretKey: key);
    return jsonEncode({
      'fmt': format,
      'salt': base64Encode(salt),
      'nonce': base64Encode(box.nonce),
      'data': base64Encode(box.cipherText + box.mac.bytes),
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
    final box = SecretBox(
      data.sublist(0, data.length - _macLength),
      nonce: nonce,
      mac: Mac(data.sublist(data.length - _macLength)),
    );
    try {
      return utf8.decode(await _aesGcm.decrypt(box, secretKey: key));
    } on SecretBoxAuthenticationError {
      throw const BackupPassphraseException();
    }
  }

  /// 설정 저장용 검증값 생성 — 비밀번호 자체가 아닌 단방향 파생값(salt:hash)만
  /// 보관해 '평문 저장 금지'를 지키면서 내보내기 시 오타를 걸러낸다.
  static Future<String> makeVerifier(String passphrase) async {
    final salt = _randomBytes(_saltLength);
    final key = await _deriveKey(passphrase, salt);
    final bytes = await key.extractBytes();
    return '${base64Encode(salt)}:${base64Encode(bytes)}';
  }

  /// 입력한 비밀번호가 저장된 검증값과 일치하는지.
  static Future<bool> checkVerifier(String passphrase, String verifier) async {
    final parts = verifier.split(':');
    if (parts.length != 2) return false;
    final List<int> salt;
    final List<int> expected;
    try {
      salt = base64Decode(parts[0]);
      expected = base64Decode(parts[1]);
    } catch (_) {
      return false;
    }
    final key = await _deriveKey(passphrase, salt);
    final actual = await key.extractBytes();
    if (actual.length != expected.length) return false;
    // 상수 시간 비교 — 부분 일치로 조기 종료하지 않게 한다.
    var diff = 0;
    for (var i = 0; i < actual.length; i++) {
      diff |= actual[i] ^ expected[i];
    }
    return diff == 0;
  }
}

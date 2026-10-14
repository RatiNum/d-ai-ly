// 백업 암호화 — 비밀번호 확인과 암호화가 PBKDF2 를 한 번만 돌고, 검증값은 파일 키를
// 드러내지 않는다. 예전 형식 검증값과 파일도 그대로 읽힌다.
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:daily_app/features/backup/backup_crypto.dart';
import 'package:flutter_test/flutter_test.dart';

const _plain = '{"version":1,"expenses":[{"amount":12000}]}';

String _saltOf(String file) => (jsonDecode(file) as Map)['salt'] as String;

/// 예전 앱이 만들던 검증값('salt:파생 키').
Future<String> _legacyVerifier(String passphrase, List<int> salt) async {
  final key = await Pbkdf2(
    macAlgorithm: Hmac.sha256(),
    iterations: 150000,
    bits: 256,
  ).deriveKeyFromPassword(password: passphrase, nonce: salt);
  return '${base64Encode(salt)}:${base64Encode(await key.extractBytes())}';
}

void main() {
  test('암호화한 파일은 같은 비밀번호로만 열린다', () async {
    final file = await BackupCrypto.encrypt(_plain, 'pw-1234');
    expect(BackupCrypto.isEncrypted(file), isTrue);
    expect(await BackupCrypto.decrypt(file, 'pw-1234'), _plain);
    await expectLater(
      BackupCrypto.decrypt(file, 'wrong'),
      throwsA(isA<BackupPassphraseException>()),
    );
  });

  test('내보내기(확인 → 암호화)는 PBKDF2 를 한 번만 돈다', () async {
    final verifier = await BackupCrypto.makeVerifier('pw-1234');
    BackupCrypto.derivations = 0;

    expect(await BackupCrypto.checkVerifier('pw-1234', verifier), isTrue);
    final file = await BackupCrypto.encrypt(
      _plain,
      'pw-1234',
      verifier: verifier,
    );
    expect(BackupCrypto.derivations, 1);
    // 확인에서 얻은 키는 한 번만 쓴다 — 다음 내보내기는 다시 확인부터.
    await BackupCrypto.encrypt(_plain, 'pw-1234', verifier: verifier);
    expect(BackupCrypto.derivations, 2);

    expect(await BackupCrypto.decrypt(file, 'pw-1234'), _plain);
  });

  test('확인하지 않은 비밀번호로는 남은 키를 쓰지 않는다', () async {
    final verifier = await BackupCrypto.makeVerifier('pw-1234');
    expect(await BackupCrypto.checkVerifier('pw-1234', verifier), isTrue);
    final file = await BackupCrypto.encrypt(
      _plain,
      'other-pw',
      verifier: verifier,
    );
    expect(await BackupCrypto.decrypt(file, 'other-pw'), _plain);
    await expectLater(
      BackupCrypto.decrypt(file, 'pw-1234'),
      throwsA(isA<BackupPassphraseException>()),
    );
  });

  test('검증값은 비밀번호 확인만 하고, 파일 키는 담지 않는다', () async {
    final verifier = await BackupCrypto.makeVerifier('pw-1234');
    expect(verifier, startsWith('v2:'));
    expect(await BackupCrypto.checkVerifier('pw-1234', verifier), isTrue);
    expect(await BackupCrypto.checkVerifier('pw-12345', verifier), isFalse);
    expect(await BackupCrypto.checkVerifier('pw-1234', 'garbage'), isFalse);

    // 같은 salt 의 파일 키를 설정값에서 꺼내 쓸 수 없다: 저장된 값으로 파일을 못 연다.
    expect(await BackupCrypto.checkVerifier('pw-1234', verifier), isTrue);
    final file = await BackupCrypto.encrypt(
      _plain,
      'pw-1234',
      verifier: verifier,
    );
    final stored = base64Decode(verifier.split(':')[2]);
    final box = jsonDecode(file) as Map;
    final data = base64Decode(box['data'] as String);
    await expectLater(
      AesGcm.with256bits().decrypt(
        SecretBox(
          data.sublist(0, data.length - 16),
          nonce: base64Decode(box['nonce'] as String),
          mac: Mac(data.sublist(data.length - 16)),
        ),
        secretKey: SecretKey(stored),
      ),
      throwsA(isA<SecretBoxAuthenticationError>()),
    );
  });

  test('예전 형식 검증값도 확인되고, 그 salt 로는 암호화하지 않는다', () async {
    final salt = List<int>.generate(16, (i) => i);
    final legacy = await _legacyVerifier('pw-1234', salt);
    expect(await BackupCrypto.checkVerifier('pw-1234', legacy), isTrue);
    expect(await BackupCrypto.checkVerifier('nope', legacy), isFalse);

    expect(await BackupCrypto.checkVerifier('pw-1234', legacy), isTrue);
    final file = await BackupCrypto.encrypt(
      _plain,
      'pw-1234',
      verifier: legacy,
    );
    expect(_saltOf(file), isNot(base64Encode(salt)));
    expect(await BackupCrypto.decrypt(file, 'pw-1234'), _plain);
  });
}

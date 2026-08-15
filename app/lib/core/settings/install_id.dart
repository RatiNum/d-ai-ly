import 'dart:math' show Random;

import 'package:shared_preferences/shared_preferences.dart';

/// 백엔드 분당 한도를 **설치 단위로 나누기 위한** 익명 식별자.
///
/// 앱에 박히는 `BACKEND_API_KEY` 는 `--dart-define` 값이라 APK 에서 추출 가능하고,
/// 전 사용자가 같은 키 하나를 쓴다. 서버가 그 키로 한도를 세면 한 명이 전체 한도를
/// 소진해 나머지가 429 를 맞는다 — 이 값을 보내 그 도미노를 끊는다.
///
/// **기기 식별자가 아니다.** 최초 실행 때 만든 난수 16바이트일 뿐이고, 앱 삭제나
/// 데이터 초기화로 사라진다. 하드웨어 ID·광고 ID 를 읽지 않으므로 '개인 데이터는
/// 기기 안에만' 원칙과 충돌하지 않는다. 서버는 이 값을 한도 계산에만 쓰고 저장하지
/// 않는다(요청 처리 중 인메모리 윈도우에만 존재).
class InstallId {
  InstallId._();

  static const _key = 'install_id';
  static String? _cached;

  static Future<String> get() async {
    final cached = _cached;
    if (cached != null) return cached;
    final prefs = await SharedPreferences.getInstance();
    var value = prefs.getString(_key);
    if (value == null || value.isEmpty) {
      value = _generate();
      await prefs.setString(_key, value);
    }
    return _cached = value;
  }

  static String _generate() {
    final rnd = Random.secure();
    return List.generate(
      16,
      (_) => rnd.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }
}

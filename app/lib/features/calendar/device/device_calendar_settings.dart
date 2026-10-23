import 'package:shared_preferences/shared_preferences.dart';

/// 기기 캘린더 설정 — 같이 볼 캘린더와 미러로 쓸 캘린더. 둘 다 기본 off.
class DeviceCalendarSettings {
  static const _kShow = 'device_calendar_show';
  static const _kCalendarIds = 'device_calendar_ids';
  static const _kMirror = 'device_calendar_mirror';
  static const _kMirrorId = 'device_calendar_mirror_id';

  /// 기기 캘린더 일정을 앱 캘린더에 같이 보여 주는가.
  Future<bool> showEnabled() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kShow) ?? false;
  }

  Future<void> setShowEnabled(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kShow, value);
  }

  /// 같이 볼 캘린더 id. 고른 적 없으면 null(설정 화면이 처음 켤 때 전부로 채운다).
  Future<List<String>?> calendarIds() async {
    final p = await SharedPreferences.getInstance();
    return p.getStringList(_kCalendarIds);
  }

  Future<void> setCalendarIds(List<String> ids) async {
    final p = await SharedPreferences.getInstance();
    await p.setStringList(_kCalendarIds, ids);
  }

  /// 앱 일정을 기기 캘린더에도 쓰는가.
  Future<bool> mirrorEnabled() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kMirror) ?? false;
  }

  Future<void> setMirrorEnabled(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kMirror, value);
  }

  /// 미러로 쓸 캘린더 id. 스위치를 꺼도 남겨 둔다(다시 켤 때 그대로).
  Future<String?> mirrorCalendarId() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kMirrorId);
  }

  Future<void> setMirrorCalendarId(String? id) async {
    final p = await SharedPreferences.getInstance();
    if (id == null) {
      await p.remove(_kMirrorId);
    } else {
      await p.setString(_kMirrorId, id);
    }
  }
}

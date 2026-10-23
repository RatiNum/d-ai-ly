import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/database/database_helper.dart';
import '../../core/utils/category.dart';
import '../../core/utils/date_keys.dart';
import '../calendar/data/calendar_reminders.dart';
import '../calendar/data/calendar_repository.dart';
import '../insights/data/weekly_report.dart';
import 'backup_crypto.dart';

/// 로컬 데이터 백업/복원(JSON). 기기 분실 대비 — 전체 테이블을 파일로 내보낸 뒤
/// 공유 시트로 기기 밖에 보관하고, 복원은 파일 선택기로 고른 백업을 읽는다.
/// 비밀번호를 설정하면 내보내기는 BackupCrypto 포맷으로 암호화된다.
class BackupService {
  static const _tables = [
    'goals',
    'tasks',
    'calendar',
    'expenses',
    'incomes',
    'nudge_log',
    'mood_log',
    'user_rewards',
    'recurrence_log', // 정기 생성 원장(삭제한 인스턴스 부활 방지 상태 유지)
    'budgets', // v8: 월 예산(전체+카테고리별) — 누락 시 복원에서 예산만 증발
    'saving_deposits', // v12: 수입별 저축 배분 — 복원 뒤에도 수입을 지우면 배분이 빠진다
  ];

  // 비밀번호 자체는 저장하지 않는다(평문 금지) — 단방향 검증값만 보관.
  static const _kAutoBackupEnabled = 'backup_auto_enabled';
  static const _kPassphraseVerifier = 'backup_passphrase_verifier';

  /// 자동 백업 보관 개수 상한 — 초과분은 오래된 것부터 삭제.
  static const maxAutoBackups = 7;

  /// 기기 캘린더 짝 id 는 이 기기의 캘린더에서만 뜻이 있다 — 백업에 싣지 않고, 실린
  /// 백업을 복원해도 비운다(다른 기기에서 같은 번호의 남의 일정을 고치거나 지우지 않게).
  static Map<String, Object?> _withoutDeviceLink(Map<String, Object?> row) =>
      {...row}..remove('device_event_id');

  Future<String> backupPath() async {
    final dir = await getApplicationDocumentsDirectory();
    return '${dir.path}/daily_backup.json';
  }

  /// 전체 테이블 스냅샷 JSON(비밀번호가 있으면 암호화 포맷으로 감싼다).
  @visibleForTesting
  Future<String> snapshotJson({String? passphrase}) async {
    final db = await DatabaseHelper.database;
    final data = <String, dynamic>{
      'version': 1,
      'exported_at': DateTime.now().toIso8601String(),
    };
    for (final t in _tables) {
      data[t] = t == 'calendar'
          ? [for (final r in await db.query(t)) _withoutDeviceLink(r)]
          : await db.query(t);
    }
    final json = jsonEncode(data);
    if (passphrase == null || passphrase.isEmpty) return json;
    // 검증값을 넘기면 내보내기 직전 확인에서 파생한 키를 다시 쓴다(PBKDF2 한 번).
    return BackupCrypto.encrypt(
      json,
      passphrase,
      verifier: await passphraseVerifier(),
    );
  }

  /// 전체 테이블을 JSON 파일로 내보내고 경로를 반환.
  /// [passphrase] 지정 시 암호화 포맷(daily-backup-enc-v1)으로 저장.
  Future<String> exportToFile({String? passphrase}) async {
    final path = await backupPath();
    await File(path).writeAsString(await snapshotJson(passphrase: passphrase));
    return path;
  }

  /// 백업 파일에서 복원(기존 데이터 대체). 파일 없으면 false.
  Future<bool> importFromFile() async {
    final file = File(await backupPath());
    if (!await file.exists()) return false;
    await importFromJson(await file.readAsString());
    return true;
  }

  /// 백업 JSON 문자열에서 복원(기존 데이터 대체). 형식이 다르면 FormatException.
  /// 암호화 백업(fmt 필드)이면 [passphrase] 로 복호화 후 동일 검증을 재사용 —
  /// 비밀번호 없음/불일치는 BackupPassphraseException 으로 구분한다.
  ///
  /// 백업 테이블은 백업에 없어도 모두 비운다(예전 백업에 없는 예산·원장이 이 기기 것으로
  /// 남아 섞이지 않게). 복원 뒤에는 이 기기 일정에 걸려 있던 알림을 지우고 복원한 일정
  /// 기준으로 다시 걸며, 예전 데이터로 만든 주간 회고도 지운다(다음 점검 때 다시 만든다).
  Future<void> importFromJson(String jsonString, {String? passphrase}) async {
    var raw = jsonString;
    if (BackupCrypto.isEncrypted(raw)) {
      if (passphrase == null || passphrase.isEmpty) {
        throw const BackupPassphraseException();
      }
      raw = await BackupCrypto.decrypt(raw, passphrase);
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map<String, dynamic> || decoded['version'] is! int) {
      throw const FormatException('not a D-AI-LY backup file');
    }
    final data = decoded;
    final db = await DatabaseHelper.database;
    // 알림 ID 가 일정 id 에서 나온다 — 복원으로 행이 바뀌기 전에 지금 걸린 것을 적어 둔다.
    final staleReminders = [
      for (final r in await db.query(
        'calendar',
        columns: ['id'],
        where: 'alarm_yn = 1',
      ))
        r['id'] as int,
    ];
    await db.transaction((txn) async {
      for (final t in _tables) {
        await txn.delete(t);
        if (!data.containsKey(t)) continue;
        for (final row in (data[t] as List)) {
          final m = Map<String, dynamic>.from(row as Map);
          // v10 이전 백업은 미분류를 '기타' 문자열로 담고 있다 — 복원 경로도 같은
          // 정규화를 지나야 마이그레이션 이전 상태가 되살아나지 않는다.
          if (t == 'expenses' || t == 'incomes') {
            m['category'] = normalizeCategory(m['category'] as String?);
          }
          await txn.insert(t, t == 'calendar' ? _withoutDeviceLink(m) : m);
        }
      }
    });
    for (final id in staleReminders) {
      await CalendarReminders.cancel(id);
    }
    await CalendarRepository().resyncReminders();
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(WeeklyReportStore.prefsKey);
  }

  // ---- 백업 설정(자동 백업 스위치 · 비밀번호 검증값) ----

  Future<bool> isAutoBackupEnabled() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kAutoBackupEnabled) ?? false;
  }

  Future<void> setAutoBackupEnabled(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kAutoBackupEnabled, value);
  }

  /// 저장된 비밀번호 검증값(null=비밀번호 미설정).
  Future<String?> passphraseVerifier() async {
    final p = await SharedPreferences.getInstance();
    return p.getString(_kPassphraseVerifier);
  }

  /// 검증값 저장(null 이면 해제).
  Future<void> setPassphraseVerifier(String? verifier) async {
    final p = await SharedPreferences.getInstance();
    if (verifier == null) {
      await p.remove(_kPassphraseVerifier);
    } else {
      await p.setString(_kPassphraseVerifier, verifier);
    }
  }

  // ---- 자동 백업 ----

  Future<Directory> _autoBackupDir() async {
    final docs = await getApplicationDocumentsDirectory();
    return Directory('${docs.path}${Platform.pathSeparator}backups');
  }

  /// 자동 백업 1회: backups/daily_backup_YYYYMMDD.json 저장 후 초과분 정리.
  /// 비밀번호는 보관하지 않으므로 평문 저장 — 파일은 앱 전용 저장소 안에만
  /// 남아 다른 앱이 읽을 수 없다(설정 부제의 '기기 내 보관'이 이 지점).
  Future<String> runAutoBackup() async {
    final dir = await _autoBackupDir();
    await dir.create(recursive: true);
    // 날짜 키 조립은 date_keys 단일 경로 — 파일명용이라 구분자만 뗀다.
    final stamp = ymd(DateTime.now()).replaceAll('-', '');
    final path = '${dir.path}${Platform.pathSeparator}daily_backup_$stamp.json';
    await File(path).writeAsString(await snapshotJson());
    await _pruneAutoBackups(dir);
    return path;
  }

  /// 기기 안의 백업 파일(내보내기 사본·자동 백업)을 모두 지운다 — 기기 기록 전체 삭제용.
  /// 공유 시트로 기기 밖에 보낸 사본은 앱이 지울 수 없다. 지운 파일 수를 돌려준다.
  Future<int> deleteLocalBackups() async {
    var deleted = 0;
    final export = File(await backupPath());
    if (await export.exists()) {
      await export.delete();
      deleted++;
    }
    final dir = await _autoBackupDir();
    if (await dir.exists()) {
      for (final f in dir.listSync().whereType<File>()) {
        await f.delete();
        deleted++;
      }
    }
    return deleted;
  }

  Future<void> _pruneAutoBackups(Directory dir) async {
    final pattern = RegExp(r'daily_backup_\d{8}\.json$');
    final files =
        dir
            .listSync()
            .whereType<File>()
            .where((f) => pattern.hasMatch(f.path))
            .toList()
          // 파일명이 날짜라 사전순 정렬 = 시간순 정렬.
          ..sort((a, b) => a.path.compareTo(b.path));
    for (var i = 0; i < files.length - maxAutoBackups; i++) {
      try {
        await files[i].delete();
      } catch (_) {
        // 삭제 실패는 다음 실행에서 재시도되므로 무시.
      }
    }
  }
}

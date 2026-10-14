// 백업 복원 — 실제 SQLite(인메모리)로 암호화 왕복·테이블 교체·알림 재예약·회고 정리를 본다.
import 'dart:convert';

import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/backup/backup_crypto.dart';
import 'package:daily_app/features/backup/backup_service.dart';
import 'package:daily_app/features/calendar/data/calendar_reminders.dart';
import 'package:daily_app/features/insights/data/weekly_report.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Scheduler implements ReminderScheduler {
  final scheduled = <int>{};
  final cancelled = <int>{};

  @override
  Future<void> schedule(
    int id,
    String title,
    String body,
    DateTime when,
  ) async => scheduled.add(id);

  @override
  Future<void> cancel(int id) async {
    cancelled.add(id);
    scheduled.remove(id);
  }
}

void main() {
  setUpAll(() {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
  });

  late _Scheduler scheduler;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DatabaseHelper.resetForTest();
    scheduler = _Scheduler();
    CalendarReminders.scheduler = scheduler;
  });

  tearDown(() {
    CalendarReminders.scheduler = const NotificationReminderScheduler();
  });

  Future<List<Map<String, Object?>>> rows(String table) async =>
      (await DatabaseHelper.database).query(table, orderBy: 'id');

  group('BackupCrypto', () {
    test('암호화한 백업은 같은 비밀번호로만 풀린다', () async {
      const plain = '{"version":1,"goals":[{"title":"여행 자금"}]}';
      final enc = await BackupCrypto.encrypt(plain, '비밀번호123');
      expect(BackupCrypto.isEncrypted(enc), isTrue);
      expect(enc, isNot(contains('여행')));
      expect(await BackupCrypto.decrypt(enc, '비밀번호123'), plain);
      await expectLater(
        BackupCrypto.decrypt(enc, '틀린비밀번호'),
        throwsA(isA<BackupPassphraseException>()),
      );
      final broken = jsonEncode({
        ...jsonDecode(enc) as Map<String, dynamic>,
        'data': '!!',
      });
      await expectLater(
        BackupCrypto.decrypt(broken, '비밀번호123'),
        throwsA(isA<FormatException>()),
      );
    });
  });

  test('암호화 백업을 복원하면 데이터가 백업 시점으로 바뀌고 알림·회고도 맞춰진다', () async {
    final db = await DatabaseHelper.database;
    // 알림은 실제 시계로 걸리므로 먼 미래 일정으로 둔다.
    final kept = await db.insert('calendar', {
      'title': '치과',
      'date': '2036-03-02',
      'time': '10:00',
      'alarm_yn': 1,
      'created_at': '2026-10-01T09:00:00',
    });
    await db.insert('expenses', {
      'amount': 4500.0,
      'category': '카페',
      'date': '2026-10-07',
    });
    await db.insert('budgets', {'category': null, 'amount': 900000.0});
    final service = BackupService();
    final backup = await service.snapshotJson(passphrase: 'pw');

    // 백업 뒤에 생긴 기록 — 복원하면 사라져야 한다.
    final later = await db.insert('calendar', {
      'title': '회식',
      'date': '2036-03-05',
      'time': '19:00',
      'alarm_yn': 1,
      'created_at': '2026-10-02T09:00:00',
    });
    await db.insert('expenses', {
      'amount': 12000.0,
      'category': '식비',
      'date': '2026-10-08',
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(WeeklyReportStore.prefsKey, '[]');
    scheduler.scheduled.addAll([reminderIdFor(kept), reminderIdFor(later)]);

    await expectLater(
      service.importFromJson(backup),
      throwsA(isA<BackupPassphraseException>()),
    );
    await service.importFromJson(backup, passphrase: 'pw');

    expect((await rows('calendar')).map((r) => r['title']), ['치과']);
    expect((await rows('expenses')).map((r) => r['amount']), [4500.0]);
    expect((await rows('budgets')).single['amount'], 900000.0);
    expect(scheduler.cancelled, contains(reminderIdFor(later)));
    expect(scheduler.scheduled, {
      reminderIdFor((await rows('calendar')).single['id'] as int),
    }, reason: '복원한 일정의 알림만 남는다');
    expect(prefs.getString(WeeklyReportStore.prefsKey), isNull);
  });

  test('예전 백업에 없는 테이블도 비운다(이 기기 데이터가 섞여 남지 않는다)', () async {
    final db = await DatabaseHelper.database;
    await db.insert('budgets', {'category': '식비', 'amount': 300000.0});
    await db.insert('recurrence_log', {
      'kind': 'income',
      'template_id': 1,
      'occ_date': '2026-10-25',
    });
    final old = jsonEncode({
      'version': 1,
      'goals': [
        {
          'id': 3,
          'title': '여행 자금',
          'type': 'saving',
          'status': 'active',
          'created_at': '2026-01-01T09:00:00',
        },
      ],
      'expenses': [
        {'id': 1, 'amount': 5000.0, 'category': '기타', 'date': '2026-01-02'},
      ],
    });
    await BackupService().importFromJson(old);
    expect((await rows('goals')).single['title'], '여행 자금');
    expect(
      (await rows('expenses')).single['category'],
      isNull,
      reason: "예전 '기타' 는 미분류(NULL)로",
    );
    expect(await rows('budgets'), isEmpty);
    expect(
      await (await DatabaseHelper.database).query('recurrence_log'),
      isEmpty,
    );
  });

  test('형식이 다른 파일은 아무것도 바꾸지 않는다', () async {
    final db = await DatabaseHelper.database;
    await db.insert('expenses', {
      'amount': 4500.0,
      'category': '카페',
      'date': '2026-10-07',
    });
    await expectLater(
      BackupService().importFromJson('{"hello":"world"}'),
      throwsA(isA<FormatException>()),
    );
    expect(await rows('expenses'), hasLength(1));
  });
}

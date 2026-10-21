// 최근 검색어 — 최근 것부터 다섯 개, 같은 말은 하나로, 하나씩·모두 지우기, 그리고
// '기기 기록 모두 지우기'가 함께 지운다.
import 'package:daily_app/core/database/database_helper.dart';
import 'package:daily_app/features/backup/backup_service.dart';
import 'package:daily_app/features/search/data/recent_searches.dart';
import 'package:daily_app/features/settings/data/device_data_wiper.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _NoBackups extends BackupService {
  @override
  Future<int> deleteLocalBackups() async => 0;
}

void main() {
  const store = RecentSearchStore();

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('최근 것부터 다섯 개 — 같은 말(앞뒤 공백·대소문자만 다른 것)은 맨 앞으로 모은다', () async {
    for (final q in ['카페', '월급', 'GS25', '용돈', '병원', '회의']) {
      await store.add(q);
    }
    expect(await store.load(), ['회의', '병원', '용돈', 'GS25', '월급']);

    expect(await store.add('  gs25 '), ['gs25', '회의', '병원', '용돈', '월급']);
    expect(await store.add('   '), ['gs25', '회의', '병원', '용돈', '월급']);
  });

  test('하나 지우기와 모두 지우기', () async {
    await store.add('카페');
    await store.add('월급');
    expect(await store.remove('카페'), ['월급']);
    await store.clear();
    expect(await store.load(), isEmpty);
  });

  test('기기 기록 모두 지우기가 최근 검색어도 지운다', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    await DatabaseHelper.resetForTest();
    await store.add('할머니 용돈');

    await DeviceDataWiper(backups: _NoBackups()).wipeAll();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.containsKey(RecentSearchStore.prefsKey), isFalse);
    expect(await store.load(), isEmpty);
  });
}

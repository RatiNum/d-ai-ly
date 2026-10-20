import 'package:daily_app/core/learning/learning_source.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Source extends LearningSource {
  const _Source();

  @override
  String get id => 'demo';

  @override
  String title(AppLocalizations l) => 'demo';

  @override
  String description(AppLocalizations l) => 'demo';

  @override
  Future<List<LearnedFact>> facts(AppLocalizations l) async => const [];
}

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('학습은 기본으로 켜져 있고, 끄고 켤 수 있다', () async {
    const s = _Source();
    expect(await s.isEnabled(), isTrue);
    await s.setEnabled(false);
    expect(await s.isEnabled(), isFalse);
    expect(await LearningPrefs.enabled('other'), isTrue, reason: '학습마다 따로');
    await s.setEnabled(true);
    expect(await s.isEnabled(), isTrue);
  });

  test('초기화는 그 시각부터 다시 배우게 표시한다', () async {
    expect(await LearningPrefs.since('demo'), isNull);
    await LearningPrefs.markReset('demo', now: DateTime(2026, 10, 20, 9));
    expect(await LearningPrefs.since('demo'), DateTime(2026, 10, 20, 9));
    await const _Source().reset();
    expect(
      (await LearningPrefs.since('demo'))!.isAfter(DateTime(2026, 10, 20, 9)),
      isTrue,
    );
  });
}

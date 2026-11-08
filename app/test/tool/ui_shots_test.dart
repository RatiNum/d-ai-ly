// 화면 캡처 하네스 — 실제 글꼴(Pretendard·Material 아이콘)로 가계부·캘린더·홈·목표·설정
// 탭과 M3 컴포넌트 견본을 PNG 로 남긴다. 골든 비교가 아니라 눈으로 보는 용도라
// UI_SHOTS 가 없으면 건너뛴다.
//
//   UI_SHOTS=1 UI_SHOTS_DIR=/절대/경로 \
//     flutter test test/tool/ui_shots_test.dart --update-goldens
//
// 같은 파일을 이전 커밋 워크트리에 복사해 돌리면 전후 비교 이미지가 나온다 — 그래서 앱의
// 새 API(테마 확장·토큰 등)는 쓰지 않고 화면·프로바이더만 쓴다. 예외는 _app 의 palette
// 인자(코랄·모카 팔레트 캡처) — 팔레트가 없던 커밋에서 돌릴 때는 그 인자와 '코랄·모카'
// 그룹만 지우면 된다.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:daily_app/core/services/rewards_service.dart';
import 'package:daily_app/core/theme/app_theme.dart';
import 'package:daily_app/core/utils/date_keys.dart';
import 'package:daily_app/features/calendar/presentation/calendar_screen.dart';
import 'package:daily_app/features/calendar/widgets/event_form.dart';
import 'package:daily_app/features/expenses/widgets/expense_form.dart';
import 'package:daily_app/features/calendar/widgets/event_actions.dart';
import 'package:daily_app/features/expenses/data/expenses_repository.dart';
import 'package:daily_app/features/expenses/presentation/expenses_screen.dart';
import 'package:daily_app/features/expenses/data/quick_money_catalog.dart';
import 'package:daily_app/features/expenses/widgets/budget_card.dart';
import 'package:daily_app/features/expenses/widgets/income_form.dart';
import 'package:daily_app/features/expenses/widgets/quick_money_sheet.dart';
import 'package:daily_app/features/insights/patterns/event_duration.dart';
import 'package:daily_app/features/goals/data/saving_service.dart';
import 'package:daily_app/features/goals/data/goals_repository.dart';
import 'package:daily_app/features/goals/widgets/goal_detail_sheet.dart';
import 'package:daily_app/features/goals/presentation/goals_screen.dart';
import 'package:daily_app/features/home/presentation/home_screen.dart';
import 'package:daily_app/features/input/data/ampm_correction.dart';
import 'package:daily_app/features/input/widgets/bottom_input_bar.dart';
import 'package:daily_app/shared/quick/quick_kind_bar.dart';
import 'package:daily_app/features/quick/quick_entry.dart';
import 'package:daily_app/features/payments/widgets/payment_settings_section.dart';
import 'package:daily_app/features/payments/data/payment_capture.dart';
import 'package:daily_app/features/calendar/device/device_calendar_section.dart';
import 'package:daily_app/features/calendar/device/device_calendar_provider.dart';
import 'package:daily_app/features/calendar/device/device_calendar_gateway.dart';
import 'package:daily_app/features/input/voice/voice_input.dart';
import 'package:daily_app/features/insights/patterns/event_titles.dart';
import 'package:daily_app/features/expenses/data/frequent_money.dart';
import 'package:daily_app/features/calendar/widgets/quick_event_sheet.dart';
import 'package:daily_app/features/learning/presentation/learned_screen.dart';
import 'package:daily_app/features/insights/data/weekly_report.dart';
import 'package:daily_app/features/insights/data/weekly_stats.dart';
import 'package:daily_app/features/insights/presentation/weekly_report_screen.dart';
import 'package:daily_app/features/mood/presentation/mood_trend_screen.dart';
import 'package:daily_app/features/nudge/presentation/nudge_inbox_screen.dart';
import 'package:daily_app/features/onboarding/presentation/onboarding_screen.dart';
import 'package:daily_app/features/search/presentation/search_screen.dart';
import 'package:daily_app/features/settings/data/demo_seed_service.dart';
import 'package:daily_app/features/settings/presentation/settings_screen.dart';
import 'package:daily_app/features/suggestions/clipboard_offer.dart';
import 'package:daily_app/features/suggestions/data/favorites.dart';
import 'package:daily_app/features/suggestions/data/suggestion_records.dart';
import 'package:daily_app/features/suggestions/data/time_patterns.dart';
import 'package:daily_app/features/suggestions/suggestion_providers.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:daily_app/providers/calendar_provider.dart';
import 'package:daily_app/providers/expenses_provider.dart';
import 'package:daily_app/providers/goals_provider.dart';
import 'package:daily_app/providers/mood_provider.dart';
import 'package:daily_app/providers/nudge_provider.dart';
import 'package:daily_app/providers/quick_money_provider.dart';
import 'package:daily_app/providers/rewards_provider.dart';
import 'package:daily_app/providers/settings_provider.dart';
import 'package:daily_app/providers/today_provider.dart';
import 'package:daily_app/shared/app_snack.dart';
import 'package:daily_app/shared/keep_all.dart';
import 'package:flutter/services.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:daily_app/core/database/database_helper.dart';

import '../support/fake_payment_gateway.dart';
import '../support/fake_device_calendar_gateway.dart';

final _env = Platform.environment;
final _on = (_env['UI_SHOTS'] ?? '').isNotEmpty;
final _dir = _env['UI_SHOTS_DIR'] ?? '';

/// 캡처 언어 — UI_SHOTS_LOCALE=en 이면 영어 화면과 영어 예시 데이터로 찍는다.
final _lang = _env['UI_SHOTS_LOCALE'] ?? 'ko';
final _en = _lang == 'en';

/// 영어 캡처용 예시 데이터 — 화면에 보이는 일정 제목·분류·가맹점만 옮긴다.
const _enWords = {
  '주거': 'Housing',
  '식비': 'Food',
  '카페': 'Cafe',
  '교통': 'Transport',
  '쇼핑': 'Shopping',
  '문화': 'Culture',
  '통신': 'Phone',
  '의료': 'Medical',
  '배달': 'Delivery',
  '월급': 'Salary',
  '용돈': 'Allowance',
  '아파트 관리비': 'Apartment fee',
  '김밥천국': 'Gimbap Heaven',
  '스타벅스': 'Starbucks',
  '지하철': 'Subway',
  '무신사': 'Musinsa',
  '배달의민족': 'Baemin',
  '휴대폰 요금': 'Phone bill',
  '투썸플레이스': 'A Twosome Place',
  '이마트': 'E-Mart',
  '택시': 'Taxi',
  '약국': 'Pharmacy',
  '할머니 용돈': 'From grandma',
  '팀 회의': 'Team meeting',
  '엄마 생신': "Mom's birthday",
  '저녁 약속': 'Dinner plans',
  '치과 예약': 'Dentist',
  '중간고사': 'Midterm',
  '스터디': 'Study group',
};
String _t(String s) => _en ? (_enWords[s] ?? s) : s;
dynamic _tv(dynamic v) => v is String ? _t(v) : v;

/// 영어 캡처에서 간편 입력 분류 이름도 옮긴다(분류 열쇠·아이콘·금액 버튼은 그대로).
class _EnQuickCategories extends QuickCategoriesController {
  _EnQuickCategories(super.prefs, super.kind) {
    state = [
      for (final c in state)
        QuickCategory(
          c.id,
          c.name == null ? null : _t(c.name!),
          c.icon,
          c.steps,
          c.group,
        ),
    ];
  }
}

const _skip = 'UI_SHOTS=1 UI_SHOTS_DIR=<절대 경로> 로 돌릴 때만';

/// 두 팔레트 × 라이트·다크 — 파일 꼬리표, 다크 여부, 팔레트.
const _fourThemes = [
  ('light_390', false, ThemePalette.classic),
  ('dark_390', true, ThemePalette.classic),
  ('coral_light_390', false, ThemePalette.coralMocha),
  ('coral_dark_390', true, ThemePalette.coralMocha),
];

/// 아이콘 글꼴은 Flutter SDK 안에 있다(FLUTTER_ROOT, 없으면 flutter_tester 위치 bin/cache/artifacts/engine/<플랫폼>/ 에서 거슬러 올라간다).
String get _materialIcons {
  final root =
      _env['FLUTTER_ROOT'] ??
      File(
        Platform.resolvedExecutable,
      ).parent.parent.parent.parent.parent.parent.path;
  return '$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf';
}

/// 무드 이모지용 — 시스템에 있을 때만 쓴다(없으면 네모로 나온다).
const _emojiFont = '/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf';

/// 굵기는 글꼴 파일(OS/2)에 들어 있어 같은 패밀리에 차례로 넣으면 된다.
Future<void> _loadFont(String family, List<String> paths) async {
  final loader = FontLoader(family);
  for (final p in paths) {
    loader.addFont(
      Future.value(ByteData.sublistView(File(p).readAsBytesSync())),
    );
  }
  await loader.load();
}

/// 테스트 엔진은 시스템 글꼴로 대체하지 않아 이모지에만 대체 글꼴을 붙인다
/// (다른 글자는 Pretendard 에 다 있어 그대로다).
ThemeData _withEmoji(ThemeData t) => t.copyWith(
  textTheme: t.textTheme.apply(fontFamilyFallback: const ['NotoColorEmoji']),
);

Widget _app(
  Widget child,
  List<Override> overrides, {
  bool dark = false,
  double textScale = 1,
  ThemePalette palette = ThemePalette.classic,
}) => ProviderScope(
  overrides: overrides,
  child: MaterialApp(
    debugShowCheckedModeBanner: false,
    theme: _withEmoji(
      dark ? AppTheme.dark(palette: palette) : AppTheme.light(palette: palette),
    ),
    locale: Locale(_lang),
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: AppLocalizations.supportedLocales,
    builder: textScale == 1
        ? null
        : (context, app) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: app!,
          ),
    home: child,
  ),
);

/// M3 기본 컴포넌트 견본 — 테마의 글자 굵기·자간이 버튼·칩·입력칸에 어떻게 먹는지 본다.
class _Components extends StatelessWidget {
  const _Components();

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget label(String s) => Padding(
      padding: const EdgeInsets.only(top: 16, bottom: 8),
      child: Text(s, style: text.titleSmall),
    );
    void noop() {}
    return Scaffold(
      appBar: AppBar(title: const Text('컴포넌트 견본')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        children: [
          label('버튼'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(onPressed: noop, child: const Text('저장하기')),
              FilledButton.tonal(onPressed: noop, child: const Text('오늘로 옮기기')),
              OutlinedButton(onPressed: noop, child: const Text('취소')),
              TextButton(onPressed: noop, child: const Text('더 보기')),
              FilledButton.icon(
                onPressed: noop,
                icon: const Icon(Icons.add),
                label: const Text('목표 추가'),
              ),
            ],
          ),
          label('칩'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              const Chip(label: Text('식비')),
              const Chip(
                avatar: Icon(Icons.local_cafe_outlined),
                label: Text('카페 4,500원'),
              ),
              FilterChip(
                selected: true,
                label: const Text('이번 달'),
                onSelected: (_) {},
              ),
              ChoiceChip(
                selected: false,
                label: const Text('지난 달'),
                onSelected: (_) {},
              ),
            ],
          ),
          label('세그먼트'),
          SegmentedButton<int>(
            segments: const [
              ButtonSegment(value: 0, label: Text('월')),
              ButtonSegment(value: 1, label: Text('주')),
              ButtonSegment(value: 2, label: Text('3일')),
              ButtonSegment(value: 3, label: Text('목록')),
            ],
            selected: const {0},
            onSelectionChanged: (_) {},
          ),
          label('입력칸'),
          TextFormField(
            initialValue: '내일 오후 3시 팀 회의',
            decoration: const InputDecoration(
              labelText: '제목',
              helperText: '말하듯 적으면 일정으로 바꿔 줘요',
            ),
          ),
          const SizedBox(height: 12),
          const TextField(
            autofocus: true,
            decoration: InputDecoration(
              labelText: '금액',
              hintText: '예: 12300',
              suffixText: '원',
            ),
          ),
          label('목록'),
          Card(
            child: Column(
              children: [
                const ListTile(
                  leading: Icon(Icons.event_outlined),
                  title: Text('팀 회의'),
                  subtitle: Text('오늘 10:00–11:00 · 공대 3호관'),
                  trailing: Text('D-0'),
                ),
                const Divider(height: 1),
                const ListTile(
                  leading: Icon(Icons.savings_outlined),
                  title: Text('여름 여행 자금'),
                  subtitle: Text('35% · 35만 / 100만 원'),
                  trailing: Icon(Icons.chevron_right),
                ),
                const Divider(height: 1),
                SwitchListTile(
                  value: true,
                  onChanged: (_) {},
                  title: const Text('자동 백업'),
                  subtitle: const Text('매일 새벽 3시'),
                ),
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: 0,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: '홈'),
          NavigationDestination(
            icon: Icon(Icons.calendar_month_outlined),
            label: '캘린더',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            label: '가계부',
          ),
          NavigationDestination(icon: Icon(Icons.flag_outlined), label: '목표'),
        ],
      ),
    );
  }
}

/// 테마 글자 역할 한눈에 — 역할 이름·크기·굵기·자간을 함께 적는다.
class _TypeScale extends StatelessWidget {
  const _TypeScale();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final roles = <String, TextStyle?>{
      'headlineSmall': t.headlineSmall,
      'titleLarge': t.titleLarge,
      'titleMedium': t.titleMedium,
      'titleSmall': t.titleSmall,
      'bodyLarge': t.bodyLarge,
      'bodyMedium': t.bodyMedium,
      'bodySmall': t.bodySmall,
      'labelLarge': t.labelLarge,
      'labelMedium': t.labelMedium,
      'labelSmall': t.labelSmall,
    };
    final muted = TextStyle(
      fontSize: 11,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
    );
    return Scaffold(
      appBar: AppBar(title: const Text('글자 역할')),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        children: [
          for (final MapEntry(:key, :value) in roles.entries)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '$key ${value?.fontSize?.toStringAsFixed(0)} · '
                    '${value?.fontWeight ?? '굵기 상속'} · '
                    '자간 ${value?.letterSpacing?.toStringAsFixed(2) ?? '-'}',
                    style: muted,
                  ),
                  Text('오늘 할 일 3개 · 12,300원 Daily', style: value),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// 수입 수정 장면 — 저장은 하지 않고, 저축 배분은 50,000원이 들어가 있던 것으로 친다.
class _ShotExpenses extends ExpensesRepository {
  @override
  Future<void> updateIncome(
    int id, {
    double? amount,
    String? category,
    bool clearCategory = false,
    String? date,
    String? memo,
    bool clearMemo = false,
  }) async {}
}

/// 일정 폼 장면 — 배운 길이가 없다(기기 DB 를 열지 않는다).
class _ShotNoLengths extends EventDurationLearning {
  const _ShotNoLengths();

  @override
  Future<bool> isEnabled() async => true;

  @override
  Future<EventLengths> learned() async => const EventLengths();
}

/// 일정 간편 입력 장면 — 자주 쓰는 제목 셋(기기 DB 를 열지 않는다).
class _ShotTitles extends EventTitlesLearning {
  const _ShotTitles();

  static const _titles = ['팀 회의', '헬스', '치과'];

  @override
  Future<List<String>> learned() async => _titles;

  @override
  Future<List<String>> frequent() async => _titles;
}

/// 마이크 장면 — 듣는 중인 척하며 부분 결과를 넣는다.
class _ShotVoice implements VoiceInput {
  StreamController<VoiceTranscript>? _session;

  @override
  Future<bool> available() async => true;

  @override
  Stream<VoiceTranscript> listen({required String localeId}) {
    final s = StreamController<VoiceTranscript>();
    _session = s;
    return s.stream;
  }

  void partial(String text) =>
      _session?.add(VoiceTranscript(text, isFinal: false));

  @override
  Future<void> stop() async {}

  @override
  Future<void> cancel() async {
    await _session?.close();
    _session = null;
  }
}

/// 목표별 할 일을 메모리에서 읽는다 — 삭제 확인이 함께 지울 할 일 수를 센다.
class _ShotGoalTasks extends TasksRepository {
  _ShotGoalTasks(this.byGoal);

  final Map<int, List<Map<String, dynamic>>> byGoal;

  @override
  Future<List<Map<String, dynamic>>> getTasksByGoal(int goalId) async =>
      byGoal[goalId] ?? const [];
}

class _ShotSaving extends SavingService {
  static const _deposit = SavingDeposit(
    goalId: 1,
    added: 50000,
    statusBefore: 'active',
    statusAfter: 'active',
  );

  @override
  Future<SavingReceipt?> receiptOf(int incomeId) async =>
      const SavingReceipt([_deposit]);

  @override
  Future<({SavingReceipt before, SavingReceipt? after})?> reallocateIncome(
    int incomeId,
    double amount,
  ) async => (
    before: const SavingReceipt([_deposit]),
    after: SavingReceipt([
      SavingDeposit(
        goalId: 1,
        added: amount,
        statusBefore: 'active',
        statusAfter: 'active',
      ),
    ]),
  );
}

void main() {
  final today = DateTime.now();
  final month = ym(today);
  // 이번 달 n일(오늘을 넘지 않게) — 미래 날짜 내역은 만들지 않는다.
  String day(int n) =>
      ymd(DateTime(today.year, today.month, math.min(n, today.day)));
  String monthAgo(int k, int n) =>
      ymd(DateTime(today.year, today.month - k, n));

  Map<String, dynamic> exp(
    int id,
    String date,
    int amount,
    String category,
    String merchant,
  ) => {
    'id': id,
    'date': date,
    'amount': amount,
    'category': category,
    'merchant': merchant,
    'created_at': '$date 12:${(id % 60).toString().padLeft(2, '0')}:00',
  };

  final expenses = <String, List<Map<String, dynamic>>>{
    month: [
      exp(1, day(1), 120000, '주거', '아파트 관리비'),
      exp(2, day(2), 9000, '식비', '김밥천국'),
      exp(3, day(3), 4500, '카페', '스타벅스'),
      exp(4, day(3), 1450, '교통', '지하철'),
      exp(5, day(4), 59000, '쇼핑', '무신사'),
      exp(6, day(5), 32000, '식비', '배달의민족'),
      exp(7, day(6), 15000, '문화', 'CGV'),
      exp(8, day(7), 55000, '통신', '휴대폰 요금'),
      exp(9, day(8), 6200, '카페', '투썸플레이스'),
      exp(10, day(9), 18000, '식비', '이마트'),
      exp(11, day(10), 12300, '교통', '택시'),
      exp(12, day(10), 8000, '의료', '약국'),
    ],
    // 월별 추이·전월 대비 줄이 비지 않게 지난 두 달도 조금 둔다.
    ym(DateTime(today.year, today.month - 1)): [
      exp(21, monthAgo(1, 3), 120000, '주거', '아파트 관리비'),
      exp(22, monthAgo(1, 9), 48000, '식비', '배달의민족'),
      exp(23, monthAgo(1, 15), 89000, '쇼핑', '무신사'),
      exp(24, monthAgo(1, 22), 55000, '통신', '휴대폰 요금'),
    ],
    ym(DateTime(today.year, today.month - 2)): [
      exp(31, monthAgo(2, 3), 120000, '주거', '아파트 관리비'),
      exp(32, monthAgo(2, 18), 64000, '식비', '이마트'),
    ],
  };
  final incomes = <String, List<Map<String, dynamic>>>{
    month: [
      {
        'id': 1,
        'amount': 3000000,
        'category': '월급',
        'date': day(25),
        'created_at': '${day(25)} 08:00:00',
      },
      {
        'id': 2,
        'amount': 50000,
        'category': '용돈',
        'date': day(5),
        'memo': '할머니 용돈',
        'created_at': '${day(5)} 18:00:00',
      },
    ],
    ym(DateTime(today.year, today.month - 1)): [
      {
        'id': 11,
        'amount': 3000000,
        'category': '월급',
        'date': monthAgo(1, 25),
        'created_at': '${monthAgo(1, 25)} 08:00:00',
      },
    ],
  };

  if (_en) {
    for (final list in [...expenses.values, ...incomes.values]) {
      for (final e in list) {
        for (final k in ['category', 'merchant', 'memo']) {
          e[k] = _tv(e[k]);
        }
      }
    }
  }

  final ledgerOverrides = <Override>[
    expensesProvider.overrideWith((ref, m) async => expenses[m] ?? []),
    incomesProvider.overrideWith((ref, m) async => incomes[m] ?? []),
    budgetsProvider.overrideWith((ref) async => []),
  ];

  final tomorrow = ymd(today.add(const Duration(days: 1)));
  final events = <Map<String, dynamic>>[
    {
      'id': 1,
      'date': ymd(today),
      'time': '10:00',
      'end_time': '11:00',
      'title': '팀 회의',
    },
    {'id': 2, 'date': ymd(today), 'time': null, 'title': '엄마 생신'},
    {
      'id': 3,
      'date': ymd(today),
      'time': '19:00',
      'end_time': '21:00',
      'title': '저녁 약속',
    },
    {'id': 4, 'date': tomorrow, 'time': '14:30', 'title': '치과 예약'},
    {'id': 5, 'date': day(3), 'time': '09:00', 'title': '중간고사'},
    {'id': 6, 'date': day(7), 'time': '13:00', 'title': '스터디'},
  ];
  for (final e in events) {
    e['title'] = _tv(e['title']);
  }

  // 홈·목표 — 프로젝트(밀린 일 1건)·습관(4일 연속)·저축 목표 셋.
  String rel(int days) => ymd(today.add(Duration(days: days)));
  final goals = <Map<String, dynamic>>[
    {
      'id': 1,
      'title': '졸업 프로젝트 앱 출시',
      'type': 'project',
      'status': 'in_progress',
      'progress': 45,
      'deadline': rel(40),
      'created_at': '${rel(-20)}T09:00:00',
    },
    {
      'id': 2,
      'title': '매일 30분 운동',
      'type': 'habit',
      'status': 'in_progress',
      'progress': 60,
      'deadline': null,
      'created_at': '${rel(-30)}T09:00:00',
    },
    {
      'id': 3,
      'title': '여름 여행 자금 100만 원',
      'type': 'saving',
      'status': 'in_progress',
      'progress': 35,
      'deadline': rel(90),
      'target_value': 1000000,
      'current_value': 350000,
      'created_at': '${rel(-40)}T09:00:00',
    },
  ];
  Map<String, dynamic> task(
    int id,
    int goalId,
    String title,
    int days, {
    bool done = false,
  }) => {
    'id': id,
    'goal_id': goalId,
    'title': title,
    'scheduled_date': rel(days),
    'is_done': done ? 1 : 0,
    'completed_at': done ? '${rel(days)}T20:00:00' : null,
    'goal_title': goals.firstWhere((g) => g['id'] == goalId)['title'],
  };
  final tasks = <int, List<Map<String, dynamic>>>{
    1: [
      task(11, 1, '사용자 인터뷰 정리', -2),
      task(12, 1, '홈 화면 디자인 리뷰', 0),
      task(13, 1, '중간 발표 자료 만들기', 2),
      task(14, 1, '베타 테스트 참가자 모집', 5),
      task(15, 1, '요구사항 정의서 작성', -6, done: true),
    ],
    2: [
      for (var d = -4; d <= -1; d++)
        task(20 + d + 5, 2, '30분 걷기·스트레칭', d, done: true),
      task(26, 2, '30분 걷기·스트레칭', 0),
      task(27, 2, '30분 걷기·스트레칭', 1),
    ],
    3: [task(31, 3, '이번 달 20만 원 저축', 12)],
  };
  final homeOverrides = <Override>[
    activeGoalsProvider.overrideWith((ref) async => goals),
    tasksProvider.overrideWith((ref, id) async => tasks[id] ?? []),
    overdueTasksProvider.overrideWith(
      (ref) async => [
        for (final l in tasks.values)
          for (final t in l)
            if (t['is_done'] == 0 &&
                (t['scheduled_date'] as String).compareTo(ymd(today)) < 0)
              t,
      ],
    ),
    todayTasksProvider.overrideWith(
      (ref) async => [
        for (final l in tasks.values)
          for (final t in l)
            if (t['is_done'] == 0 && t['scheduled_date'] == ymd(today)) t,
      ],
    ),
    todayDoneCountProvider.overrideWith((ref) async => 1),
    todayEventsProvider.overrideWith(
      (ref) async => [
        for (final e in events)
          if (e['date'] == ymd(today)) e,
      ],
    ),
    latestMoodProvider.overrideWith(
      (ref) async => {
        'id': 1,
        'mood_level': 4,
        'recorded_at': '${ymd(today)} 08:30:00',
      },
    ),
    rewardStatsProvider.overrideWith(
      (ref) async => const RewardStats(doneTasks: 37, completedGoals: 2),
    ),
    unreadNudgeCountProvider.overrideWith((ref) async => 2),
  ];

  setUpAll(() async {
    if (!_on) return;
    // 번들된 굵기를 모두(앱 pubspec 과 같은 파일들) — 굵기가 늘면 저절로 따라온다.
    await _loadFont('Pretendard', [
      for (final f in Directory('assets/fonts').listSync())
        if (f.path.endsWith('.otf') && f.path.contains('Pretendard-')) f.path,
    ]);
    await _loadFont('MaterialIcons', [_materialIcons]);
    if (File(_emojiFont).existsSync()) {
      await _loadFont('NotoColorEmoji', [_emojiFont]);
    }
    Directory(_dir).createSync(recursive: true);
    // 골든을 UI_SHOTS_DIR 에 쓴다(기준 경로는 그 폴더 안의 가상 파일).
    goldenFileComparator = LocalFileComparator(
      Uri.file('$_dir/ui_shots_test.dart'),
    );
  });

  setUp(() => SharedPreferences.setMockInitialValues({}));

  /// 논리 크기 w×h, 기기 배율 2 — PNG 는 물리 픽셀(2배)로 나온다.
  void size(WidgetTester tester, double w, double h) {
    tester.view.physicalSize = Size(w * 2, h * 2);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);
  }

  /// 그림자를 실제처럼 그린다(테스트 기본값은 그림자 대신 테두리).
  Future<void> shot(WidgetTester tester, String name) async {
    debugDisableShadows = false;
    try {
      await tester.pump();
      await expectLater(
        find.byType(ProviderScope),
        matchesGoldenFile('$name.png'),
      );
    } finally {
      debugDisableShadows = true;
    }
  }

  ScrollableState mainScroll(WidgetTester tester) => tester.state(
    find
        .byWidgetPredicate(
          (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
        )
        .first,
  );

  /// 뷰 전환 버튼을 눌러 고른 뒤 맨 위로 돌아간다(이전 화면은 버튼이 아래에 있어 먼저
  /// 보이게 스크롤한다). 좁은 칸에서 라벨이 없으면 아이콘을 누른다.
  Future<void> pickView(
    WidgetTester tester,
    String label,
    IconData icon,
  ) async {
    var target = find.text(label);
    if (target.evaluate().isEmpty) target = find.byIcon(icon);
    await tester.ensureVisible(target.first);
    await tester.pumpAndSettle();
    await tester.tap(target.first);
    await tester.pumpAndSettle();
    mainScroll(tester).position.jumpTo(0);
    await tester.pumpAndSettle();
  }

  Future<void> ledger(
    WidgetTester tester, {
    bool dark = false,
    ThemePalette palette = ThemePalette.classic,
  }) async {
    await tester.pumpWidget(
      _app(
        const ExpensesScreen(),
        ledgerOverrides,
        dark: dark,
        palette: palette,
      ),
    );
    await tester.pumpAndSettle();
  }

  group('UI 캡처', () {
    for (final dark in [false, true]) {
      final theme = dark ? 'dark' : 'light';

      testWidgets('가계부 첫 화면 $theme 390', (tester) async {
        size(tester, 390, 844);
        await ledger(tester, dark: dark);
        await shot(tester, 'ledger_top_${theme}_390');
      });

      testWidgets('가계부 달력 뷰 $theme 390', (tester) async {
        size(tester, 390, 844);
        await ledger(tester, dark: dark);
        await pickView(tester, '달력', Icons.calendar_month_outlined);
        await shot(tester, 'ledger_calendar_view_${theme}_390');
      });
    }

    testWidgets('가계부 달력 뷰 light 360', (tester) async {
      size(tester, 360, 780);
      await ledger(tester);
      await pickView(tester, '달력', Icons.calendar_month_outlined);
      await shot(tester, 'ledger_calendar_view_light_360');
    });

    testWidgets('가계부 스크롤 후 뷰 전환 고정 light 390', (tester) async {
      size(tester, 390, 844);
      await ledger(tester);
      mainScroll(tester).position.jumpTo(600);
      await tester.pumpAndSettle();
      await shot(tester, 'ledger_scrolled_pinned_light_390');
    });

    testWidgets('가계부 주간 뷰 light 390', (tester) async {
      size(tester, 390, 844);
      await ledger(tester);
      await pickView(tester, '주간', Icons.bar_chart_outlined);
      await shot(tester, 'ledger_weekly_light_390');
    });

    testWidgets('캘린더 탭 light 390', (tester) async {
      size(tester, 390, 844);
      await tester.pumpWidget(
        _app(const CalendarScreen(), [
          calendarEventsProvider.overrideWith((ref) async => events),
        ]),
      );
      await tester.pumpAndSettle();
      await shot(tester, 'calendar_tab_light_390');
    });

    for (final dark in [false, true]) {
      final theme = dark ? 'dark' : 'light';
      testWidgets('홈 탭 $theme 390', (tester) async {
        size(tester, 390, 844);
        await tester.pumpWidget(
          _app(const HomeScreen(), homeOverrides, dark: dark),
        );
        await tester.pumpAndSettle();
        await shot(tester, 'home_${theme}_390');
      });
    }

    testWidgets('목표 탭 light 390', (tester) async {
      size(tester, 390, 844);
      await tester.pumpWidget(_app(const GoalsScreen(), homeOverrides));
      await tester.pumpAndSettle();
      await shot(tester, 'goals_light_390');
    });

    // 계정 칸은 Firebase 초기화가 실패해 '로그인 안 됨'으로 그려진다(실기기 비로그인과 같다).
    testWidgets('설정 화면 위쪽 light 390', (tester) async {
      size(tester, 390, 844);
      await tester.pumpWidget(
        _app(const SettingsScreen(), [
          packageInfoProvider.overrideWith(
            (ref) async => PackageInfo(
              appName: 'D-AI-LY',
              packageName: 'daily_app',
              version: '1.0.0',
              buildNumber: '1',
            ),
          ),
        ]),
      );
      await tester.pumpAndSettle();
      await shot(tester, 'settings_light_390');
    });

    // 설정 전체(문구·줄바꿈 확인용)와 기기 기록 지우기 확인 대화상자.
    testWidgets('설정 화면 전체·지우기 대화상자 light 390', (tester) async {
      // 아래쪽 시연용 데이터 칸이 DB 를 읽는다 — 메모리 DB 로.
      sqfliteFfiInit();
      databaseFactory = databaseFactoryFfi;
      await tester.runAsync(DatabaseHelper.resetForTest);
      Widget settings() => _app(const SettingsScreen(), [
        packageInfoProvider.overrideWith(
          (ref) async => PackageInfo(
            appName: 'D-AI-LY',
            packageName: 'daily_app',
            version: '1.0.0',
            buildNumber: '1',
          ),
        ),
      ]);
      size(tester, 390, 3000);
      await tester.pumpWidget(settings());
      await tester.pumpAndSettle();
      await shot(tester, 'settings_full_light_390');

      size(tester, 390, 844);
      await tester.pumpWidget(settings());
      await tester.pumpAndSettle();
      final wipe = find.text('기기 기록 모두 지우기');
      await tester.scrollUntilVisible(wipe, 300);
      await tester.tap(wipe);
      await tester.pumpAndSettle();
      await shot(tester, 'settings_wipe_dialog_light_390');
    });

    // 아래는 문장 말투·어절 줄바꿈 확인용 — 줄이 잘 넘어가는 360 폭으로 찍는다.
    // 빈 상태 넷(목표·알림·검색·무드).
    testWidgets('목표 탭 빈 상태 light 360', (tester) async {
      size(tester, 360, 780);
      await tester.pumpWidget(
        _app(const GoalsScreen(), [
          activeGoalsProvider.overrideWith((ref) async => []),
        ]),
      );
      await tester.pumpAndSettle();
      await shot(tester, 'goals_empty_light_360');
    });

    testWidgets('알림함 빈 상태 light 360', (tester) async {
      size(tester, 360, 780);
      await tester.pumpWidget(
        _app(const NudgeInboxScreen(), [
          nudgeLogProvider.overrideWith((ref) async => []),
        ]),
      );
      await tester.pumpAndSettle();
      await shot(tester, 'nudge_empty_light_360');
    });

    testWidgets('검색 빈 상태 light 360', (tester) async {
      size(tester, 360, 780);
      await tester.pumpWidget(_app(const SearchScreen(), const []));
      await tester.pumpAndSettle();
      await shot(tester, 'search_empty_light_360');
    });

    // 검색 결과 — 지출·수입이 섞여 나온다(메모 '할머니 추석 용돈'과 분류 '용돈').
    // 두 팔레트 × 라이트·다크.
    for (final (tag, dark, palette) in _fourThemes) {
      testWidgets('검색 결과 $tag', (tester) async {
        sqfliteFfiInit();
        databaseFactory = databaseFactoryFfi;
        await tester.runAsync(() async {
          await DatabaseHelper.resetForTest();
          final db = await DatabaseHelper.database;
          await db.insert('incomes', {
            'amount': 50000.0,
            'category': '용돈',
            'memo': '할머니 추석 용돈',
            'date': day(5),
          });
          await db.insert('incomes', {
            'amount': 30000.0,
            'category': '용돈',
            'date': monthAgo(1, 5),
          });
          await db.insert('expenses', {
            'amount': 12000.0,
            'merchant': '조카 용돈 봉투',
            'category': '경조사',
            'date': day(6),
          });
        });
        size(tester, 390, 600);
        await tester.pumpWidget(
          _app(const SearchScreen(), const [], dark: dark, palette: palette),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(() async {
          await tester.enterText(find.byType(TextField), '용돈');
          await Future<void>.delayed(const Duration(milliseconds: 300));
        });
        await tester.pumpAndSettle();
        await shot(tester, 'search_results_$tag');
      });
    }

    // 빈 상태 — 라이트·다크 360, 그리고 좁은 화면(320)·글자 2배에서 넘치지 않는지.
    for (final (theme, w, scale) in [
      ('light', 360.0, 1.0),
      ('dark', 360.0, 1.0),
      ('light', 320.0, 2.0),
    ]) {
      final tag =
          '${theme}_${w.toInt()}${scale == 1 ? '' : '_x${scale.toInt()}'}';
      testWidgets('무드 추이 기록 부족 $tag', (tester) async {
        size(tester, w, scale == 1 ? 780 : 640);
        await tester.pumpWidget(
          _app(
            const MoodTrendScreen(),
            [recentMoodsProvider.overrideWith((ref) async => [])],
            dark: theme == 'dark',
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        await shot(tester, 'mood_need_more_$tag');
      });
    }

    // 코치가 보낸 문장(서버 문장) 목록.
    testWidgets('알림함 코치 문장 light 360', (tester) async {
      size(tester, 360, 780);
      final nudges = [
        {
          'id': 1,
          'message':
              '졸업 프로젝트 앱 출시 목표를 사흘째 쉬고 있어요. 오늘은 사용자 인터뷰 정리 '
              '하나만 15분 해 볼까요?',
          'sent_at': '${ymd(today)}T09:00:00',
          'is_read': 0,
        },
        {
          'id': 2,
          'message': '매일 30분 운동, 나흘 연속 이어 가고 있어요. 오늘도 가볍게 걷기부터 시작해 봐요.',
          'sent_at': '${rel(-1)}T20:00:00.123',
          'is_read': 1,
        },
        {
          'id': 3,
          'message':
              '여름 여행 자금이 35%까지 모였어요. 이번 달 20만 원 저축은 월급날에 미리 '
              '옮겨 두면 잊지 않아요.',
          'sent_at': '${rel(-2)}T08:30:00',
          'is_read': 1,
        },
      ];
      await tester.pumpWidget(
        _app(const NudgeInboxScreen(), [
          nudgeLogProvider.overrideWith((ref) async => nudges),
        ]),
      );
      await tester.pumpAndSettle();
      await shot(tester, 'nudge_list_light_360');
    });

    // 주간 회고 — 서버 문장 카드 + 기기 기본 문장 카드, 그리고 빈 화면.
    testWidgets('주간 회고 light 360', (tester) async {
      size(tester, 360, 1000);
      final monday = mondayOf(today);
      final reports = [
        WeeklyReport(
          stats: WeeklyStats(
            weekStart: monday.subtract(const Duration(days: 7)),
            expenseTotal: 146500,
            expensePrev: 182400,
            tasksPlanned: 5,
            tasksDone: 3,
            eventsCount: 6,
            moodAvg: 3.6,
            moodCount: 5,
          ),
          summary:
              '수요일과 목요일에 일정이 몰려서 할 일 다섯 개 중 두 개를 미뤘어요. 지출은 '
              '지난주보다 줄었고, 기분은 주말로 갈수록 나아졌어요.',
          suggestion: '다음 주에는 수요일 오후를 비워 두고, 미룬 일 하나를 월요일 아침에 먼저 끝내 보세요.',
          source: 'llm',
          createdAt: monday,
        ),
        WeeklyReport(
          stats: WeeklyStats(
            weekStart: monday.subtract(const Duration(days: 14)),
            expenseTotal: 182400,
            expensePrev: 151000,
            topCategories: const [('식비', 72000)],
            tasksPlanned: 6,
            tasksDone: 4,
            eventsCount: 5,
            busiestWeekday: 3,
            moodAvg: 3.4,
            moodCount: 4,
          ),
          createdAt: monday.subtract(const Duration(days: 7)),
        ),
      ];
      await tester.pumpWidget(
        _app(const WeeklyReportScreen(), [
          weeklyReportsProvider.overrideWith((ref) async => reports),
        ]),
      );
      await tester.pumpAndSettle();
      await shot(tester, 'weekly_report_light_360');
    });

    for (final (theme, w, scale) in [
      ('light', 360.0, 1.0),
      ('dark', 360.0, 1.0),
      ('light', 320.0, 2.0),
    ]) {
      final tag =
          '${theme}_${w.toInt()}${scale == 1 ? '' : '_x${scale.toInt()}'}';
      testWidgets('주간 회고 빈 화면 $tag', (tester) async {
        size(tester, w, scale == 1 ? 780 : 640);
        await tester.pumpWidget(
          _app(
            const WeeklyReportScreen(),
            [weeklyReportsProvider.overrideWith((ref) async => [])],
            dark: theme == 'dark',
            textScale: scale,
          ),
        );
        await tester.pumpAndSettle();
        await shot(tester, 'weekly_report_empty_$tag');
      });
    }

    // 온보딩 — 문구가 바뀐 3·4쪽.
    testWidgets('온보딩 3·4쪽 light 360', (tester) async {
      size(tester, 360, 780);
      await tester.pumpWidget(_app(const OnboardingScreen(), const []));
      await tester.pumpAndSettle();
      for (final page in [2, 3]) {
        tester
            .widget<PageView>(find.byType(PageView))
            .controller!
            .jumpToPage(page);
        await tester.pumpAndSettle();
        await shot(tester, 'onboarding_p${page + 1}_light_360');
      }
    });

    // 캘린더 일정 삭제 확인 대화상자(제목이 길어 본문이 두 줄로 넘어가게).
    testWidgets('일정 삭제 대화상자 light 360', (tester) async {
      size(tester, 360, 780);
      await tester.pumpWidget(
        _app(const CalendarScreen(), [
          calendarEventsProvider.overrideWith((ref) async => events),
        ]),
      );
      await tester.pumpAndSettle();
      final screen = tester.element(find.byType(CalendarScreen));
      unawaited(
        deleteEventWithUndo(screen, {
          'id': 99,
          'date': ymd(today),
          'title': '졸업 프로젝트 중간 발표 최종 리허설',
        }),
      );
      await tester.pumpAndSettle();
      await shot(tester, 'calendar_delete_dialog_light_360');
    });

    // 오류 스낵바 — 두 줄로 넘어가는 긴 안내(오프라인 해석 실패).
    testWidgets('오류 스낵바 light 360', (tester) async {
      size(tester, 360, 780);
      await ledger(tester);
      final l = AppLocalizations.of(
        tester.element(find.byType(ExpensesScreen)),
      )!;
      // 스낵바는 뜰 때 그린 그림이 그대로 찍혀, 그때부터 그림자를 실제처럼 그린다
      // (꺼 두면 그림자 대신 굵은 검은 테두리가 남는다 — shot 이 끝에 되돌린다).
      debugDisableShadows = false;
      showAppSnack(
        tester.state<ScaffoldMessengerState>(find.byType(ScaffoldMessenger)),
        l.offlineFail,
        tone: SnackTone.error,
      );
      await tester.pumpAndSettle();
      await shot(tester, 'snack_offline_fail_light_360');
    });

    // 목록 견본까지 한 장에 들어가게 세로만 늘린다.
    testWidgets('M3 컴포넌트 견본 light 390', (tester) async {
      size(tester, 390, 1080);
      await tester.pumpWidget(_app(const _Components(), const []));
      await tester.pumpAndSettle();
      await shot(tester, 'components_light_390');
    });

    testWidgets('글자 역할 light 390', (tester) async {
      size(tester, 390, 844);
      await tester.pumpWidget(_app(const _TypeScale(), const []));
      await tester.pumpAndSettle();
      await shot(tester, 'type_scale_light_390');
    });

    // 코랄·모카 팔레트 — 위와 같은 화면을 팔레트만 바꿔 찍는다. 파일명은
    // <화면>_coral_<밝기>_<폭>. 디자인 검수 시트(sheet_coral_*.png)의 재료다.
    group('코랄·모카', () {
      const coral = ThemePalette.coralMocha;

      for (final dark in [false, true]) {
        final theme = dark ? 'dark' : 'light';
        testWidgets('홈 탭 coral $theme 390', (tester) async {
          size(tester, 390, 844);
          await tester.pumpWidget(
            _app(const HomeScreen(), homeOverrides, dark: dark, palette: coral),
          );
          await tester.pumpAndSettle();
          await shot(tester, 'home_coral_${theme}_390');
        });

        testWidgets('가계부 첫 화면 coral $theme 390', (tester) async {
          size(tester, 390, 844);
          await ledger(tester, dark: dark, palette: coral);
          await shot(tester, 'ledger_top_coral_${theme}_390');
        });
      }

      testWidgets('가계부 달력 뷰 coral light 390', (tester) async {
        size(tester, 390, 844);
        await ledger(tester, palette: coral);
        await pickView(tester, '달력', Icons.calendar_month_outlined);
        await shot(tester, 'ledger_calendar_view_coral_light_390');
      });

      testWidgets('가계부 주간 뷰 coral light 390', (tester) async {
        size(tester, 390, 844);
        await ledger(tester, palette: coral);
        await pickView(tester, '주간', Icons.bar_chart_outlined);
        await shot(tester, 'ledger_weekly_coral_light_390');
      });

      testWidgets('캘린더 탭 coral light 390', (tester) async {
        size(tester, 390, 844);
        await tester.pumpWidget(
          _app(const CalendarScreen(), [
            calendarEventsProvider.overrideWith((ref) async => events),
          ], palette: coral),
        );
        await tester.pumpAndSettle();
        await shot(tester, 'calendar_tab_coral_light_390');
      });

      testWidgets('목표 탭 coral light 390', (tester) async {
        size(tester, 390, 844);
        await tester.pumpWidget(
          _app(const GoalsScreen(), homeOverrides, palette: coral),
        );
        await tester.pumpAndSettle();
        await shot(tester, 'goals_coral_light_390');
      });

      // 저장값을 코랄로 두어 '테마 색' 줄의 선택 표시가 코랄·모카에 오게 한다.
      testWidgets('설정 화면 위쪽 coral light 390', (tester) async {
        SharedPreferences.setMockInitialValues({'theme_palette': 'coralMocha'});
        size(tester, 390, 844);
        await tester.pumpWidget(
          _app(const SettingsScreen(), [
            packageInfoProvider.overrideWith(
              (ref) async => PackageInfo(
                appName: 'D-AI-LY',
                packageName: 'daily_app',
                version: '1.0.0',
                buildNumber: '1',
              ),
            ),
          ], palette: coral),
        );
        await tester.pumpAndSettle();
        await shot(tester, 'settings_coral_light_390');
      });

      testWidgets('온보딩 3쪽 coral light 360', (tester) async {
        size(tester, 360, 780);
        await tester.pumpWidget(
          _app(const OnboardingScreen(), const [], palette: coral),
        );
        await tester.pumpAndSettle();
        tester
            .widget<PageView>(find.byType(PageView))
            .controller!
            .jumpToPage(2);
        await tester.pumpAndSettle();
        await shot(tester, 'onboarding_p3_coral_light_360');
      });

      testWidgets('M3 컴포넌트 견본 coral light 390', (tester) async {
        size(tester, 390, 1080);
        await tester.pumpWidget(
          _app(const _Components(), const [], palette: coral),
        );
        await tester.pumpAndSettle();
        await shot(tester, 'components_coral_light_390');
      });

      testWidgets('글자 역할 coral light 390', (tester) async {
        size(tester, 390, 844);
        await tester.pumpWidget(
          _app(const _TypeScale(), const [], palette: coral),
        );
        await tester.pumpAndSettle();
        await shot(tester, 'type_scale_coral_light_390');
      });

      testWidgets('일정 삭제 대화상자 coral light 360', (tester) async {
        size(tester, 360, 780);
        await tester.pumpWidget(
          _app(const CalendarScreen(), [
            calendarEventsProvider.overrideWith((ref) async => events),
          ], palette: coral),
        );
        await tester.pumpAndSettle();
        final screen = tester.element(find.byType(CalendarScreen));
        unawaited(
          deleteEventWithUndo(screen, {
            'id': 99,
            'date': ymd(today),
            'title': '졸업 프로젝트 중간 발표 최종 리허설',
          }),
        );
        await tester.pumpAndSettle();
        await shot(tester, 'calendar_delete_dialog_coral_light_360');
      });
    });

    // 간편 입력 — 가계부 위로 뜬 시트(분류 → 금액)와 분류 편집. 파일명은 quick_<장면>_<밝기>_<폭>.
    // 간편 입력이 없던 커밋에서 돌릴 때는 이 그룹과 그 import 셋을 지운다.
    group('간편 입력', () {
      final frequent = quickFrequentAmountsProvider.overrideWith(
        (ref, key) async => switch (key.name) {
          '카페' || 'Cafe' => [4500, 5000],
          '월급' => [3200000],
          _ => <int>[],
        },
      );

      Future<void> open(
        WidgetTester tester, {
        QuickMoneyKind kind = QuickMoneyKind.expense,
        bool dark = false,
        ThemePalette palette = ThemePalette.classic,
        double textScale = 1,
      }) async {
        await tester.pumpWidget(
          _app(
            const ExpensesScreen(),
            [
              ...ledgerOverrides,
              frequent,
              if (_en)
                quickCategoriesProvider.overrideWith(
                  (ref, kind) =>
                      _EnQuickCategories(ref.watch(appPrefsProvider), kind),
                ),
            ],
            dark: dark,
            palette: palette,
            textScale: textScale,
          ),
        );
        await tester.pumpAndSettle();
        unawaited(
          QuickMoneySheet.show(
            tester.element(find.byType(ExpensesScreen)),
            kind: kind,
          ),
        );
        await tester.pumpAndSettle();
      }

      Finder inSheet(Finder f) =>
          find.descendant(of: find.byType(QuickMoneySheet), matching: f);

      /// 분류를 고르고 숫자판으로 금액을 넣은 뒤 메모를 적는다(숫자판이 다시 펴지게 칸은 놓는다).
      Future<void> fill(
        WidgetTester tester,
        String category,
        List<String> keys, {
        String? memo,
      }) async {
        await tester.tap(inSheet(find.widgetWithText(InkWell, category)));
        await tester.pumpAndSettle();
        for (final k in keys) {
          // 좁은 화면·큰 글자에서는 숫자판이 굴러 내려가 있다.
          final key = inSheet(find.widgetWithText(InkWell, k));
          await tester.ensureVisible(key);
          await tester.pumpAndSettle();
          await tester.tap(key);
          await tester.pump();
        }
        if (memo != null) {
          await tester.enterText(inSheet(find.byType(TextField)), memo);
          FocusManager.instance.primaryFocus?.unfocus();
        }
        await tester.pumpAndSettle();
      }

      testWidgets('지출 1단계 light 390', (tester) async {
        size(tester, 390, 844);
        await open(tester);
        await shot(tester, 'quick_step1_expense_light_390');
      });

      testWidgets('지출 2단계 금액·메모 light 390', (tester) async {
        size(tester, 390, 844);
        await open(tester);
        await fill(tester, _t('카페'), ['4', '5', '00'], memo: _t('스타벅스'));
        await shot(tester, 'quick_step2_expense_light_390');
      });

      testWidgets('수입 1단계 light 390', (tester) async {
        size(tester, 390, 844);
        await open(tester, kind: QuickMoneyKind.income);
        await shot(tester, 'quick_step1_income_light_390');
      });

      testWidgets('수입 2단계 금액·메모 light 390', (tester) async {
        size(tester, 390, 844);
        await open(tester, kind: QuickMoneyKind.income);
        await fill(tester, '월급', ['3', '2', '00', '00', '0'], memo: '10월 월급');
        await shot(tester, 'quick_step2_income_light_390');
      });

      testWidgets('분류 편집 light 390', (tester) async {
        size(tester, 390, 1400);
        await open(tester);
        await tester.tap(find.byTooltip('분류 편집'));
        await tester.pumpAndSettle();
        await shot(tester, 'quick_categories_light_390');
      });

      testWidgets('지출 2단계 coral dark 390', (tester) async {
        size(tester, 390, 844);
        await open(tester, dark: true, palette: ThemePalette.coralMocha);
        await fill(tester, '식비', ['1', '2', '00', '0'], memo: '김밥천국');
        await shot(tester, 'quick_step2_coral_dark_390');
      });

      testWidgets('지출 2단계 light 320 글자 2배', (tester) async {
        size(tester, 320, 640);
        await open(tester, textScale: 2);
        await fill(tester, '생활용품', ['5']);
        await shot(tester, 'quick_step2_expense_light_320_x2');
      });
    });

    // 배운 것 — 시연용 데이터(메모리 DB)로 'D-AI-LY가 배운 것' 화면과 학습이 보이는 자리들.
    // 시간대 제안은 오늘 12시 반으로 고정한다. 파일명은 learned_<장면>_<밝기>_<폭>.
    // 학습 기능이 없던 커밋에서 돌릴 때는 이 그룹과 그 import 들을 지운다.
    group('배운 것', () {
      final lunch = DateTime(today.year, today.month, today.day, 12, 30);
      final atLunch = timePatternLearningProvider.overrideWith(
        (ref) => TimePatternLearning(
          records: const SuggestionRecords(),
          clock: () => lunch,
          onChanged: () => ref.read(suggestionRevisionProvider.notifier).bump(),
        ),
      );
      final favorites = <String, Object>{
        FavoritesStore.favoritesKey: jsonEncode([
          const Favorite.text('커피 4500').toJson(),
          const Favorite.quick(
            money: QuickMoneyKind.expense,
            categoryId: 'meal',
            memo: '김밥천국',
            amount: 9000,
          ).toJson(),
        ]),
      };

      /// 시연용 데이터를 넣은 메모리 DB. [extras] 는 그 장면만의 기록(오전·오후 정정 등).
      Future<void> seed(
        WidgetTester tester, {
        Map<String, Object> prefs = const {},
        bool ampm = false,
      }) async {
        SharedPreferences.setMockInitialValues(prefs);
        sqfliteFfiInit();
        databaseFactory = databaseFactoryFfi;
        await tester.runAsync(() async {
          await DatabaseHelper.resetForTest();
          await const DemoSeedService().seed(
            now: DateTime(today.year, today.month, today.day, 8),
          );
          if (!ampm) return;
          final db = await DatabaseHelper.database;
          for (final (hour, to, back) in const [
            (8, 'pm', 3),
            (8, 'pm', 9),
            (9, 'am', 12),
          ]) {
            await db.insert('interaction_log', {
              'session_id': 's-shot',
              'occurred_at': today
                  .subtract(Duration(days: back))
                  .toUtc()
                  .toIso8601String(),
              'input_text': '$hour시 약속',
              'source': ampmCorrectionSource,
              'functions_json': jsonEncode([
                {
                  'name': 'ampm_correction',
                  'arguments': {'kind': 'calendar', 'hour': hour, 'to': to},
                },
              ]),
            });
          }
        });
      }

      /// DB 를 읽는 화면 — 진짜 비동기를 몇 번 돌려 읽기가 끝난 뒤 그린다.
      Future<void> settle(WidgetTester tester) async {
        for (var i = 0; i < 12; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump(const Duration(milliseconds: 50));
        }
        await tester.pumpAndSettle();
      }

      for (final (tag, w, h, dark, palette, scale, withExtras) in [
        ('light_390', 390.0, 3600.0, false, ThemePalette.classic, 1.0, true),
        (
          'coral_dark_390',
          390.0,
          3200.0,
          true,
          ThemePalette.coralMocha,
          1.0,
          false,
        ),
        ('light_320_x2', 320.0, 7600.0, false, ThemePalette.classic, 2.0, true),
      ]) {
        testWidgets('배운 것 화면 $tag', (tester) async {
          // 코랄 다크는 즐겨찾기·오전·오후가 비어 있고(빈 문구), 반복 찾기를 꺼 둔 모습.
          await seed(
            tester,
            prefs: withExtras
                ? favorites
                : {'learning.recurring_detect.enabled': false},
            ampm: withExtras,
          );
          size(tester, w, h);
          await tester.pumpWidget(
            _app(
              const LearnedScreen(),
              const [],
              dark: dark,
              palette: palette,
              textScale: scale,
            ),
          );
          await settle(tester);
          await shot(tester, 'learned_screen_$tag');
        });
      }

      for (final (tag, w, h, scale) in [
        ('light_390', 390.0, 844.0, 1.0),
        ('light_320_x2', 320.0, 1100.0, 2.0),
      ]) {
        testWidgets('홈 시간대 제안 카드 $tag', (tester) async {
          await seed(tester);
          size(tester, w, h);
          await tester.pumpWidget(
            _app(const HomeScreen(), [
              ...homeOverrides,
              atLunch,
            ], textScale: scale),
          );
          await settle(tester);
          await shot(tester, 'learned_home_time_card_$tag');
        });
      }

      // 입력바 위에는 한 줄만 뜬다 — 복사한 문장이 있으면 그 줄, 없으면 시간대·즐겨찾기·최근
      // 입력 칩 줄. 둘을 따로 찍는다.
      for (final (scene, clip, dark, palette) in [
        ('chips_light_390', null, false, ThemePalette.classic),
        ('chips_coral_dark_390', null, true, ThemePalette.coralMocha),
        ('clipboard_light_390', '내일 7시 강남역 저녁', false, ThemePalette.classic),
      ]) {
        testWidgets('입력바 $scene', (tester) async {
          await seed(tester, prefs: favorites);
          ClipboardOfferController.minGap = Duration.zero;
          addTearDown(
            () => ClipboardOfferController.minGap = const Duration(seconds: 1),
          );
          tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            (call) async => switch (call.method) {
              'Clipboard.hasStrings' => {'value': clip != null},
              'Clipboard.getData' => clip == null ? null : {'text': clip},
              _ => null,
            },
          );
          addTearDown(
            () => tester.binding.defaultBinaryMessenger
                .setMockMethodCallHandler(SystemChannels.platform, null),
          );
          size(tester, 390, 844);
          await tester.pumpWidget(
            _app(
              const Scaffold(
                body: HomeScreen(),
                bottomNavigationBar: BottomInputBar(),
              ),
              [...homeOverrides, atLunch],
              dark: dark,
              palette: palette,
            ),
          );
          await settle(tester);
          await tester.tap(find.byType(TextField));
          await settle(tester);
          await shot(tester, 'learned_input_$scene');
        });
      }

      testWidgets('가계부 반복 등록 제안 light 390', (tester) async {
        await seed(tester);
        size(tester, 390, 844);
        await tester.pumpWidget(_app(const ExpensesScreen(), const []));
        await settle(tester);
        await shot(tester, 'learned_expenses_recurring_light_390');
      });

      for (final (tag, dark, palette) in [
        ('light_390', false, ThemePalette.classic),
        ('coral_dark_390', true, ThemePalette.coralMocha),
      ]) {
        testWidgets('간편 입력 2단계 메모 칩·배운 금액 버튼 $tag', (tester) async {
          await seed(tester);
          size(tester, 390, 844);
          await tester.pumpWidget(
            _app(
              const ExpensesScreen(),
              const [],
              dark: dark,
              palette: palette,
            ),
          );
          await settle(tester);
          unawaited(
            QuickMoneySheet.show(tester.element(find.byType(ExpensesScreen))),
          );
          await settle(tester);
          await tester.tap(
            find.descendant(
              of: find.byType(QuickMoneySheet),
              matching: find.widgetWithText(InkWell, '카페'),
            ),
          );
          await settle(tester);
          await shot(tester, 'learned_quick_step2_$tag');
        });
      }
    });

    // 편의성 — 가계부 줄을 길게 누른 시트, 지출·일정 폼의 칩. 두 팔레트 × 라이트·다크.
    // 파일명은 ease_<장면>_<팔레트·밝기>_<폭>.
    group('편의성', () {
      for (final (tag, dark, palette) in _fourThemes) {
        Future<void> money(WidgetTester tester) async {
          await tester.pumpWidget(
            _app(
              const ExpensesScreen(),
              ledgerOverrides,
              dark: dark,
              palette: palette,
            ),
          );
          await tester.pumpAndSettle();
        }

        testWidgets('가계부 줄 길게 누르기 $tag', (tester) async {
          size(tester, 390, 844);
          await money(tester);
          // 내역은 굴러야 만들어진다 — 첫 '스타벅스' 줄까지 내린다.
          await tester.scrollUntilVisible(
            find.text('스타벅스'),
            300,
            scrollable: find
                .byWidgetPredicate(
                  (w) =>
                      w is Scrollable && w.axisDirection == AxisDirection.down,
                )
                .first,
          );
          await tester.pumpAndSettle();
          await tester.longPress(find.text('스타벅스').first);
          await tester.pumpAndSettle();
          await shot(tester, 'ease_row_sheet_$tag');
        });

        testWidgets('지출 폼 분류·날짜 칩 $tag', (tester) async {
          size(tester, 390, 844);
          await money(tester);
          unawaited(
            ExpenseFormSheet.show(
              tester.element(find.byType(ExpensesScreen)),
              month,
            ),
          );
          await tester.pumpAndSettle();
          await shot(tester, 'ease_expense_form_$tag');
        });

        testWidgets('일정 폼 날짜·길이 칩 $tag', (tester) async {
          size(tester, 390, 844);
          await tester.pumpWidget(
            _app(
              const Scaffold(),
              [
                eventDurationLearningProvider.overrideWithValue(
                  const _ShotNoLengths(),
                ),
              ],
              dark: dark,
              palette: palette,
            ),
          );
          await tester.pumpAndSettle();
          unawaited(
            EventFormSheet.show(
              tester.element(find.byType(Scaffold)),
              initialDate: today,
              initialTime: const TimeOfDay(hour: 15, minute: 0),
            ),
          );
          await tester.pumpAndSettle();
          await shot(tester, 'ease_event_form_$tag');
        });
      }

      // 길게 누르기 시트 셋 — 좁은 화면(320)·글자 2배에서 줄이 잘리거나 넘치지 않는지,
      // 두 팔레트 × 라이트·다크로.
      Finder downScrollable() => find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .first;

      for (final (tag, dark, palette) in _fourThemes) {
        final t = tag.replaceFirst('_390', '_320_x2');

        testWidgets('가계부 줄 길게 누르기 $t', (tester) async {
          size(tester, 320, 640);
          await tester.pumpWidget(
            _app(
              const ExpensesScreen(),
              ledgerOverrides,
              dark: dark,
              palette: palette,
              textScale: 2,
            ),
          );
          await tester.pumpAndSettle();
          await tester.scrollUntilVisible(
            find.text('스타벅스'),
            300,
            scrollable: downScrollable(),
          );
          await tester.pumpAndSettle();
          await tester.longPress(find.text('스타벅스').first);
          await tester.pumpAndSettle();
          await shot(tester, 'ease_row_sheet_$t');
        });

        testWidgets('할 일 길게 누르기 $t', (tester) async {
          size(tester, 320, 640);
          await tester.pumpWidget(
            _app(
              const GoalsScreen(),
              homeOverrides,
              dark: dark,
              palette: palette,
              textScale: 2,
            ),
          );
          await tester.pumpAndSettle();
          // 밀린 할 일 — 완료·오늘로 옮기기·삭제 세 줄이 다 뜬다.
          await tester.scrollUntilVisible(
            find.text('사용자 인터뷰 정리'),
            300,
            scrollable: downScrollable(),
          );
          await tester.pumpAndSettle();
          await tester.longPress(find.text('사용자 인터뷰 정리').first);
          await tester.pumpAndSettle();
          await shot(tester, 'ease_task_sheet_$t');
        });

        testWidgets('일정 길게 누르기 $t', (tester) async {
          SharedPreferences.setMockInitialValues({'view_calendar': 'list'});
          size(tester, 320, 640);
          await tester.pumpWidget(
            _app(
              const CalendarScreen(),
              [calendarEventsProvider.overrideWith((ref) async => events)],
              dark: dark,
              palette: palette,
              textScale: 2,
            ),
          );
          await tester.pumpAndSettle();
          await tester.longPress(find.text('팀 회의').first);
          await tester.pumpAndSettle();
          await shot(tester, 'ease_event_sheet_$t');
        });
      }
    });

    // 새 입력 방법 — 일정 간편 입력 1·2단계, 자주 쓰는 기록 타일과 행 밀기, 마이크 듣는 중.
    // 파일명은 entry_<장면>_<팔레트·밝기>_<폭>.
    group('새 입력 방법', () {
      final titleOverrides = <Override>[
        eventTitlesLearningProvider.overrideWithValue(const _ShotTitles()),
        eventDurationLearningProvider.overrideWithValue(const _ShotNoLengths()),
      ];
      Future<void> openQuickEvent(
        WidgetTester tester, {
        bool dark = false,
        ThemePalette palette = ThemePalette.classic,
        double textScale = 1,
      }) async {
        await tester.pumpWidget(
          _app(
            const Scaffold(),
            titleOverrides,
            dark: dark,
            palette: palette,
            textScale: textScale,
          ),
        );
        await tester.pumpAndSettle();
        unawaited(QuickEventSheet.show(tester.element(find.byType(Scaffold))));
        await tester.pumpAndSettle();
      }

      // 2단계: '회의' 타일 → 내일 → 오후 2시.
      Future<void> toStep2(WidgetTester tester) async {
        await tester.tap(find.text('회의'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('내일'));
        await tester.pumpAndSettle();
        // 큰 글자에서는 시각 칩이 접힌 아래에 있다 — 보이게 굴린 뒤 누른다.
        final two = find.widgetWithText(ChoiceChip, '2');
        await tester.ensureVisible(two);
        await tester.pumpAndSettle();
        await tester.tap(two);
        await tester.pumpAndSettle();
      }

      for (final (tag, dark, palette) in [
        ('light_390', false, ThemePalette.classic),
        ('coral_dark_390', true, ThemePalette.coralMocha),
      ]) {
        testWidgets('일정 간편 입력 1단계 $tag', (tester) async {
          size(tester, 390, 844);
          await openQuickEvent(tester, dark: dark, palette: palette);
          await shot(tester, 'entry_event_step1_$tag');
        });
      }

      for (final (tag, dark, palette) in _fourThemes) {
        testWidgets('일정 간편 입력 2단계 $tag', (tester) async {
          size(tester, 390, 844);
          await openQuickEvent(tester, dark: dark, palette: palette);
          await toStep2(tester);
          await shot(tester, 'entry_event_step2_$tag');
        });
      }

      testWidgets('일정 간편 입력 2단계 light 320 x2', (tester) async {
        size(tester, 320, 640);
        await openQuickEvent(tester, textScale: 2);
        await toStep2(tester);
        await shot(tester, 'entry_event_step2_light_320_x2');
      });

      final combos = [
        FrequentCombo(
          kind: QuickMoneyKind.expense,
          category: '교통',
          note: _t('지하철'),
          amount: 1450,
          count: 12,
          lastDate: day(6),
        ),
        FrequentCombo(
          kind: QuickMoneyKind.expense,
          category: '카페',
          note: _t('스타벅스'),
          amount: 4500,
          count: 6,
          lastDate: day(5),
        ),
        FrequentCombo(
          kind: QuickMoneyKind.expense,
          category: '식비',
          note: _t('김밥천국'),
          amount: 9000,
          count: 4,
          lastDate: day(2),
        ),
        FrequentCombo(
          kind: QuickMoneyKind.expense,
          category: '배달',
          note: _t('배달의민족'),
          amount: 32000,
          count: 2,
          lastDate: day(5),
        ),
      ];
      Future<void> ledgerWithTiles(
        WidgetTester tester, {
        bool dark = false,
        ThemePalette palette = ThemePalette.classic,
      }) async {
        await tester.pumpWidget(
          _app(
            const ExpensesScreen(),
            [
              ...ledgerOverrides,
              frequentMoneyProvider.overrideWith((ref) async => combos),
            ],
            dark: dark,
            palette: palette,
          ),
        );
        await tester.pumpAndSettle();
        // 타일 줄은 내역 목록 머리에 있다 — 거기까지 내린다.
        await tester.scrollUntilVisible(
          find.text(_en ? 'Frequent entries' : '자주 쓰는 기록'),
          200,
          scrollable: find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first,
        );
        await tester.pumpAndSettle();
      }

      for (final (tag, dark, palette) in [
        ('light_390', false, ThemePalette.classic),
        ('dark_390', true, ThemePalette.classic),
      ]) {
        testWidgets('가계부 자주 쓰는 기록 타일 $tag', (tester) async {
          size(tester, 390, 844);
          await ledgerWithTiles(tester, dark: dark, palette: palette);
          await shot(tester, 'entry_frequent_tiles_$tag');
        });
      }

      testWidgets('가계부 행 밀기 light 390', (tester) async {
        size(tester, 390, 844);
        await ledgerWithTiles(tester);
        // 타일 줄의 '스타벅스'가 아니라 내역 줄(ListTile)을 찾는다.
        final row = find.widgetWithText(ListTile, '스타벅스');
        await tester.scrollUntilVisible(
          row,
          200,
          scrollable: find
              .byWidgetPredicate(
                (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
              )
              .first,
        );
        await tester.pumpAndSettle();
        // 왼쪽으로 반쯤 민 채로 — 뒤의 '삭제' 면이 보인다.
        // 첫 움직임은 제스처를 고르는 데 쓰이고 그다음부터 행이 따라온다.
        final g = await tester.startGesture(tester.getCenter(row));
        await g.moveBy(const Offset(-30, 0));
        await tester.pump();
        await g.moveBy(const Offset(-110, 0));
        await tester.pump(const Duration(milliseconds: 200));
        await shot(tester, 'entry_row_swipe_light_390');
        await g.up();
        await tester.pumpAndSettle();
      });

      for (final (tag, dark, palette) in [
        ('light_390', false, ThemePalette.classic),
        ('coral_dark_390', true, ThemePalette.coralMocha),
      ]) {
        testWidgets('입력바 마이크 듣는 중 $tag', (tester) async {
          final voice = _ShotVoice();
          size(tester, 390, 844);
          await tester.pumpWidget(
            _app(
              const Scaffold(
                body: HomeScreen(),
                bottomNavigationBar: BottomInputBar(),
              ),
              [...homeOverrides, voiceInputProvider.overrideWithValue(voice)],
              dark: dark,
              palette: palette,
            ),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byIcon(Icons.mic_none_rounded));
          await tester.pump();
          voice.partial('내일 7시 강남역에서 저녁');
          await tester.pump(const Duration(milliseconds: 300));
          await shot(tester, 'entry_voice_listening_$tag');
          await voice.cancel();
          await tester.pumpAndSettle();
        });
      }
    });

    // 앱 밖에서 들어오는 기록 — 결제 알림·기기 캘린더 설정, 기기 일정 겹쳐 보기, 공유한
    // 문장, 간편 입력 종류 칩. 파일명은 outside_<장면>_<팔레트·밝기>_<폭>.
    group('앱 밖 기록', () {
      const work = DeviceCalendarInfo(
        id: 'c1',
        name: '회사',
        color: 0xFF2962FF,
        isDefault: true,
        accountName: 'me@gmail.com',
      );
      const family = DeviceCalendarInfo(
        id: 'c2',
        name: '가족',
        color: 0xFFE91E63,
      );
      DateTime at(int h, [int m = 0]) =>
          DateTime(today.year, today.month, today.day, h, m);
      FakeDeviceCalendarGateway deviceCalendar() => FakeDeviceCalendarGateway(
        calendars: const [work, family],
        events: [
          DeviceEvent(
            id: 'e1',
            calendarId: 'c1',
            title: '분기 리뷰',
            start: at(14, 30),
            end: at(15, 30),
            description: '3층 회의실',
          ),
          DeviceEvent(
            id: 'e2',
            calendarId: 'c2',
            title: '엄마 병원 동행',
            start: at(17),
            end: at(18),
          ),
        ],
      );

      for (final (tag, dark, palette) in [
        ('light_390', false, ThemePalette.classic),
        ('coral_dark_390', true, ThemePalette.coralMocha),
      ]) {
        testWidgets('설정 결제 알림·기기 캘린더 $tag', (tester) async {
          SharedPreferences.setMockInitialValues({
            'payment_capture_enabled': true,
            'device_calendar_show': true,
            'device_calendar_ids': ['c1', 'c2'],
            'device_calendar_mirror': true,
            'device_calendar_mirror_id': 'c1',
          });
          size(tester, 390, 844);
          await tester.pumpWidget(
            _app(
              Scaffold(
                appBar: AppBar(title: const Text('설정')),
                body: ListView(
                  children: [
                    PaymentSettingsSection(
                      capture: PaymentCapture(gateway: FakePaymentGateway()),
                    ),
                    const DeviceCalendarSection(),
                  ],
                ),
              ),
              [
                deviceCalendarGatewayProvider.overrideWithValue(
                  deviceCalendar(),
                ),
              ],
              dark: dark,
              palette: palette,
            ),
          );
          await tester.pumpAndSettle();
          await shot(tester, 'outside_settings_$tag');
        });
      }

      Future<void> calendarWithDevice(
        WidgetTester tester,
        String view, {
        bool dark = false,
        ThemePalette palette = ThemePalette.classic,
      }) async {
        SharedPreferences.setMockInitialValues({
          'view_calendar': view,
          'device_calendar_show': true,
          'device_calendar_ids': ['c1', 'c2'],
        });
        size(tester, 390, 844);
        await tester.pumpWidget(
          _app(
            const CalendarScreen(),
            [
              calendarEventsProvider.overrideWith((ref) async => events),
              deviceCalendarGatewayProvider.overrideWithValue(deviceCalendar()),
              eventDurationLearningProvider.overrideWithValue(
                const _ShotNoLengths(),
              ),
            ],
            dark: dark,
            palette: palette,
          ),
        );
        await tester.pumpAndSettle();
      }

      for (final (tag, dark, palette) in [
        ('light_390', false, ThemePalette.classic),
        ('coral_dark_390', true, ThemePalette.coralMocha),
      ]) {
        testWidgets('캘린더 기기 일정 목록 $tag', (tester) async {
          await calendarWithDevice(
            tester,
            'list',
            dark: dark,
            palette: palette,
          );
          await shot(tester, 'outside_device_list_$tag');
        });
      }

      testWidgets('캘린더 기기 일정 주간 light 390', (tester) async {
        await calendarWithDevice(tester, 'week');
        await shot(tester, 'outside_device_week_light_390');
      });

      testWidgets('기기 일정 읽기 전용 시트 light 390', (tester) async {
        await calendarWithDevice(tester, 'list');
        await tester.tap(find.text('분기 리뷰').first);
        await tester.pumpAndSettle();
        await shot(tester, 'outside_device_sheet_light_390');
      });

      for (final (tag, dark, palette) in [
        ('light_390', false, ThemePalette.classic),
        ('coral_dark_390', true, ThemePalette.coralMocha),
      ]) {
        testWidgets('입력바 공유한 문장 $tag', (tester) async {
          size(tester, 390, 844);
          await tester.pumpWidget(
            _app(
              const Scaffold(
                body: HomeScreen(),
                bottomNavigationBar: BottomInputBar(),
              ),
              homeOverrides,
              dark: dark,
              palette: palette,
            ),
          );
          await tester.pumpAndSettle();
          ProviderScope.containerOf(
            tester.element(find.byType(BottomInputBar)),
          ).read(clipboardOfferProvider.notifier).offerShared('내일 7시 강남역에서 저녁');
          await tester.tap(find.byType(TextField));
          await tester.pumpAndSettle();
          await shot(tester, 'outside_share_offer_$tag');
        });
      }

      Future<void> openQuick(
        WidgetTester tester,
        QuickEntryKind kind, {
        bool dark = false,
        ThemePalette palette = ThemePalette.classic,
        double textScale = 1,
      }) async {
        await tester.pumpWidget(
          _app(
            const Scaffold(),
            [
              ...ledgerOverrides,
              eventDurationLearningProvider.overrideWithValue(
                const _ShotNoLengths(),
              ),
              eventTitlesLearningProvider.overrideWithValue(
                const _ShotTitles(),
              ),
            ],
            dark: dark,
            palette: palette,
            textScale: textScale,
          ),
        );
        await tester.pumpAndSettle();
        unawaited(openQuickEntry(tester.element(find.byType(Scaffold)), kind));
        await tester.pumpAndSettle();
      }

      testWidgets('간편 입력 종류 칩 가계부 light 390', (tester) async {
        size(tester, 390, 844);
        await openQuick(tester, QuickEntryKind.expense);
        await shot(tester, 'outside_kindbar_money_light_390');
      });

      testWidgets('간편 입력 종류 칩 일정 coral dark 390', (tester) async {
        size(tester, 390, 844);
        await openQuick(
          tester,
          QuickEntryKind.event,
          dark: true,
          palette: ThemePalette.coralMocha,
        );
        await shot(tester, 'outside_kindbar_event_coral_dark_390');
      });

      testWidgets('간편 입력 종류 칩 가계부 light 320 x2', (tester) async {
        size(tester, 320, 640);
        await openQuick(tester, QuickEntryKind.expense, textScale: 2);
        await shot(tester, 'outside_kindbar_money_light_320_x2');
      });
    });

    // 수입 수정 — 저축 목표에 배분된 수입의 수정 시트(금액 칸 아래 안내)와 저장 뒤 알림.
    // 파일명은 income_edit_<장면>_<밝기>_<폭>.
    // 목표 삭제와 알람 실패 — 목표 길게 누르기 시트, 삭제 확인(함께 지울 할 일 수), 목표 상세의
    // 포기·삭제·재조정, 알람을 맞추지 못했을 때의 결과 줄. 파일명은 goaldel_<장면>_<팔레트·밝기>_<폭>.
    group('목표 삭제·알람 실패', () {
      List<Override> overrides() => [
        ...homeOverrides,
        tasksRepositoryProvider.overrideWithValue(_ShotGoalTasks(tasks)),
      ];

      Future<void> goals(
        WidgetTester tester, {
        bool dark = false,
        ThemePalette palette = ThemePalette.classic,
        double textScale = 1,
      }) async {
        await tester.pumpWidget(
          _app(
            const GoalsScreen(),
            overrides(),
            dark: dark,
            palette: palette,
            textScale: textScale,
          ),
        );
        await tester.pumpAndSettle();
      }

      for (final (tag, dark, palette) in _fourThemes) {
        final t = tag.replaceFirst('390', '320_x2');

        testWidgets('목표 길게 누르기 $t', (tester) async {
          size(tester, 320, 640);
          await goals(tester, dark: dark, palette: palette, textScale: 2);
          await tester.longPress(find.text(keepAll('졸업 프로젝트 앱 출시')).first);
          await tester.pumpAndSettle();
          await shot(tester, 'goaldel_sheet_$t');
        });

        testWidgets('목표 삭제 확인 $t', (tester) async {
          size(tester, 320, 640);
          await goals(tester, dark: dark, palette: palette, textScale: 2);
          await tester.longPress(find.text(keepAll('졸업 프로젝트 앱 출시')).first);
          await tester.pumpAndSettle();
          await tester.tap(
            find.descendant(
              of: find.byType(BottomSheet),
              matching: find.text('삭제'),
            ),
          );
          await tester.pumpAndSettle();
          await shot(tester, 'goaldel_confirm_$t');
        });
      }

      for (final (name, w, h, scale, dark) in [
        ('light_390', 390.0, 844.0, 1.0, false),
        ('dark_320_x2', 320.0, 640.0, 2.0, true),
      ]) {
        testWidgets('목표 상세 아래 버튼 $name', (tester) async {
          size(tester, w, h);
          await goals(tester, dark: dark, textScale: scale);
          await tester.tap(find.text(keepAll('매일 30분 운동')).first);
          await tester.pumpAndSettle();
          final delete = find.descendant(
            of: find.byType(GoalDetailSheet),
            matching: find.text('삭제'),
          );
          await tester.ensureVisible(delete);
          await tester.pumpAndSettle();
          await shot(tester, 'goaldel_detail_$name');
        });

        testWidgets('알람 맞출 수 없음 $name', (tester) async {
          size(tester, w, h);
          await tester.pumpWidget(
            _app(
              Scaffold(
                appBar: AppBar(title: const Text('D-AI-LY')),
                body: const SizedBox.expand(),
              ),
              const [],
              dark: dark,
              textScale: scale,
            ),
          );
          await tester.pumpAndSettle();
          final context = tester.element(find.byType(Scaffold));
          showAppSnack(
            ScaffoldMessenger.of(context),
            AppLocalizations.of(context)!.alarmUnavailable,
            tone: SnackTone.error,
            replace: true,
          );
          await tester.pumpAndSettle();
          await shot(tester, 'goaldel_alarm_snack_$name');
        });
      }
    });

    group('수입 수정', () {
      Future<void> open(
        WidgetTester tester, {
        bool dark = false,
        ThemePalette palette = ThemePalette.classic,
      }) async {
        await tester.pumpWidget(
          _app(
            const ExpensesScreen(),
            [
              ...ledgerOverrides,
              expensesRepositoryProvider.overrideWithValue(_ShotExpenses()),
              savingServiceProvider.overrideWithValue(_ShotSaving()),
            ],
            dark: dark,
            palette: palette,
          ),
        );
        await tester.pumpAndSettle();
        unawaited(
          IncomeFormSheet.show(
            tester.element(find.byType(ExpensesScreen)),
            month,
            income: incomes[month]![1],
          ),
        );
        await tester.pumpAndSettle();
      }

      Finder amountField() => find
          .descendant(
            of: find.byType(IncomeFormSheet),
            matching: find.byType(TextField),
          )
          .first;

      testWidgets('수정 시트 light 390', (tester) async {
        size(tester, 390, 844);
        await open(tester);
        await shot(tester, 'income_edit_sheet_light_390');
      });

      testWidgets('금액을 고친 시트 light 390', (tester) async {
        size(tester, 390, 844);
        await open(tester);
        await tester.enterText(amountField(), '80000');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await shot(tester, 'income_edit_changed_light_390');
      });

      testWidgets('저장 뒤 알림 light 390', (tester) async {
        size(tester, 390, 844);
        await open(tester);
        await tester.enterText(amountField(), '80000');
        FocusManager.instance.primaryFocus?.unfocus();
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(IncomeFormSheet),
            matching: find.widgetWithText(FilledButton, '저장'),
          ),
        );
        await tester.pumpAndSettle();
        await shot(tester, 'income_edit_saved_light_390');
      });

      testWidgets('수정 시트 coral dark 390', (tester) async {
        size(tester, 390, 844);
        await open(tester, dark: true, palette: ThemePalette.coralMocha);
        await shot(tester, 'income_edit_sheet_coral_dark_390');
      });
    });
  }, skip: _on ? false : _skip);
}

// 접근성 회귀 테스트.
//
// 이 앱은 아이콘만 있는 버튼이 많다(월 이동·삭제·보내기). tooltip 이 없으면
// 스크린리더가 읽을 것이 없어 **버튼의 용도를 알 수 없다**. 아래 두 가지를 고정한다.
//   ① 인터랙티브 아이콘에 접근성 라벨이 붙어 있는가
//   ② 큰 글씨(시스템 텍스트 크기 200%)·좁은 화면에서 레이아웃이 넘치지 않는가
//
// ②는 저시력 사용자가 실제로 쓰는 설정이다. 오버플로는 예외로 잡히므로
// pumpWidget 이후 takeException 으로 검출한다.
import 'package:daily_app/features/calendar/widgets/month_calendar.dart';
import 'package:daily_app/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Widget _wrap(Widget child, {double textScale = 1.0, Size? size}) => MediaQuery(
  data: MediaQueryData(
    textScaler: TextScaler.linear(textScale),
    size: size ?? const Size(400, 800),
  ),
  child: MaterialApp(
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    locale: const Locale('ko'),
    // 달력은 실제로 스크롤 컨테이너 안에 놓인다 — 세로는 스크롤되므로
    // 여기서 잡으려는 것은 **가로 오버플로**다(좁은 화면·큰 글씨).
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

MonthCalendar _calendar() => MonthCalendar(
  month: DateTime(2026, 8, 1),
  selected: DateTime(2026, 8, 15),
  weekdayLabels: const ['일', '월', '화', '수', '목', '금', '토'],
  eventDates: const {},
  onSelect: (_) {},
  onPrev: () {},
  onNext: () {},
  onTitleTap: () {},
);

void main() {
  testWidgets('월 이동 버튼에 접근성 라벨이 있다', (tester) async {
    await tester.pumpWidget(_wrap(_calendar()));
    // Tooltip 의 message 가 그대로 스크린리더 라벨이 된다 — 이게 없으면
    // 아이콘만 있는 버튼은 용도를 알 수 없다.
    expect(find.byTooltip('이전 달'), findsOneWidget);
    expect(find.byTooltip('다음 달'), findsOneWidget);
  });

  testWidgets('월 제목은 버튼으로 알려지고, 장식 화살표는 읽히지 않는다', (tester) async {
    await tester.pumpWidget(_wrap(_calendar()));
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label == '연·월 선택' &&
            w.properties.button == true,
      ),
      findsOneWidget,
      reason: '탭 가능한 제목인데 버튼으로 알려지지 않으면 스크린리더가 지나친다',
    );
    expect(
      find.ancestor(
        of: find.byIcon(Icons.arrow_drop_down),
        matching: find.byType(ExcludeSemantics),
      ),
      findsOneWidget,
      reason: '순수 장식 아이콘을 읽으면 소음이 된다',
    );
  });

  testWidgets('월 이동 버튼의 탭 영역이 48 이상이다', (tester) async {
    // 달력 헤더 버튼은 minimumSize 34 로 **시각적으로만** 작다. 탭 영역은
    // Material 기본 tapTargetSize(padded)가 48x48 을 보장한다 — 실측 확인함.
    // 이 테스트가 지키는 것은 누군가 tapTargetSize: shrinkWrap 을 넣어
    // 탭 영역까지 34 로 줄여 버리는 회귀다(그 경우 34 가 되어 실패한다).
    await tester.pumpWidget(_wrap(_calendar()));
    for (final icon in [Icons.chevron_left, Icons.chevron_right]) {
      final size = tester.getSize(
        find.ancestor(of: find.byIcon(icon), matching: find.byType(IconButton)),
      );
      expect(size.width, greaterThanOrEqualTo(48));
      expect(size.height, greaterThanOrEqualTo(48));
    }
  });

  testWidgets('텍스트 200% 확대에서도 달력이 넘치지 않는다', (tester) async {
    await tester.pumpWidget(_wrap(_calendar(), textScale: 2.0));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });

  testWidgets('좁은 화면에 큰 글자(320dp·200%)를 함께 써도 달력이 넘치지 않는다', (tester) async {
    tester.view.physicalSize = const Size(320, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      _wrap(_calendar(), textScale: 2.0, size: const Size(320, 800)),
    );
    expect(tester.takeException(), isNull);
    // 제목은 줄어들 뿐 버튼은 그대로 눌린다.
    expect(find.byTooltip('이전 달'), findsOneWidget);
    expect(find.byTooltip('다음 달'), findsOneWidget);
  });

  testWidgets('좁은 화면(320dp)에서도 달력이 넘치지 않는다', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_wrap(_calendar(), size: const Size(320, 640)));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

import 'package:flutter/widgets.dart';
import 'package:intl/intl.dart';

import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/goal_labels.dart';
import '../data/search_repository.dart';

/// 종류 이름('일정'·'지출'…).
String searchKindLabel(AppLocalizations l, SearchKind kind) => switch (kind) {
  SearchKind.event => l.kindEvent,
  SearchKind.expense => l.kindExpense,
  SearchKind.income => l.kindIncome,
  SearchKind.goal => l.kindGoal,
  SearchKind.task => l.kindTask,
};

/// 목표 상태 코드 → 로케일 이름.
String goalStatusLabel(AppLocalizations l, String? status) => switch (status) {
  'not_started' => l.statusNotStarted,
  'active' => l.statusActive,
  'completed' => l.statusCompleted,
  'abandoned' => l.statusAbandoned,
  final s => s ?? '',
};

/// 결과에 보이는 이름 — 메모·분류가 모두 없는 수입·지출은 종류 이름으로 보인다.
String searchHitTitle(AppLocalizations l, SearchHit h) =>
    h.title.isEmpty ? searchKindLabel(l, h.kind) : h.title;

/// 'YYYY-MM-DD' → '오늘'·'어제'·'내일' 또는 '10월 5일 (월)'. 올해가 아니면 연도까지.
String searchDateLabel(
  AppLocalizations l,
  String ymdText, {
  required DateTime today,
  required String locale,
}) {
  final d = DateTime.tryParse(ymdText);
  if (d == null) return ymdText;
  switch (daysUntil(d, from: today)) {
    case 0:
      return l.todayLabel;
    case -1:
      return l.yesterdayLabel;
    case 1:
      return l.tomorrowLabel;
  }
  return d.year == today.year
      ? DateFormat.MMMEd(locale).format(d)
      : DateFormat.yMMMEd(locale).format(d);
}

/// 'HH:MM' → '오후 3:00' / '3:00 PM'. 읽을 수 없으면 그대로.
String searchTimeLabel(String hhmmText, {required String locale}) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})').firstMatch(hhmmText);
  if (m == null) return hhmmText;
  return DateFormat.jm(
    locale,
  ).format(DateTime(2000, 1, 1, int.parse(m[1]!), int.parse(m[2]!)));
}

/// 부제 조각의 역할 — 화면이 금액은 돈 색으로, 분류는 찾은 말 강조로 그린다.
enum SearchPartRole { expenseAmount, incomeAmount, category, plain }

typedef SearchPart = ({String text, SearchPartRole role});

/// 결과 부제를 이루는 조각들(' · ' 로 잇는다).
///
/// 일정 '10월 21일 (수) 오후 3:00', 지출 '-50,000원 · 10월 5일 (월) · 카페',
/// 수입 '+50,000원 · 어제 · 용돈', 목표 '프로젝트 · 진행 중', 할 일 '내일 · 완료 · 목표 이름'.
List<SearchPart> searchHitParts(
  AppLocalizations l,
  SearchHit h, {
  required DateTime today,
  required String locale,
}) {
  SearchPart plain(String text) => (text: text, role: SearchPartRole.plain);
  String? date() => h.date == null || h.date!.isEmpty
      ? null
      : searchDateLabel(l, h.date!, today: today, locale: locale);
  // 이름이 곧 분류면(가게·메모가 없는 행) 분류를 다시 적지 않는다.
  final category = h.category != null && h.category != h.title
      ? h.category
      : null;
  switch (h.kind) {
    case SearchKind.event:
      final d = date();
      final time = h.time == null || h.time!.isEmpty
          ? null
          : searchTimeLabel(h.time!, locale: locale);
      return [
        if (d != null && time != null)
          plain(l.searchDateTime(d, time))
        else if (d != null)
          plain(d),
      ];
    case SearchKind.expense:
    case SearchKind.income:
      final income = h.kind == SearchKind.income;
      final d = date();
      return [
        (
          text: '${income ? '+' : '-'}${l.amountWon(h.amount ?? 0)}',
          role: income
              ? SearchPartRole.incomeAmount
              : SearchPartRole.expenseAmount,
        ),
        if (d != null) plain(d),
        if (category != null) (text: category, role: SearchPartRole.category),
      ];
    case SearchKind.goal:
      return [
        if (h.goalType != null && h.goalType!.isNotEmpty)
          plain(goalTypeLabel(l, h.goalType)),
        if (h.status != null) plain(goalStatusLabel(l, h.status)),
      ];
    case SearchKind.task:
      final d = date();
      return [
        if (d != null) plain(d),
        if (h.done) plain(l.statusCompleted),
        if (h.goalTitle != null && h.goalTitle!.isNotEmpty) plain(h.goalTitle!),
      ];
  }
}

/// 결과 부제 한 줄(테스트·스크린리더용 평문).
String searchHitSubtitle(
  AppLocalizations l,
  SearchHit h, {
  required DateTime today,
  required String locale,
}) => searchHitParts(
  l,
  h,
  today: today,
  locale: locale,
).map((p) => p.text).join(' · ');

/// [text] 에서 [query] 와 같은 부분(대소문자 무시)을 [highlight] 로 칠한 조각들.
List<TextSpan> highlightMatches(
  String text,
  String query, {
  TextStyle? style,
  required TextStyle highlight,
}) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return [TextSpan(text: text, style: style)];
  final lower = text.toLowerCase();
  // 소문자로 바꿔 길이가 달라지는 글자가 있으면 위치가 어긋난다 — 그때는 칠하지 않는다.
  if (lower.length != text.length) return [TextSpan(text: text, style: style)];
  final spans = <TextSpan>[];
  var start = 0;
  while (true) {
    final i = lower.indexOf(q, start);
    if (i < 0) break;
    if (i > start) {
      spans.add(TextSpan(text: text.substring(start, i), style: style));
    }
    spans.add(
      TextSpan(
        text: text.substring(i, i + q.length),
        style: style?.merge(highlight) ?? highlight,
      ),
    );
    start = i + q.length;
  }
  if (start < text.length) {
    spans.add(TextSpan(text: text.substring(start), style: style));
  }
  return spans;
}

import '../l10n/app_localizations.dart';

/// 목표 유형 코드 → 로케일 라벨.
String goalTypeLabel(AppLocalizations l, String? type) => switch (type ?? '') {
  'habit' => l.typeHabit,
  'saving' => l.typeSaving,
  'project' => l.typeProject,
  final t => t,
};

/// '유형 · D-day' 부제(마감 없으면 유형만). 목표 리스트·상세 시트 공용.
String goalSubtitle(AppLocalizations l, Map<String, dynamic> g) {
  final type = goalTypeLabel(l, g['type'] as String?);
  final deadline = g['deadline'] as String?;
  if (deadline == null) return type;
  final d = DateTime.tryParse(deadline);
  if (d == null) return type;
  final today = DateTime.now();
  // UTC 자정 기준으로 빼야 DST 타임존에서도 일수 절삭이 없다.
  final days = DateTime.utc(
    d.year,
    d.month,
    d.day,
  ).difference(DateTime.utc(today.year, today.month, today.day)).inDays;
  final dday = days == 0
      ? l.ddayToday
      : (days > 0 ? l.ddayBefore(days) : l.ddayAfter(-days));
  return '$type · $dday';
}

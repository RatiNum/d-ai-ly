/// 간편 입력 학습(분류 순서·금액 버튼·메모)의 공통 재료.
///
/// 학습은 모두 기기 안 지출·수입 행에서 계산한다. 학습마다 켜짐·초기화 시각은
/// 각 LearningSource 가 따로 들고, 여기는 행을 읽어 추리는 일만 한다.
library;

import 'package:flutter/foundation.dart';

import '../../../core/utils/category.dart';
import '../../../core/utils/date_keys.dart';
import 'expenses_repository.dart';
import 'quick_money_catalog.dart';

/// 금액 버튼·메모 학습이 보는 기간(쓴 날 기준 최근 180일).
const quickLearnDays = 180;

/// 간편 입력 학습 재료 한 건 — 지출·수입 행에서 학습에 쓰는 칸만 추린 것.
@immutable
class QuickRecord {
  const QuickRecord({
    required this.categoryId,
    required this.amount,
    required this.date,
    this.note,
    this.createdAt,
  });

  /// 간편 입력 분류 id(미분류는 'other').
  final String categoryId;
  final int amount;

  /// 쓴 날 'YYYY-MM-DD'.
  final String date;

  /// 지출은 사용처, 수입은 메모(앞뒤 공백을 뺀 값, 비면 null).
  final String? note;

  /// 기록한 시각(기기 현지 시각). 옛 행에는 없을 수 있다.
  final DateTime? createdAt;
}

/// DB 분류 이름 → 간편 입력 분류 id. 간편 입력 목록에 없는 이름이면 null.
/// 수입은 옛 월급 이름(급여·봉급)도 월급으로 본다.
String? quickCategoryIdForName(QuickMoneyKind kind, String? name) {
  final v = kind == QuickMoneyKind.income
      ? normalizeIncomeCategory(name)
      : normalizeCategory(name);
  for (final c in catalogFor(kind)) {
    if (c.name == v) return c.id;
  }
  return null;
}

/// 최근 [days]일(쓴 날 기준) 간편 입력 학습 재료. 간편 입력 목록에 없는 분류의 행은 뺀다.
Future<List<QuickRecord>> loadQuickRecords(
  ExpensesRepository repo,
  QuickMoneyKind kind, {
  required DateTime now,
  int days = quickLearnDays,
}) async {
  final rows = await repo.quickHistory(
    income: kind == QuickMoneyKind.income,
    since: ymd(DateTime(now.year, now.month, now.day - days)),
  );
  return [for (final row in rows) ?quickRecordFromRow(kind, row)];
}

/// [ExpensesRepository.quickHistory] 한 줄 → 학습 재료(쓸 수 없는 행이면 null).
QuickRecord? quickRecordFromRow(QuickMoneyKind kind, Map<String, Object?> row) {
  final id = quickCategoryIdForName(kind, row['category'] as String?);
  final date = row['date'] as String?;
  final amount = (row['amount'] as num?)?.round() ?? 0;
  if (id == null || date == null || amount < 1) return null;
  final note = (row['note'] as String?)?.trim();
  final raw = row['created_at'] as String?;
  final at = raw == null ? null : DateTime.tryParse(raw);
  return QuickRecord(
    categoryId: id,
    amount: amount,
    date: date,
    note: note == null || note.isEmpty ? null : note,
    createdAt: at != null && at.isUtc ? at.toLocal() : at,
  );
}

/// 초기화(LearningPrefs.since) 뒤에 기록한 것만 남긴다. 기록 시각이 없는 옛 행은
/// 초기화한 적이 있으면 뺀다.
List<QuickRecord> quickRecordsSince(
  List<QuickRecord> records,
  DateTime? since,
) => since == null
    ? records
    : [
        for (final r in records)
          if (r.createdAt != null && !r.createdAt!.isBefore(since)) r,
      ];

/// 한국어 낱말 끝에 받침이 있나. 숫자는 읽는 소리로 본다. 한글·숫자가 아니면 false.
bool _hasBatchim(String word) {
  final w = word.trim();
  if (w.isEmpty) return false;
  final last = w.runes.last;
  if (last >= 0xAC00 && last <= 0xD7A3) return (last - 0xAC00) % 28 != 0;
  // 영·일·삼·육·칠·팔 은 받침이 있다.
  const withBatchim = {0x30, 0x31, 0x33, 0x36, 0x37, 0x38};
  return withBatchim.contains(last);
}

/// 목적격 조사 '을/를'('카페를', '교통을').
String objectJosa(String word) => _hasBatchim(word) ? '을' : '를';

/// 보조사 '은/는'('카페는', '월급은').
String topicJosa(String word) => _hasBatchim(word) ? '은' : '는';

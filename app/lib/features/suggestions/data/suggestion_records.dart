import 'package:flutter/foundation.dart';

import '../../../core/database/database_helper.dart';

/// 지출 한 건 — 시간대 예측의 재료. 기록한 시각([createdAt])이 있는 행만 온다.
@immutable
class PatternRecord {
  const PatternRecord({
    required this.category,
    required this.merchant,
    required this.amount,
    required this.date,
    required this.createdAt,
  });

  /// DB 의 분류 이름(미분류는 null).
  final String? category;

  /// 사용처(없으면 null).
  final String? merchant;
  final int amount;

  /// 쓴 날 'YYYY-MM-DD'.
  final String date;

  /// 기록한 시각(기기 시간).
  final DateTime createdAt;
}

/// 제안 계산이 읽는 기기 기록. 테스트는 가짜로 갈아 끼운다.
class SuggestionRecords {
  const SuggestionRecords();

  /// [from] 이후 기록한 지출. 정기 지출(템플릿·자동 생성분)은 사용자가 그 시각에 기록한
  /// 것이 아니라 뺀다.
  Future<List<PatternRecord>> expensesCreatedSince(DateTime from) async {
    final db = await DatabaseHelper.database;
    // created_at 은 기기 시간 ISO 문자열이다. 하루 여유를 두고 고른 뒤 시각으로 다시 거른다
    // (옛 행·복원한 행의 표기가 달라도 빠지지 않게).
    final rows = await db.query(
      'expenses',
      columns: ['category', 'merchant', 'amount', 'date', 'created_at'],
      where:
          "created_at >= ? AND COALESCE(is_recurring, 0) = 0 "
          "AND COALESCE(source, 'manual') != 'recurring'",
      whereArgs: [from.subtract(const Duration(days: 1)).toIso8601String()],
    );
    final out = <PatternRecord>[];
    for (final r in rows) {
      final at = DateTime.tryParse(r['created_at'] as String? ?? '')?.toLocal();
      final date = r['date'] as String?;
      final amount = (r['amount'] as num?)?.round() ?? 0;
      if (at == null || date == null || amount <= 0 || at.isBefore(from)) {
        continue;
      }
      final merchant = (r['merchant'] as String?)?.trim();
      out.add(
        PatternRecord(
          category: r['category'] as String?,
          merchant: merchant == null || merchant.isEmpty ? null : merchant,
          amount: amount,
          date: date,
          createdAt: at,
        ),
      );
    }
    return out;
  }
}

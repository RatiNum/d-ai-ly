/// 결제 알림 자동 기록 — 리스너가 쌓은 큐를 비워 지출 행으로 적는다.
///
/// 앱이 뜨거나 돌아올 때(화면: 스낵바·되돌리기)와 백그라운드 작업(알림 한 건)이
/// 같은 [PaymentCapture.drain] 을 지난다. 적은 것은 prefs 의 기록(최근 300건)에 남겨
/// 같은 결제를 두 번 적지 않고, 24시간 안의 취소 알림이 그 행을 지울 수 있게 한다.
library;

import 'dart:async' show unawaited;
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint, immutable;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/launch/app_actions.dart';
import '../../../core/services/expense_category.dart';
import '../../../core/services/notification_actions.dart';
import '../../../core/services/notification_service.dart';
import '../../../core/services/widget_service.dart';
import '../../../core/utils/date_keys.dart';
import '../../expenses/data/expenses_repository.dart';
import 'payment_gateway.dart';
import 'payment_parser.dart';

/// 지출 행의 출처 값 — 내역 부제의 '결제 알림' 표시가 이 값을 본다.
const expenseSourcePayment = 'payment';

/// 결제 알림으로 적은 지출 한 건(스낵바·되돌리기가 쓴다).
@immutable
class CapturedExpense {
  const CapturedExpense({
    required this.id,
    required this.amount,
    required this.merchant,
    required this.category,
    required this.date,
  });

  final int id;
  final int amount;
  final String? merchant;
  final String? category;

  /// 'YYYY-MM-DD'.
  final String date;
}

/// 한 번 비운 결과.
@immutable
class PaymentCaptureResult {
  const PaymentCaptureResult({this.inserted = const [], this.cancelled = 0});

  static const empty = PaymentCaptureResult();

  final List<CapturedExpense> inserted;

  /// 취소 알림으로 지운 행 수.
  final int cancelled;

  bool get isEmpty => inserted.isEmpty && cancelled == 0;

  /// 바뀐 행이 속한 달('YYYY-MM') — 프로바이더 무효화용.
  Set<String> get months => {for (final e in inserted) e.date.substring(0, 7)};
}

class PaymentCapture {
  PaymentCapture({PaymentGateway? gateway, ExpensesRepository? repo})
    : _gateway = gateway ?? MethodChannelPaymentGateway(),
      _repo = repo ?? ExpensesRepository();

  static const _kEnabled = 'payment_capture_enabled';
  static const _kLog = 'payment_capture_log';

  /// 기록에 남기는 최근 결제 수 — 중복 판정과 취소 짝짓기의 범위.
  static const maxLogEntries = 300;

  /// 취소 알림이 앞선 승인을 지울 수 있는 시간.
  static const cancelWindow = Duration(hours: 24);

  /// 백그라운드 요약 알림 id(회고 7700·브리핑 7701 옆).
  static const notificationId = 7720;

  final PaymentGateway _gateway;
  final ExpensesRepository _repo;

  bool get supported => _gateway.supported;

  /// 설정의 스위치(기본 꺼짐).
  Future<bool> isEnabled() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kEnabled) ?? false;
  }

  Future<void> setEnabled(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kEnabled, value);
  }

  /// 시스템의 알림 접근 허용 여부.
  Future<bool> hasAccess() => _gateway.isListenerEnabled();

  Future<void> openAccessSettings() => _gateway.openSettings();

  /// 큐를 비워 지출을 적는다. 미지원·꺼짐이면 아무것도 하지 않는다. 스위치가 꺼진 채
  /// 쌓인 줄은 버린다(켜기 전의 알림을 뒤늦게 적지 않게).
  Future<PaymentCaptureResult> drain() async {
    if (!supported) return PaymentCaptureResult.empty;
    final enabled = await isEnabled();
    final lines = await _gateway.drain();
    if (!enabled || lines.isEmpty) return PaymentCaptureResult.empty;

    final log = await _readLog();
    final inserted = <CapturedExpense>[];
    var cancelled = 0;
    for (final line in lines) {
      final notice = PaymentNotice.fromLine(line);
      if (notice == null) continue;
      final parsed = parsePayment(notice);
      if (log.any((e) => e.key == parsed.dedupeKey)) continue;
      if (parsed.isCancel) {
        final target = _matchCancel(log, parsed);
        if (target != null && await _deleteCaptured(target)) {
          target.id = null;
          cancelled++;
        }
        log.add(_LogEntry(key: parsed.dedupeKey, postedAt: parsed.postedAt));
        continue;
      }
      final category = await _guessCategory(parsed.merchant);
      final date = ymd(parsed.postedAt);
      final id = await _repo.insertExpense(
        amount: parsed.amount.toDouble(),
        category: category,
        merchant: parsed.merchant,
        date: date,
        source: expenseSourcePayment,
      );
      inserted.add(
        CapturedExpense(
          id: id,
          amount: parsed.amount,
          merchant: parsed.merchant,
          category: category,
          date: date,
        ),
      );
      log.add(
        _LogEntry(
          key: parsed.dedupeKey,
          id: id,
          amount: parsed.amount,
          merchant: parsed.merchant,
          postedAt: parsed.postedAt,
        ),
      );
    }
    await _writeLog(log);
    return PaymentCaptureResult(inserted: inserted, cancelled: cancelled);
  }

  /// 되돌리기 — 적은 행을 지운다. 기록의 열쇠는 남겨 같은 알림이 다시 적히지 않게 한다.
  Future<void> undo(List<CapturedExpense> rows) async {
    final log = await _readLog();
    for (final row in rows) {
      await _repo.deleteExpense(row.id);
      for (final e in log) {
        if (e.id == row.id) e.id = null;
      }
    }
    await _writeLog(log);
  }

  /// 백그라운드 작업의 길 — 적은 것이 있으면 요약 알림 한 건(누르면 가계부 탭).
  Future<void> runBackground() async {
    final result = await drain();
    if (result.isEmpty) return;
    unawaited(WidgetService.update());
    if (result.inserted.isEmpty) return;
    final l = await notificationL10n();
    await NotificationService.showPaymentSummary(
      id: notificationId,
      body: l.paymentCapturedNotif(result.inserted.length),
      payload: NotificationActions.openTabPayload(OpenTab.expenses.index),
    );
  }

  /// 분류 — 이 가게로 적어 온 분류, 없으면 낱말 규칙(스타벅스 → 카페), 그것도 없으면
  /// 미분류(null).
  Future<String?> _guessCategory(String? merchant) async {
    if (merchant == null) return null;
    try {
      final learned = await _repo.topCategoryForMerchant(merchant);
      if (learned != null) return learned;
    } catch (e) {
      debugPrint('merchant category lookup failed: $e');
    }
    return guessExpenseCategory(merchant);
  }

  /// 취소와 짝이 되는 승인 — 같은 금액, 취소보다 앞서고 24시간 안. 가게 이름이 같은
  /// 것을 먼저, 그다음 가장 최근 것.
  _LogEntry? _matchCancel(List<_LogEntry> log, ParsedPayment cancel) {
    _LogEntry? best;
    for (final e in log) {
      if (e.id == null || e.amount != cancel.amount) continue;
      final gap = cancel.postedAt.difference(e.postedAt);
      if (gap.isNegative || gap > cancelWindow) continue;
      if (best == null) {
        best = e;
        continue;
      }
      final sameMerchant =
          cancel.merchant != null && e.merchant == cancel.merchant;
      final bestSame =
          cancel.merchant != null && best.merchant == cancel.merchant;
      if (sameMerchant && !bestSame) {
        best = e;
      } else if (sameMerchant == bestSame &&
          e.postedAt.isAfter(best.postedAt)) {
        best = e;
      }
    }
    return best;
  }

  /// 자동으로 적은 행만 지운다 — 이미 지웠거나 사용자가 다른 출처로 손본 행이면
  /// 건드리지 않는다. 행의 날짜는 승인 시각의 날이라 그 달에서 찾는다.
  Future<bool> _deleteCaptured(_LogEntry target) async {
    final rows = await _repo.getExpensesByMonth(ym(target.postedAt));
    final row = rows.where((r) => r['id'] == target.id).firstOrNull;
    if (row == null || row['source'] != expenseSourcePayment) return false;
    await _repo.deleteExpense(target.id!);
    return true;
  }

  Future<List<_LogEntry>> _readLog() async {
    final p = await SharedPreferences.getInstance();
    // 백그라운드 isolate 가 적은 값일 수 있어 캐시를 다시 읽는다.
    await p.reload();
    return [
      for (final s in p.getStringList(_kLog) ?? const <String>[])
        ?_LogEntry.decode(s),
    ];
  }

  Future<void> _writeLog(List<_LogEntry> log) async {
    final p = await SharedPreferences.getInstance();
    final kept = log.length > maxLogEntries
        ? log.sublist(log.length - maxLogEntries)
        : log;
    await p.setStringList(_kLog, [for (final e in kept) e.encode()]);
  }
}

/// 기록 한 줄 — 중복 열쇠와, 승인이면 지출 행 id·금액·가게·시각(취소 짝짓기용).
class _LogEntry {
  _LogEntry({
    required this.key,
    required this.postedAt,
    this.id,
    this.amount,
    this.merchant,
  });

  final String key;
  final DateTime postedAt;

  /// 지출 행 id. 지웠거나(되돌리기·취소) 취소 알림 자체면 null.
  int? id;
  final int? amount;
  final String? merchant;

  String encode() => jsonEncode({
    'k': key,
    't': postedAt.millisecondsSinceEpoch,
    if (id != null) 'id': id,
    if (amount != null) 'a': amount,
    if (merchant != null) 'm': merchant,
  });

  static _LogEntry? decode(String s) {
    try {
      final m = jsonDecode(s);
      if (m is! Map || m['k'] is! String || m['t'] is! num) return null;
      return _LogEntry(
        key: m['k'] as String,
        postedAt: DateTime.fromMillisecondsSinceEpoch((m['t'] as num).toInt()),
        id: (m['id'] as num?)?.toInt(),
        amount: (m['a'] as num?)?.toInt(),
        merchant: m['m'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}

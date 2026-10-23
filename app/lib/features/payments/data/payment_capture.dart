/// 결제 알림 자동 기록 — 리스너가 쌓은 큐를 비워 지출 행으로 적는다.
///
/// 앱이 뜨거나 돌아올 때(화면: 스낵바·되돌리기)와 백그라운드 작업(알림 한 건)이
/// 같은 [PaymentCapture.drain] 을 지난다. 적은 것은 prefs 의 기록(최근 300건)에 남겨
/// 같은 결제를 두 번 적지 않고, 24시간 안의 취소 알림이 그 행을 지울 수 있게 한다.
library;

import 'dart:async' show Completer, unawaited;
import 'dart:convert';

import 'package:flutter/foundation.dart' show debugPrint, immutable;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/launch/app_actions.dart';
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
  const PaymentCaptureResult({
    this.inserted = const [],
    this.cancelled = 0,
    this.months = const {},
  });

  static const empty = PaymentCaptureResult();

  final List<CapturedExpense> inserted;

  /// 취소 알림으로 지운 행 수.
  final int cancelled;

  /// 행이 더해지거나 지워진 달('YYYY-MM') — 프로바이더 무효화용.
  final Set<String> months;

  bool get isEmpty => inserted.isEmpty && cancelled == 0;
}

class PaymentCapture {
  PaymentCapture({PaymentGateway? gateway, ExpensesRepository? repo})
    : _gateway = gateway ?? MethodChannelPaymentGateway(),
      _repo = repo ?? ExpensesRepository();

  // 스위치 키는 네이티브 리스너도 읽는다(FlutterSharedPreferences 의
  // 'flutter.payment_capture_enabled') — 꺼져 있으면 알림을 큐에 쓰지 않는다.
  static const _kEnabled = 'payment_capture_enabled';
  static const _kLog = 'payment_capture_log';
  static const _kBackgroundMonths = 'payment_capture_bg_months';

  /// 기록에 남기는 최근 결제 수 — 중복 판정과 취소 짝짓기의 범위.
  static const maxLogEntries = 300;

  /// 취소 알림이 앞선 승인을 지울 수 있는 시간.
  static const cancelWindow = Duration(hours: 24);

  /// 다른 앱이 알린 같은 금액의 승인을 같은 결제로 보는 시간 — 카드사 앱과 페이 앱이 한
  /// 결제를 가게 이름을 달리 적어('스타벅스코리아'·'스타벅스 역삼점') 둘 다 알릴 때.
  static const crossAppWindow = Duration(minutes: 2);

  /// 백그라운드 요약 알림 id(회고 7700·브리핑 7701·7702 옆).
  static const notificationId = 7720;

  /// 같은 isolate 안에서 겹친 비우기(시작과 복귀가 잇달아 올 때)를 줄 세운다 — 둘이
  /// 기록을 따로 읽고 쓰면 한쪽이 더한 열쇠가 사라진다. 도는 동안에만 값이 있다.
  static Future<void>? _busy;

  final PaymentGateway _gateway;
  final ExpensesRepository _repo;

  bool get supported => _gateway.supported;

  /// 설정의 스위치(기본 꺼짐).
  Future<bool> isEnabled() async {
    final p = await SharedPreferences.getInstance();
    return p.getBool(_kEnabled) ?? false;
  }

  /// 끄면 아직 옮기지 않은 큐도 바로 버린다(알림 조각이 기기에 남지 않게).
  Future<void> setEnabled(bool value) async {
    final p = await SharedPreferences.getInstance();
    await p.setBool(_kEnabled, value);
    if (!value) await _gateway.drain();
  }

  /// 시스템의 알림 접근 허용 여부.
  Future<bool> hasAccess() => _gateway.isListenerEnabled();

  Future<void> openAccessSettings() => _gateway.openSettings();

  /// 큐를 비워 지출을 적는다. 미지원이면 아무것도 하지 않는다. 스위치가 꺼진 채 쌓인
  /// 줄은 버린다(켜기 전의 알림을 뒤늦게 적지 않게).
  Future<PaymentCaptureResult> drain() async {
    if (!supported) return PaymentCaptureResult.empty;
    while (_busy != null) {
      await _busy;
    }
    final done = Completer<void>();
    _busy = done.future;
    try {
      return await _drain();
    } finally {
      _busy = null;
      done.complete();
    }
  }

  Future<PaymentCaptureResult> _drain() async {
    final enabled = await isEnabled();
    final lines = await _gateway.drain();
    if (!enabled || lines.isEmpty) return PaymentCaptureResult.empty;

    final log = await _readLog();
    final inserted = <CapturedExpense>[];
    final months = <String>{};
    var cancelled = 0;
    for (final line in lines) {
      final notice = PaymentNotice.fromLine(line);
      final parsed = notice == null ? null : PaymentParser.parse(notice);
      if (parsed == null) continue;
      if (log.any((e) => e.key == parsed.dedupeKey)) continue;
      if (!parsed.isCancel && _reportedByOtherApp(log, parsed)) {
        log.add(
          _LogEntry(
            key: parsed.dedupeKey,
            postedAt: parsed.postedAt,
            pkg: parsed.pkg,
          ),
        );
        continue;
      }
      if (parsed.isCancel) {
        final target = _matchCancel(log, parsed);
        if (target != null && await _deleteCaptured(target)) {
          target.id = null;
          months.add(ym(target.postedAt));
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
      months.add(ym(parsed.postedAt));
      log.add(
        _LogEntry(
          key: parsed.dedupeKey,
          id: id,
          amount: parsed.amount,
          merchant: parsed.merchant,
          postedAt: parsed.postedAt,
          pkg: parsed.pkg,
        ),
      );
    }
    await _writeLog(log);
    return PaymentCaptureResult(
      inserted: inserted,
      cancelled: cancelled,
      months: months,
    );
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

  /// 백그라운드 작업의 길 — 적은 것이 있으면 요약 알림 한 건(누르면 가계부 탭). 바뀐
  /// 달을 남겨 두어, 프로세스가 살아 있던 앱이 돌아올 때 가계부를 다시 읽게 한다.
  Future<void> runBackground() async {
    final result = await drain();
    if (result.isEmpty) return;
    final p = await SharedPreferences.getInstance();
    await p.reload();
    await p.setStringList(
      _kBackgroundMonths,
      {...?p.getStringList(_kBackgroundMonths), ...result.months}.toList(),
    );
    unawaited(WidgetService.update());
    if (result.inserted.isEmpty) return;
    final l = await notificationL10n();
    await NotificationService.showPaymentSummary(
      id: notificationId,
      body: l.paymentCapturedNotif(result.inserted.length),
      payload: NotificationActions.openTabPayload(OpenTab.expenses.index),
    );
  }

  /// 백그라운드 작업이 바꾼 달을 꺼내고 비운다(다른 isolate 가 적은 값이라 다시 읽는다).
  Future<Set<String>> takeBackgroundMonths() async {
    final p = await SharedPreferences.getInstance();
    await p.reload();
    final months = p.getStringList(_kBackgroundMonths) ?? const [];
    if (months.isNotEmpty) await p.remove(_kBackgroundMonths);
    return months.toSet();
  }

  /// 기기 기록 모두 지우기 — 최근 결제 기록(금액·가게·시각)과 아직 옮기지 않은 큐를
  /// 지운다. 스위치는 설정이라 남긴다.
  static Future<void> wipeRecords(
    SharedPreferences prefs, {
    PaymentGateway? gateway,
  }) async {
    await prefs.remove(_kLog);
    await prefs.remove(_kBackgroundMonths);
    final g = gateway ?? MethodChannelPaymentGateway();
    if (g.supported) await g.drain();
  }

  /// 분류 — 이 가게로 적어 온 분류, 없으면 낱말 규칙(스타벅스 → 카페), 그것도 없으면
  /// 미분류(null, '기타'로 보인다).
  Future<String?> _guessCategory(String? merchant) async {
    if (merchant == null) return null;
    try {
      final learned = await _repo.topCategoryForMerchant(merchant);
      if (learned != null) return learned;
    } catch (e) {
      debugPrint('merchant category lookup failed: $e');
    }
    return PaymentParser.keywordCategory(merchant);
  }

  /// 취소와 짝이 되는 승인 — 같은 금액, 취소보다 앞서고 24시간 안. 가게 이름이 같은
  /// 것을 먼저, 그다음 가장 최근 것.
  /// 다른 앱이 [crossAppWindow] 안에 같은 금액의 승인을 이미 알렸는가(되돌린 것 포함 —
  /// 지운 결제를 다른 앱의 알림으로 다시 적지 않게). 같은 앱의 두 알림은 다른 결제일 수
  /// 있어 가게까지 같은 열쇠로만 거른다.
  bool _reportedByOtherApp(List<_LogEntry> log, ParsedPayment p) {
    if (p.pkg.isEmpty) return false;
    return log.any(
      (e) =>
          e.amount == p.amount &&
          e.pkg != null &&
          e.pkg!.isNotEmpty &&
          e.pkg != p.pkg &&
          e.postedAt.difference(p.postedAt).abs() <= crossAppWindow,
    );
  }

  _LogEntry? _matchCancel(List<_LogEntry> log, ParsedPayment cancel) {
    _LogEntry? best;
    var bestSame = false;
    for (final e in log) {
      if (e.id == null || e.amount != cancel.amount) continue;
      final gap = cancel.postedAt.difference(e.postedAt);
      if (gap.isNegative || gap > cancelWindow) continue;
      final same = cancel.merchant != null && e.merchant == cancel.merchant;
      if (best == null ||
          (same && !bestSame) ||
          (same == bestSame && e.postedAt.isAfter(best.postedAt))) {
        best = e;
        bestSame = same;
      }
    }
    return best;
  }

  /// 자동으로 적은 그 행만 지운다 — 이미 지웠거나, 출처·금액이 달라졌으면(사용자가 손본
  /// 행, 백업 복원으로 id 가 다른 행을 가리키면) 건드리지 않는다. 행의 날짜는 승인 시각의
  /// 날이라 그 달에서 찾는다.
  Future<bool> _deleteCaptured(_LogEntry target) async {
    final rows = await _repo.getExpensesByMonth(ym(target.postedAt));
    final row = rows.where((r) => r['id'] == target.id).firstOrNull;
    if (row == null ||
        row['source'] != expenseSourcePayment ||
        (row['amount'] as num?)?.round() != target.amount) {
      return false;
    }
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
    this.pkg,
  });

  final String key;
  final DateTime postedAt;

  /// 지출 행 id. 지웠거나(되돌리기·취소) 취소 알림 자체면 null.
  int? id;
  final int? amount;
  final String? merchant;

  /// 알린 앱(다른 앱이 알린 같은 결제를 가리는 데 쓴다).
  final String? pkg;

  String encode() => jsonEncode({
    'k': key,
    't': postedAt.millisecondsSinceEpoch,
    if (id != null) 'id': id,
    if (amount != null) 'a': amount,
    if (merchant != null) 'm': merchant,
    if (pkg != null && pkg!.isNotEmpty) 'p': pkg,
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
        pkg: m['p'] as String?,
      );
    } catch (_) {
      return null;
    }
  }
}

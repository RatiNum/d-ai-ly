// 결제 알림 리스너 통로의 가짜 — 큐는 메모리 목록, 알림 접근 허용은 플래그.
import 'dart:convert';

import 'package:daily_app/features/payments/data/payment_gateway.dart';

class FakePaymentGateway implements PaymentGateway {
  FakePaymentGateway({this.supported = true, this.granted = false});

  @override
  final bool supported;
  bool granted;
  int opened = 0;
  int drains = 0;
  final queue = <String>[];

  @override
  Future<bool> isListenerEnabled() async => granted;

  @override
  Future<void> openSettings() async => opened++;

  @override
  Future<List<String>> drain() async {
    drains++;
    final lines = List.of(queue);
    queue.clear();
    return lines;
  }
}

/// 네이티브 리스너가 큐에 쓰는 한 줄.
String paymentLine(
  int amount,
  String text,
  DateTime postedAt, {
  bool cancel = false,
  String pkg = 'com.example.card',
}) => jsonEncode({
  'amount': amount,
  'text': text,
  'pkg': pkg,
  'postedAt': postedAt.millisecondsSinceEpoch,
  'cancel': cancel,
});

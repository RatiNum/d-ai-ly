import 'package:flutter/material.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';
import '../data/payment_capture.dart';

/// 설정 > 결제 알림으로 자동 기록(Android 뿐 — 다른 플랫폼은 아무것도 그리지 않는다).
///
/// 스위치를 켜도 시스템의 알림 접근을 허용하기 전에는 아무것도 읽지 못하므로, 그때는
/// '알림 접근 허용하기' 줄이 시스템 설정으로 보내고, 돌아오면(resume) 허용 여부를 다시
/// 읽어 줄을 거둔다. 상태 문장은 스위치의 부제로 보인다.
class PaymentSettingsSection extends StatefulWidget {
  const PaymentSettingsSection({super.key, @visibleForTesting this.capture});

  /// 테스트가 가짜 통로를 끼운다(기본은 네이티브 채널).
  final PaymentCapture? capture;

  @override
  State<PaymentSettingsSection> createState() => _PaymentSettingsSectionState();
}

class _PaymentSettingsSectionState extends State<PaymentSettingsSection> {
  late final PaymentCapture _capture = widget.capture ?? PaymentCapture();
  late final AppLifecycleListener _lifecycle;
  bool? _enabled; // null=저장값 로딩 중
  bool _granted = false;

  @override
  void initState() {
    super.initState();
    // 시스템 설정에서 알림 접근을 바꾸고 돌아오면 바로 반영.
    _lifecycle = AppLifecycleListener(onResume: _loadAccess);
    _load();
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (!_capture.supported) return;
    final enabled = await _capture.isEnabled();
    final granted = await _capture.hasAccess();
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _granted = granted;
    });
  }

  Future<void> _loadAccess() async {
    if (!_capture.supported) return;
    final granted = await _capture.hasAccess();
    if (mounted && granted != _granted) setState(() => _granted = granted);
  }

  Future<void> _toggle(bool v) async {
    setState(() => _enabled = v);
    await _capture.setEnabled(v);
    if (v) await _loadAccess();
  }

  @override
  Widget build(BuildContext context) {
    if (!_capture.supported) return const SizedBox.shrink();
    final l = AppLocalizations.of(context)!;
    final on = _enabled == true;
    final status = !on
        ? l.setPaymentCaptureSub
        : _granted
        ? l.setPaymentCaptureOn
        : l.setPaymentCaptureNeedsAccess;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.credit_card_rounded),
          title: Text(keepAll(l.setPaymentCapture)),
          subtitle: Text(keepAll(status)),
          value: on,
          onChanged: _enabled == null ? null : _toggle,
        ),
        if (on && !_granted)
          ListTile(
            leading: const SizedBox.square(dimension: 24),
            title: Text(keepAll(l.setPaymentCaptureAllow)),
            subtitle: Text(keepAll(l.setPaymentCaptureAllowSub)),
            trailing: const Icon(Icons.open_in_new_rounded),
            onTap: _capture.openAccessSettings,
          ),
      ],
    );
  }
}

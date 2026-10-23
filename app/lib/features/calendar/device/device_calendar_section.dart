import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';
import 'device_calendar_gateway.dart';
import 'device_calendar_provider.dart';
import 'device_calendar_settings.dart';

/// 거부 뒤 '다시 시도'가 켤 스위치.
enum _Want { show, mirror }

/// 설정의 '기기 캘린더' 묶음 — 기기 캘린더 일정 보기(+ 볼 캘린더 고르기), D-AI-LY 일정을
/// 기기 캘린더에도 쓰기(+ 쓸 캘린더 고르기). 처음 켤 때 캘린더 권한을 묻고, 거부하면
/// 까닭과 다시 시도 버튼을 보인다. 기기 캘린더가 없는 플랫폼(데스크톱)에서는 그리지 않는다.
class DeviceCalendarSection extends ConsumerStatefulWidget {
  const DeviceCalendarSection({super.key});

  @override
  ConsumerState<DeviceCalendarSection> createState() =>
      _DeviceCalendarSectionState();
}

class _DeviceCalendarSectionState extends ConsumerState<DeviceCalendarSection> {
  bool? _show; // null = 저장값 로딩 중
  bool? _mirror;
  Set<String> _ids = {};
  String? _mirrorId;
  List<DeviceCalendarInfo>? _calendars; // null = 아직 읽지 않음
  bool _denied = false;
  _Want? _want;
  bool _noWritable = false;
  bool _busy = false;

  DeviceCalendarGateway get _gateway => ref.read(deviceCalendarGatewayProvider);
  DeviceCalendarSettings get _settings =>
      ref.read(deviceCalendarSettingsProvider);

  List<DeviceCalendarInfo> get _writable => [
    for (final c in _calendars ?? const <DeviceCalendarInfo>[])
      if (!c.isReadOnly) c,
  ];

  @override
  void initState() {
    super.initState();
    if (_gateway.supported) _load();
  }

  Future<void> _load() async {
    final show = await _settings.showEnabled();
    final mirror = await _settings.mirrorEnabled();
    final ids = await _settings.calendarIds();
    final mirrorId = await _settings.mirrorCalendarId();
    List<DeviceCalendarInfo>? calendars;
    var denied = false;
    if (show || mirror) {
      if (await _gateway.hasPermission()) {
        calendars = await _gateway.calendars();
      } else {
        denied = true; // 켜 둔 뒤 기기 설정에서 권한을 거뒀다
      }
    }
    if (!mounted) return;
    setState(() {
      _show = show;
      _mirror = mirror;
      _ids = {...?ids};
      _mirrorId = mirrorId;
      _calendars = calendars;
      _denied = denied;
    });
  }

  /// 권한이 있으면 true. 없으면 묻고, 거부되면 [want] 를 적어 둔 채 거부 안내를 띄운다.
  Future<bool> _ensurePermission([_Want? want]) async {
    final ok =
        await _gateway.hasPermission() || await _gateway.requestPermission();
    if (mounted) {
      setState(() {
        _denied = !ok;
        _want = ok ? null : want;
      });
    }
    return ok;
  }

  Future<List<DeviceCalendarInfo>> _loadCalendars() async {
    final calendars = await _gateway.calendars();
    if (mounted) setState(() => _calendars = calendars);
    return calendars;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _enableShow() async {
    if (!await _ensurePermission(_Want.show)) return;
    final calendars = await _loadCalendars();
    // 처음 켜면 모든 캘린더를 본다 — 고른 적이 있으면 그대로.
    if (await _settings.calendarIds() == null) {
      final all = [for (final c in calendars) c.id];
      await _settings.setCalendarIds(all);
      if (mounted) setState(() => _ids = all.toSet());
    }
    await _settings.setShowEnabled(true);
    if (mounted) setState(() => _show = true);
    ref.invalidate(deviceEventsProvider);
  }

  Future<void> _enableMirror() async {
    if (!await _ensurePermission(_Want.mirror)) return;
    await _loadCalendars();
    final writable = _writable;
    if (writable.isEmpty) {
      if (mounted) setState(() => _noWritable = true);
      return;
    }
    // 고른 캘린더가 없거나 사라졌으면 기기 기본 캘린더(없으면 첫 캘린더).
    if (!writable.any((c) => c.id == _mirrorId)) {
      final pick = writable.firstWhere(
        (c) => c.isDefault,
        orElse: () => writable.first,
      );
      await _settings.setMirrorCalendarId(pick.id);
      if (mounted) setState(() => _mirrorId = pick.id);
    }
    await _settings.setMirrorEnabled(true);
    if (mounted) {
      setState(() {
        _mirror = true;
        _noWritable = false;
      });
    }
  }

  /// 둘 다 꺼지면 권한 안내도 거둔다(쓰지 않는 기능의 안내다).
  void _clearDeniedIfOff() {
    if (_show != true && _mirror != true) {
      _denied = false;
      _want = null;
    }
  }

  Future<void> _disableShow() async {
    await _settings.setShowEnabled(false);
    if (mounted) {
      setState(() {
        _show = false;
        _clearDeniedIfOff();
      });
    }
    ref.invalidate(deviceEventsProvider);
  }

  Future<void> _disableMirror() async {
    await _settings.setMirrorEnabled(false);
    if (mounted) {
      setState(() {
        _mirror = false;
        _noWritable = false;
        _clearDeniedIfOff();
      });
    }
  }

  void _onShow(bool value) =>
      _run(() => value ? _enableShow() : _disableShow());

  void _onMirror(bool value) {
    if (!value) {
      _run(_disableMirror);
      return;
    }
    setState(() => _noWritable = false);
    _run(_enableMirror);
  }

  void _onRetry() => _run(() async {
    switch (_want) {
      case _Want.show:
        await _enableShow();
      case _Want.mirror:
        await _enableMirror();
      case null:
        // 켜 둔 채 권한만 거둬졌다 — 다시 묻고 목록을 새로 읽는다.
        if (!await _ensurePermission()) return;
        await _loadCalendars();
        ref.invalidate(deviceEventsProvider);
    }
  });

  Future<void> _setCalendar(String id, bool on) async {
    final ids = {..._ids};
    on ? ids.add(id) : ids.remove(id);
    setState(() => _ids = ids);
    await _settings.setCalendarIds(ids.toList());
    ref.invalidate(deviceEventsProvider);
  }

  Future<void> _setMirrorCalendar(String? id) async {
    if (id == null || id == _mirrorId) return;
    setState(() => _mirrorId = id);
    await _settings.setMirrorCalendarId(id);
  }

  Widget _note(String text) => ListTile(
    leading: const SizedBox.square(dimension: 24),
    title: Text(
      keepAll(text),
      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (!ref.watch(deviceCalendarGatewayProvider).supported) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final calendars = _calendars ?? const <DeviceCalendarInfo>[];
    final writable = _writable;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Divider(),
        ListTile(
          title: Text(
            l.setDeviceCal,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.calendar_month_outlined),
          title: Text(keepAll(l.setDeviceCalShow)),
          subtitle: Text(keepAll(l.setDeviceCalShowSub)),
          value: _show ?? false,
          onChanged: _show == null || _busy ? null : _onShow,
        ),
        if (_show == true && !_denied) ...[
          if (_calendars != null && calendars.isEmpty)
            _note(l.setDeviceCalNone),
          for (final c in calendars)
            CheckboxListTile(
              secondary: _CalendarDot(color: c.color),
              title: Text(c.name),
              subtitle: c.accountName == null || c.accountName == c.name
                  ? null
                  : Text(c.accountName!),
              value: _ids.contains(c.id),
              onChanged: (v) => _setCalendar(c.id, v ?? false),
            ),
        ],
        SwitchListTile(
          secondary: const Icon(Icons.edit_calendar_outlined),
          title: Text(keepAll(l.setDeviceCalMirror)),
          subtitle: Text(keepAll(l.setDeviceCalMirrorSub)),
          value: _mirror ?? false,
          onChanged: _mirror == null || _busy ? null : _onMirror,
        ),
        if (_noWritable) _note(l.setDeviceCalNoWritable),
        if (_mirror == true && !_denied && writable.isNotEmpty) ...[
          ListTile(
            leading: const SizedBox.square(dimension: 24),
            title: Text(l.setDeviceCalTarget),
            subtitle: DropdownButton<String>(
              isExpanded: true,
              value: writable.any((c) => c.id == _mirrorId) ? _mirrorId : null,
              items: [
                for (final c in writable)
                  DropdownMenuItem(
                    value: c.id,
                    child: Text(
                      c.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: _busy ? null : _setMirrorCalendar,
            ),
          ),
          // 계정 캘린더면 OS 가 그 계정 서버로 동기화한다 — 고를 때 알린다.
          _note(l.setDeviceCalTargetNote),
        ],
        if (_denied)
          ListTile(
            leading: Icon(Icons.error_outline, color: scheme.error),
            title: Semantics(
              liveRegion: true,
              child: Text(keepAll(l.setDeviceCalDenied)),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: OutlinedButton(
                  onPressed: _busy ? null : _onRetry,
                  child: Text(l.setDeviceCalRetry),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

/// 캘린더 색 견본(24dp 칸에 14dp 원) — 이름이 옆에 있어 장식이다.
class _CalendarDot extends StatelessWidget {
  const _CalendarDot({required this.color});

  final int? color;

  @override
  Widget build(BuildContext context) {
    final c = color;
    return SizedBox.square(
      dimension: 24,
      child: Center(
        child: Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: c == null
                ? Theme.of(context).colorScheme.outline
                : Color(c | 0xFF000000),
          ),
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';
import 'device_calendar_gateway.dart';
import 'device_calendar_provider.dart';
import 'device_event_rows.dart';

/// 기기 일정의 캘린더 이름 — 이름이 없으면 '기기 캘린더'.
String deviceCalendarName(AppLocalizations l, Map<String, dynamic> event) {
  final name = (event['calendar_name'] as String?)?.trim();
  return name == null || name.isEmpty ? l.calDeviceSource : name;
}

/// 목록·하루 목록의 기기 일정 한 줄 — 읽기 전용. 누르거나 길게 누르면 작은 상세 시트이고,
/// 밀기·수정·삭제 시트·메뉴는 없다. 채우지 않은 카드·진한 테두리·캘린더 이름으로 앱 일정과
/// 구별한다(캘린더 색 띠만으로 알리지 않는다).
class DeviceEventTile extends StatelessWidget {
  const DeviceEventTile({super.key, required this.event});

  final Map<String, dynamic> event;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final l = AppLocalizations.of(context)!;
    final time = event['time'] as String?;
    final endTime = event['end_time'] as String?;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Card(
        margin: EdgeInsets.zero,
        elevation: 0,
        color: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(AppRadius.lg),
          side: BorderSide(color: scheme.outline),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => showDeviceEventSheet(context, event),
          onLongPress: () => showDeviceEventSheet(context, event),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: Row(
              children: [
                // 앱 일정 줄과 같은 시간 칸 — 세로로 훑을 때 시각이 한 줄에 선다.
                SizedBox(
                  width: MediaQuery.textScalerOf(context).scale(48),
                  child: Text(
                    time == null
                        ? l.calAllDay
                        : endTime == null
                        ? time
                        : '$time\n~$endTime',
                    textAlign: TextAlign.center,
                    style: text.labelMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      fontFeatures: const [FontFeature.tabularFigures()],
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Container(
                  width: 4,
                  height: 36,
                  decoration: BoxDecoration(
                    color: deviceCalendarColor(event) ?? scheme.outline,
                    borderRadius: BorderRadius.circular(AppRadius.xs),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        event['title'] as String? ?? '',
                        style: const TextStyle(fontWeight: FontWeight.w600),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Icon(
                            Icons.calendar_month_outlined,
                            size: 14,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              deviceCalendarName(l, event),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 기기 일정 상세 시트 — 제목·날짜와 시각·캘린더 이름(·메모). 고치기·지우기는 없고
/// 기기 캘린더 앱에서 여는 버튼만 있다.
Future<void> showDeviceEventSheet(
  BuildContext context,
  Map<String, dynamic> event,
) {
  final gateway = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(deviceCalendarGatewayProvider);
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (_) => DeviceEventSheet(event: event, gateway: gateway),
  );
}

class DeviceEventSheet extends StatefulWidget {
  const DeviceEventSheet({
    super.key,
    required this.event,
    required this.gateway,
  });

  final Map<String, dynamic> event;
  final DeviceCalendarGateway gateway;

  @override
  State<DeviceEventSheet> createState() => _DeviceEventSheetState();
}

class _DeviceEventSheetState extends State<DeviceEventSheet> {
  bool _opening = false;

  /// 열지 못했다 — 시트 안에 알린다(시트 뒤의 스낵바는 보이지 않는다).
  bool _failed = false;

  Future<void> _open() async {
    setState(() {
      _opening = true;
      _failed = false;
    });
    final e = widget.event;
    final ms = e['start_ms'] as int?;
    final ok = await widget.gateway.openEvent(
      eventId: e['device_id'] as String? ?? '',
      start: ms == null
          ? DateTime.parse(e['date'] as String)
          : DateTime.fromMillisecondsSinceEpoch(ms),
    );
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _opening = false;
      _failed = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final e = widget.event;
    final locale = Localizations.localeOf(context).toString();
    final date = DateFormat.MMMEd(
      locale,
    ).format(DateTime.parse(e['date'] as String));
    final time = e['time'] as String?;
    final end = e['end_time'] as String?;
    final when = time == null
        ? l.calAllDay
        : end == null
        ? time
        : '$time–$end';
    final memo = (e['memo'] as String?)?.trim();
    final color = deviceCalendarColor(e);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              e['title'] as String? ?? '',
              style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            _InfoRow(
              leading: Icon(
                Icons.schedule,
                size: 18,
                color: scheme.onSurfaceVariant,
              ),
              text: '$date · $when',
            ),
            const SizedBox(height: 6),
            _InfoRow(
              leading: color == null
                  ? Icon(
                      Icons.calendar_month_outlined,
                      size: 18,
                      color: scheme.onSurfaceVariant,
                    )
                  : Container(
                      width: 12,
                      height: 12,
                      decoration: BoxDecoration(
                        color: color,
                        shape: BoxShape.circle,
                      ),
                    ),
              text: deviceCalendarName(l, e),
            ),
            if (memo != null && memo.isNotEmpty) ...[
              const SizedBox(height: 6),
              _InfoRow(
                leading: Icon(
                  Icons.notes,
                  size: 18,
                  color: scheme.onSurfaceVariant,
                ),
                text: memo,
              ),
            ],
            const SizedBox(height: 16),
            Text(
              keepAll(l.calDeviceNote),
              style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton.tonalIcon(
                onPressed: _opening ? null : _open,
                icon: const Icon(Icons.open_in_new),
                label: Text(l.calDeviceOpen),
              ),
            ),
            if (_failed)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    keepAll(l.calDeviceOpenFailed),
                    style: text.bodySmall?.copyWith(color: scheme.error),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// 상세 시트의 한 줄 — 아이콘(또는 캘린더 색 점) + 글. 길면 줄을 바꾼다.
class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.leading, required this.text});

  final Widget leading;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 24,
          height: MediaQuery.textScalerOf(context).scale(20),
          child: Center(child: leading),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
        ),
      ],
    );
  }
}

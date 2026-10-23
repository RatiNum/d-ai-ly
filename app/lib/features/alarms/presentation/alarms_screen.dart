import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/alarm_provider.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/quick/quick_kind_bar.dart';
import '../../../shared/widgets/action_sheet.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../../shared/widgets/swipe_background.dart';
import '../../input/data/function_dispatcher.dart' show FunctionDispatcher;
import '../../quick/quick_entry.dart';
import '../data/alarm_choices.dart';
import '../data/alarm_scheduler.dart';
import '../data/alarm_store.dart';
import '../widgets/quick_alarm_sheet.dart';

/// 설정 > 맞춘 알람 — 입력·알람 간편 입력으로 맞춘 알람을 보고, 고치고, 끈다.
///
/// '+' 는 알람 간편 입력, 줄을 누르면 고치기(채운 간편 입력), 왼쪽으로 밀거나 끄기 버튼을
/// 누르면 끄기('되돌리기'로 같은 알람을 다시 건다). 길게 누르면 같은 동작을 시트로 고른다.
class AlarmsScreen extends ConsumerStatefulWidget {
  const AlarmsScreen({super.key});

  @override
  ConsumerState<AlarmsScreen> createState() => _AlarmsScreenState();
}

enum _RowAction { edit, off }

class _AlarmsScreenState extends ConsumerState<AlarmsScreen> {
  /// 밀어서 끈 알람 — 목록이 다시 읽히기 전에 걷는다(밀려난 Dismissible 이 트리에 남으면
  /// 안 된다). 되돌리면 다시 보인다.
  final _swiped = <int>{};

  /// 알람을 끄고 '알람을 껐어요' + 되돌리기(같은 알람을 다시 건다).
  Future<void> _turnOff(SavedAlarm alarm) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final store = container.read(alarmStoreProvider);
    final platform = container.read(alarmPlatformProvider);
    // 목록은 저장소가 바뀌었다고 알려 와 저절로 다시 읽는다.
    await turnOffAlarm(alarm.id, store: store, cancel: platform.cancel);
    showAppSnack(
      messenger,
      l.alarmTurnedOff,
      replace: true,
      actionLabel: l.commonUndo,
      onAction: () async {
        if (mounted) setState(() => _swiped.remove(alarm.id));
        try {
          final back = await restoreAlarm(
            alarm,
            store: store,
            now: container.read(alarmClockProvider)(),
            schedule: platform.schedule,
            scheduleOnce: platform.scheduleOnce,
          );
          showAppSnack(
            messenger,
            back == null ? l.alarmUnavailable : l.alarmRestored,
            tone: back == null ? SnackTone.error : SnackTone.info,
            replace: true,
          );
        } catch (e) {
          debugPrint('alarm restore error: $e');
          showAppSnack(
            messenger,
            l.errorMsg,
            tone: SnackTone.error,
            replace: true,
          );
        }
      },
    );
  }

  Future<void> _edit(SavedAlarm alarm) =>
      QuickAlarmSheet.show(context, edit: alarm);

  Future<void> _actions(SavedAlarm alarm) async {
    final l = AppLocalizations.of(context)!;
    final action = await showActionSheet(context, [
      SheetAction(_RowAction.edit, Icons.edit_outlined, l.commonEdit),
      SheetAction(
        _RowAction.off,
        Icons.alarm_off_outlined,
        l.alarmTurnOff,
        destructive: true,
      ),
    ]);
    if (!mounted) return;
    switch (action) {
      case _RowAction.edit:
        await _edit(alarm);
      case _RowAction.off:
        await _turnOff(alarm);
      case null:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final alarms = ref.watch(savedAlarmsProvider);
    // 목록에서 빠진 알람은 더 걸러 둘 필요가 없다(같은 id 가 다시 쓰여도 보이게).
    ref.listen(savedAlarmsProvider, (_, next) {
      final ids = next.value?.map((a) => a.id).toSet();
      if (ids != null) _swiped.retainAll(ids);
    });
    return Scaffold(
      appBar: AppBar(title: Text(l.setAlarms)),
      floatingActionButton: FloatingActionButton(
        tooltip: l.alarmsAdd,
        onPressed: () => openQuickEntry(context, QuickEntryKind.alarm),
        child: const Icon(Icons.add),
      ),
      body: switch (alarms) {
        AsyncData(:final value) when value.isEmpty => EmptyState(
          icon: Icons.alarm_off_outlined,
          title: l.alarmsEmpty,
          subtitle: l.alarmsEmptySub,
        ),
        AsyncData(:final value) => ListView(
          // 마지막 줄의 끄기 버튼이 '+' 버튼에 가리지 않게.
          padding: const EdgeInsets.only(bottom: 88),
          children: [
            for (final a in value)
              if (!_swiped.contains(a.id)) _row(context, a),
          ],
        ),
        AsyncError() => EmptyState(
          icon: Icons.error_outline,
          title: l.errorMsg,
        ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  /// 한 줄 — 누르면 고치기, 왼쪽으로 밀면 끄기, 길게 누르면 동작 시트.
  Widget _row(BuildContext context, SavedAlarm a) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final korean = Localizations.localeOf(context).languageCode == 'ko';
    return Dismissible(
      key: ValueKey('alarm-${a.id}'),
      direction: DismissDirection.endToStart,
      background: SwipeBackground(
        icon: Icons.alarm_off_outlined,
        label: l.alarmTurnOff,
        color: scheme.error,
        foreground: scheme.onError,
        alignment: Alignment.centerRight,
      ),
      onDismissed: (_) {
        setState(() => _swiped.add(a.id));
        _turnOff(a);
      },
      child: ListTile(
        leading: Icon(a.repeats ? Icons.repeat : Icons.alarm),
        title: Text(
          FunctionDispatcher.alarmTitle(a.label, l.inputAlarmDefaultLabel) ??
              l.inputAlarmDefaultLabel,
        ),
        subtitle: Text(keepAll(alarmWhenText(a, l, korean: korean))),
        onTap: () => _edit(a),
        onLongPress: () => _actions(a),
        trailing: IconButton(
          tooltip: l.alarmTurnOff,
          icon: const Icon(Icons.alarm_off_outlined),
          onPressed: () => _turnOff(a),
        ),
      ),
    );
  }
}

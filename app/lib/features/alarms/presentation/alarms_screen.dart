import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/alarm_provider.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/empty_state.dart';
import '../../input/data/applied_record.dart';
import '../../input/data/function_dispatcher.dart' show FunctionDispatcher;
import '../../input/data/input_result_summary.dart' show describeAlarmWhen;
import '../data/alarm_store.dart';

/// 설정 > 맞춘 알람 — 입력으로 맞춘 알람을 보고 하나씩 끈다.
class AlarmsScreen extends ConsumerWidget {
  const AlarmsScreen({super.key});

  Future<void> _turnOff(
    BuildContext context,
    WidgetRef ref,
    SavedAlarm alarm,
  ) async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    // 목록은 저장소가 바뀌었다고 알려 와 저절로 다시 읽는다.
    await turnOffAlarm(alarm.id, store: ref.read(alarmStoreProvider));
    showAppSnack(messenger, l.alarmTurnedOff, replace: true);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final korean = Localizations.localeOf(context).languageCode == 'ko';
    final alarms = ref.watch(savedAlarmsProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.setAlarms)),
      body: switch (alarms) {
        AsyncData(:final value) when value.isEmpty => EmptyState(
          icon: Icons.alarm_off_outlined,
          title: l.alarmsEmpty,
          subtitle: l.alarmsEmptySub,
        ),
        AsyncData(:final value) => ListView(
          children: [
            for (final a in value)
              ListTile(
                leading: Icon(a.repeats ? Icons.repeat : Icons.alarm),
                title: Text(
                  FunctionDispatcher.alarmTitle(
                        a.label,
                        l.inputAlarmDefaultLabel,
                      ) ??
                      l.inputAlarmDefaultLabel,
                ),
                subtitle: Text(
                  keepAll(
                    describeAlarmWhen(
                      AppliedRecord(
                        kind: 'alarm',
                        id: a.id,
                        date: a.date,
                        time: a.time,
                        repeat: a.repeat,
                      ),
                      l,
                      korean: korean,
                    ),
                  ),
                ),
                trailing: IconButton(
                  tooltip: l.alarmTurnOff,
                  icon: const Icon(Icons.alarm_off_outlined),
                  onPressed: () => _turnOff(context, ref, a),
                ),
              ),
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
}

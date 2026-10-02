import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/settings/app_prefs.dart';
import 'settings_provider.dart';

/// 캘린더 탭의 뷰(제안서 7주 '뷰 선택').
enum CalendarView { month, week, threeDay, list }

/// 가계부 탭의 뷰.
enum MoneyView { list, calendar, category, weekly }

/// 탭 뷰 선택 — 바꾸면 바로 저장하고 다음 실행에도 그 뷰로 연다.
class ViewModeController<T extends Enum> extends StateNotifier<T> {
  ViewModeController(this._prefs, this._tab, this._values, T initial)
    : super(initial) {
    _load();
  }

  final AppPrefs _prefs;
  final String _tab;
  final List<T> _values;

  Future<void> _load() async {
    try {
      final saved = await _prefs.viewChoice(_tab);
      if (saved == null || !mounted) return;
      for (final v in _values) {
        if (v.name == saved) state = v;
      }
    } catch (_) {
      // 설정을 못 읽으면 기본 뷰.
    }
  }

  Future<void> set(T value) async {
    state = value;
    try {
      await _prefs.setViewChoice(_tab, value.name);
    } catch (_) {}
  }
}

final calendarViewProvider =
    StateNotifierProvider<ViewModeController<CalendarView>, CalendarView>(
      (ref) => ViewModeController(
        ref.watch(appPrefsProvider),
        'calendar',
        CalendarView.values,
        CalendarView.month,
      ),
    );

final moneyViewProvider =
    StateNotifierProvider<ViewModeController<MoneyView>, MoneyView>(
      (ref) => ViewModeController(
        ref.watch(appPrefsProvider),
        'expenses',
        MoneyView.values,
        MoneyView.list,
      ),
    );

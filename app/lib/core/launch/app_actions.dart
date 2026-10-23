import 'package:flutter/foundation.dart' show visibleForTesting;

/// 앱 밖에서 들어온 요청 — 알림 버튼, 바로가기, 공유 — 를 셸이 수행할 수 있는 한 가지
/// 동작으로 적은 것. 요청하는 쪽(알림 핸들러 등)은 화면을 모르고, 셸이 떠 있을 때
/// [AppActionBus] 가 넘겨준다.
sealed class AppAction {
  const AppAction();
}

/// 탭을 연다. 순서는 [AppShell] 의 탭 순서(홈·목표·캘린더·가계부).
class OpenTab extends AppAction {
  const OpenTab(this.index);

  static const home = OpenTab(0);
  static const goals = OpenTab(1);
  static const calendar = OpenTab(2);
  static const expenses = OpenTab(3);

  final int index;
}

/// 간편 입력 시트를 연다. [kind] 는 'expense' | 'income'.
class OpenQuickMoney extends AppAction {
  const OpenQuickMoney({this.kind = 'expense', this.category});

  final String kind;
  final String? category;
}

/// 일정 입력 폼을 연다.
class OpenEventForm extends AppAction {
  const OpenEventForm();
}

/// 일정 간편 입력 시트(제목 타일 → 날짜·시각 칩)를 연다 — 아이콘 바로가기 '일정 추가'.
class OpenQuickEvent extends AppAction {
  const OpenQuickEvent();
}

/// 통합 검색 화면을 연다.
class OpenSearch extends AppAction {
  const OpenSearch();
}

/// 다른 앱에서 공유받은 사진을 영수증·일정 사진 중 무엇으로 읽을지 묻는다. [path] 는 앱
/// 캐시에 복사해 둔 파일이다(읽고 나면 지운다).
class ReadSharedImage extends AppAction {
  const ReadSharedImage(this.path);

  final String path;
}

/// 목표 상세 시트를 연다.
class OpenGoal extends AppAction {
  const OpenGoal(this.id);

  final int id;
}

/// 문장 한 줄을 입력바의 평소 경로로 보낸다(결과 스낵바·되돌리기 그대로).
class SubmitText extends AppAction {
  const SubmitText(this.text);

  final String text;
}

/// 할 일이 화면 밖(알림 버튼)에서 바뀌었다 — 목표·할 일 프로바이더를 다시 읽는다.
class RefreshTasks extends AppAction {
  const RefreshTasks();
}

/// 동작을 받아 수행했으면 true. false 면 다음 수신자에게 넘어간다.
typedef AppActionHandler = bool Function(AppAction action);

/// 앱 동작 통로. 수신자(셸·입력바)가 등록 순서대로 동작을 받고, 받는 수신자가 아직
/// 없으면(앱이 알림으로 막 켜져 화면이 뜨기 전) 들고 있다가 수신자가 등록되는 순간
/// 넘긴다 — 알림에서 온 답이 첫 화면보다 먼저 와도 버려지지 않는다.
class AppActionBus {
  AppActionBus._();

  static final AppActionBus instance = AppActionBus._();

  final List<AppActionHandler> _handlers = [];
  final List<AppAction> _queue = [];

  /// 아직 받은 수신자가 없는 동작.
  List<AppAction> get pending => List.unmodifiable(_queue);

  void dispatch(AppAction action) {
    if (_offer(action)) return;
    _queue.add(action);
  }

  void submitText(String text) => dispatch(SubmitText(text));

  void addHandler(AppActionHandler handler) {
    _handlers.add(handler);
    _drain();
  }

  void removeHandler(AppActionHandler handler) {
    _handlers.remove(handler);
  }

  bool _offer(AppAction action) {
    for (final h in List.of(_handlers)) {
      if (h(action)) return true;
    }
    return false;
  }

  void _drain() {
    if (_queue.isEmpty) return;
    final waiting = List.of(_queue);
    _queue.clear();
    for (final action in waiting) {
      if (!_offer(action)) _queue.add(action);
    }
  }

  @visibleForTesting
  void debugReset() {
    _handlers.clear();
    _queue.clear();
  }
}

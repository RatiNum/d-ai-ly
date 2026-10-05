import 'package:flutter/widgets.dart';

/// 앱 트리를 통째로 다시 만든다 — 기기 기록 전체 삭제·백업 복원처럼 DB 전체가 바뀐 뒤,
/// 화면마다 프로바이더를 골라 무효화하는 대신 ProviderScope 째 새로 만든다(남는 캐시 없음).
/// 앱 시작 작업(정기 생성·알림 재예약·넛지 점검)도 새 상태로 한 번 더 돈다.
class AppRestart extends StatefulWidget {
  const AppRestart({super.key, required this.child});

  final Widget child;

  /// [notice] 는 새 트리의 첫 화면이 스낵바로 띄운다(옛 트리의 스낵바는 같이 사라지므로).
  static void restart(BuildContext context, {String? notice}) {
    _pendingNotice = notice;
    context.findAncestorStateOfType<_AppRestartState>()?.restart();
  }

  static String? _pendingNotice;

  /// 다시 만든 뒤 띄울 안내를 한 번만 꺼낸다(MainScreen 이 부른다).
  static String? takeNotice() {
    final n = _pendingNotice;
    _pendingNotice = null;
    return n;
  }

  @override
  State<AppRestart> createState() => _AppRestartState();
}

class _AppRestartState extends State<AppRestart> {
  Key _key = UniqueKey();

  void restart() => setState(() => _key = UniqueKey());

  @override
  Widget build(BuildContext context) =>
      KeyedSubtree(key: _key, child: widget.child);
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/constants/demo_flags.dart';
import '../../core/theme/app_tokens.dart';
import '../../l10n/app_localizations.dart';
import '../keep_all.dart';

/// ⌘ 를 쓰는 플랫폼(macOS·iPad 하드웨어 키보드). 그 밖은 Ctrl.
bool get usesCommandKey => switch (defaultTargetPlatform) {
  TargetPlatform.macOS || TargetPlatform.iOS => true,
  _ => false,
};

/// 툴팁에 단축키를 덧붙이는 플랫폼 — 하드웨어 키보드가 기본인 데스크톱만.
bool get showsShortcutHints => switch (defaultTargetPlatform) {
  TargetPlatform.macOS ||
  TargetPlatform.windows ||
  TargetPlatform.linux => true,
  _ => false,
};

/// 앱 셸 단축키 하나 — 글쇠와 화면에 적는 이름.
@immutable
class ShellKey {
  const ShellKey(this.key, this.label);

  final LogicalKeyboardKey key;
  final String label;

  /// macOS 는 ⌘, 그 밖은 Ctrl. 꾹 누르고 있어도 한 번만 동작한다.
  SingleActivator get activator => SingleActivator(
    key,
    meta: usesCommandKey,
    control: !usesCommandKey,
    includeRepeats: false,
  );

  /// '⌘K' · 'Ctrl+K'.
  String get display => usesCommandKey ? '⌘$label' : 'Ctrl+$label';

  /// 스크린리더가 읽는 이름('Command K').
  String get spoken => usesCommandKey ? 'Command $label' : 'Control $label';
}

/// 셸 단축키 목록. 탭 번호는 탭바 순서(홈·목표·캘린더·가계부)다.
abstract final class ShellKeys {
  static const search = ShellKey(LogicalKeyboardKey.keyK, 'K');
  static const find = ShellKey(LogicalKeyboardKey.keyF, 'F');
  static const quickMoney = ShellKey(LogicalKeyboardKey.keyN, 'N');
  static const focusInput = ShellKey(LogicalKeyboardKey.keyL, 'L');
  static const settings = ShellKey(LogicalKeyboardKey.comma, ',');
  static const help = ShellKey(LogicalKeyboardKey.slash, '/');
  static const tabs = [
    ShellKey(LogicalKeyboardKey.digit1, '1'),
    ShellKey(LogicalKeyboardKey.digit2, '2'),
    ShellKey(LogicalKeyboardKey.digit3, '3'),
    ShellKey(LogicalKeyboardKey.digit4, '4'),
  ];
}

/// 툴팁 끝에 단축키를 붙인다 — 데스크톱에서만('검색 (⌘K)'). 휴대폰은 그대로.
String withShortcut(AppLocalizations l, String label, ShellKey key) =>
    showsShortcutHints ? l.tooltipWithShortcut(label, key.display) : label;

/// 셸이 입력창으로 초점을 보내라고 알리는 신호(⌘L). 입력바가 듣는다.
class FocusRequest extends ChangeNotifier {
  void request() => notifyListeners();
}

/// 앱 셸 단축키 — 셸(탭 화면·입력바) 어디에 초점이 있든 동작한다. ⌘·Ctrl 조합은
/// 글자를 치지 않으므로 입력창 안에서도 가로챈다.
///
/// 셸 위에 시트·다른 화면이 떠 있으면 초점이 그쪽에 있어 동작하지 않는다. 잠금 덮개가
/// 덮여 있으면 셸이 초점을 받지 못해(ExcludeFocus) 역시 동작하지 않는다.
///
/// 키 입력은 초점이 있는 곳에서 위로만 올라가므로, 셸이 초점을 쥐고 있게 한다 — 처음
/// 뜰 때, 그리고 초점이 셸 위쪽(루트·라우트)으로 떨어지면(잠금 해제·입력창 밖 클릭)
/// 셸이 다시 가져간다. 시연 레이아웃은 칸마다 셸이 있어, 마우스로 누른 칸이 초점을
/// 가져간다. 그래서 탭 옮기기를 포함한 단축키는 **마지막으로 누르거나 입력한 칸**에서
/// 동작한다(모든 칸 위로 떨어진 초점은 그 칸이 되찾는다).
class ShellShortcuts extends StatefulWidget {
  const ShellShortcuts({
    super.key,
    required this.onSearch,
    required this.onQuickMoney,
    required this.onFocusInput,
    required this.onTab,
    required this.onSettings,
    required this.onHelp,
    required this.child,
  });

  final VoidCallback onSearch;
  final VoidCallback onQuickMoney;
  final VoidCallback onFocusInput;
  final ValueChanged<int> onTab;
  final VoidCallback onSettings;
  final VoidCallback onHelp;
  final Widget child;

  @override
  State<ShellShortcuts> createState() => _ShellShortcutsState();
}

class _ShellShortcutsState extends State<ShellShortcuts> {
  final _scope = FocusScopeNode(debugLabel: 'app shell');
  ModalRoute<Object?>? _route;

  /// 마지막으로 초점을 가졌던 셸 — 초점이 여러 칸 위로 떨어지면 이 셸만 되찾는다.
  static _ShellShortcutsState? _last;

  @override
  void initState() {
    super.initState();
    _scope.addListener(_noteFocus);
    FocusManager.instance.addListener(_reclaim);
    // 첫 프레임 뒤 초점을 받는다(잠금 덮개 아래면 받지 못하고, 풀릴 때 되찾는다).
    WidgetsBinding.instance.addPostFrameCallback((_) => _reclaim());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _route = ModalRoute.of(context);
  }

  @override
  void dispose() {
    FocusManager.instance.removeListener(_reclaim);
    if (identical(_last, this)) _last = null;
    _scope.dispose();
    super.dispose();
  }

  void _noteFocus() {
    if (_scope.hasFocus) _last = this;
  }

  /// 초점이 이 셸 위쪽에 떨어져 있고(아무 데도 없거나 루트·라우트), 셸이 맨 위 화면이며
  /// 초점을 받을 수 있을 때.
  bool _wants(FocusNode? primary) =>
      mounted &&
      _scope.context != null &&
      !_scope.hasFocus &&
      (primary == null || _scope.ancestors.contains(primary)) &&
      (_route?.isCurrent ?? true) &&
      _scope.canRequestFocus;

  void _reclaim() {
    final primary = FocusManager.instance.primaryFocus;
    if (!_wants(primary)) return;
    final last = _last;
    if (last != null && !identical(last, this) && last._wants(primary)) return;
    _last = this;
    // 셸 자체만 — 예전에 쓰던 입력창까지 되살려 휴대폰 키보드가 올라오지 않게.
    _scope.requestScopeFocus();
  }

  /// 시연 레이아웃: 누른 칸이 키보드 초점을 가져간다(누른 것이 입력창이면 그다음에
  /// 입력창이 초점을 받는다).
  void _claim(PointerDownEvent _) {
    if (!_scope.hasFocus && _scope.canRequestFocus) _scope.requestScopeFocus();
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    return CallbackShortcuts(
      bindings: {
        ShellKeys.search.activator: w.onSearch,
        ShellKeys.find.activator: w.onSearch,
        ShellKeys.quickMoney.activator: w.onQuickMoney,
        ShellKeys.focusInput.activator: w.onFocusInput,
        for (var i = 0; i < ShellKeys.tabs.length; i++)
          ShellKeys.tabs[i].activator: () => w.onTab(i),
        ShellKeys.settings.activator: w.onSettings,
        ShellKeys.help.activator: w.onHelp,
      },
      child: FocusScope(
        node: _scope,
        child: Listener(onPointerDown: _claim, child: w.child),
      ),
    );
  }
}

/// '단축키' 도움말 시트(⌘/).
Future<void> showShortcutHelp(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) => const ShortcutHelpSheet(),
    );

class ShortcutHelpSheet extends StatelessWidget {
  const ShortcutHelpSheet({super.key});

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final tt = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final tabNames = [l.navHome, l.navGoals, l.navCalendar, l.navExpenses];
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      children: [
        Text(
          l.shortcutsTitle,
          style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        _ShortcutRow(
          label: l.tooltipSearch,
          keys: [ShellKeys.search, ShellKeys.find],
          alternatives: true,
        ),
        _ShortcutRow(
          label: l.shortcutsQuickExpense,
          keys: const [ShellKeys.quickMoney],
        ),
        _ShortcutRow(
          label: l.shortcutsFocusInput,
          keys: const [ShellKeys.focusInput],
        ),
        _ShortcutRow(
          label: l.shortcutsTabs,
          detail: tabNames.join(' · '),
          keys: ShellKeys.tabs,
        ),
        _ShortcutRow(
          label: l.tooltipSettings,
          keys: const [ShellKeys.settings],
        ),
        _ShortcutRow(label: l.shortcutsHelp, keys: const [ShellKeys.help]),
        const SizedBox(height: 8),
        for (final note in [
          l.shortcutsRightClickNote,
          if (demoStage) l.shortcutsDemoNote,
        ])
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              keepAll(note),
              style: AppType.size(
                tt.bodySmall,
              ).copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
      ],
    );
  }
}

/// 이름(왼쪽)과 글쇠(오른쪽). 좁은 폭·큰 글자에서는 글쇠가 다음 줄로 내려간다.
class _ShortcutRow extends StatelessWidget {
  const _ShortcutRow({
    required this.label,
    required this.keys,
    this.detail,
    this.alternatives = false,
  });

  final String label;
  final String? detail;
  final List<ShellKey> keys;

  /// 글쇠 사이에 '또는'을 넣는다(아니면 순서대로 늘어놓는다).
  final bool alternatives;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final tt = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final caps = <Widget>[
      for (var i = 0; i < keys.length; i++) ...[
        if (i > 0 && alternatives)
          Text(
            l.shortcutsOr,
            style: AppType.size(
              tt.bodySmall,
            ).copyWith(color: scheme.onSurfaceVariant),
          ),
        _Keycap(keys[i]),
      ],
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 6,
        children: [
          Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(keepAll(label), style: AppType.size(tt.bodyMedium)),
              if (detail != null)
                Text(
                  keepAll(detail!),
                  style: AppType.size(
                    tt.bodySmall,
                  ).copyWith(color: scheme.onSurfaceVariant),
                ),
            ],
          ),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: caps,
          ),
        ],
      ),
    );
  }
}

class _Keycap extends StatelessWidget {
  const _Keycap(this.shellKey);

  final ShellKey shellKey;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(AppRadius.xs),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Text(
        shellKey.display,
        semanticsLabel: shellKey.spoken,
        style: AppType.size(Theme.of(context).textTheme.labelMedium).copyWith(
          fontWeight: FontWeight.w600,
          color: scheme.onSurface,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

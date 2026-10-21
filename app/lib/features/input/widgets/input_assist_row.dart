import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart' show CustomSemanticsAction;

import '../../../core/theme/app_tokens.dart';
import '../../../shared/keep_all.dart';

/// 입력바 위의 작은 칩 — 되묻기 답·최근 입력·저장 직후 고치기가 같은 모양을 쓴다.
///
/// 입력바가 조용해야 해서 칩은 작게(compact·labelMedium), 색은 테마의 칩 색 그대로다.
/// [onLongPress] 는 길게 누르기 — 칩을 고치거나 숨기는 메뉴용이다.
class AssistChip extends StatelessWidget {
  const AssistChip({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.onLongPress,
    this.tooltip,
    this.semanticActions,
    this.focusNode,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;

  /// 누른 자리(전역 좌표)를 받는다 — 메뉴를 그 자리에 띄운다.
  final void Function(Offset globalPosition)? onLongPress;
  final String? tooltip;

  /// 스크린리더용 추가 동작(고쳐 쓰기·숨기기) — 길게 누르기 대신 고를 수 있는 길이다.
  final Map<CustomSemanticsAction, VoidCallback>? semanticActions;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    Widget chip = ActionChip(
      focusNode: focusNode,
      avatar: icon == null ? null : Icon(icon, size: 16),
      label: ConstrainedBox(
        // 긴 목표 제목 하나가 줄을 다 차지하지 않게.
        constraints: const BoxConstraints(maxWidth: 220),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
      labelStyle: AppType.size(text.labelMedium),
      onPressed: onPressed,
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      labelPadding: const EdgeInsets.symmetric(horizontal: 4),
    );
    if (tooltip != null) {
      // 길게 누르기는 메뉴 몫이다 — 툴팁은 마우스를 올렸을 때와 스크린리더에만.
      chip = Tooltip(
        message: tooltip,
        triggerMode: TooltipTriggerMode.manual,
        child: chip,
      );
    }
    final longPress = onLongPress;
    if (longPress != null) {
      chip = GestureDetector(
        onLongPressStart: (d) => longPress(d.globalPosition),
        child: chip,
      );
    }
    if (semanticActions != null) {
      chip = Semantics(customSemanticsActions: semanticActions, child: chip);
    }
    return chip;
  }
}

/// 칩 한 줄. 넘치면 가로로 민다 — 줄을 늘리면 입력바가 들썩인다. 데스크톱 마우스로도
/// 끌어 밀 수 있게 하고, 키보드 포커스가 가면 그 칩이 보이게 스크롤된다.
class AssistChipRow extends StatelessWidget {
  const AssistChipRow({super.key, required this.children, this.leading});

  final List<Widget> children;

  /// 줄 앞의 작은 표시(아이콘·이름표). 스크롤되지 않는다.
  final Widget? leading;

  @override
  Widget build(BuildContext context) {
    final row = ScrollConfiguration(
      behavior: ScrollConfiguration.of(
        context,
      ).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(width: 6),
              children[i],
            ],
          ],
        ),
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 6, 4, 0),
      child: leading == null
          ? row
          : Row(
              children: [
                leading!,
                const SizedBox(width: 6),
                Expanded(child: row),
              ],
            ),
    );
  }
}

/// 되묻기 질문 + 답 칩. × 로 내려놓는다.
class ClarifyPanel extends StatelessWidget {
  const ClarifyPanel({
    super.key,
    required this.question,
    required this.chips,
    required this.onCancel,
    required this.cancelTooltip,
  });

  final String question;
  final List<Widget> chips;
  final VoidCallback onCancel;
  final String cancelTooltip;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 0, 0),
          child: Row(
            children: [
              Icon(Icons.help_outline_rounded, size: 16, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                // 질문이 뜨면 스크린리더가 바로 읽는다(스낵바 대신 여기에만 뜰 때가 있다).
                child: Semantics(
                  liveRegion: true,
                  child: Text(
                    keepAll(question),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: text.bodySmall?.copyWith(color: scheme.onSurface),
                  ),
                ),
              ),
              IconButton(
                tooltip: cancelTooltip,
                visualDensity: VisualDensity.compact,
                iconSize: 18,
                icon: const Icon(Icons.close_rounded),
                onPressed: onCancel,
              ),
            ],
          ),
        ),
        if (chips.isNotEmpty) AssistChipRow(children: chips),
      ],
    );
  }
}

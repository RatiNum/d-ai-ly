import 'package:flutter/gestures.dart' show PointerDeviceKind;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../l10n/app_localizations.dart';
import '../../../providers/quick_money_provider.dart';
import '../data/quick_money_catalog.dart';

/// 폼에서 고른 분류 — 칩 하나 또는 '직접 입력'한 이름.
///
/// 칩은 간편 입력에 보이는 분류와 같다. 기타 칩은 이름이 없다(DB 에 NULL — 아무것도
/// 고르지 않은 것과 같다). 고치는 행의 분류가 간편 입력 목록에 없을 때: 분류 목록에 있는
/// 이름이면 그 칩을 앞에 하나 더 두고, 목록 밖의 이름(옛 이름 '급여' 포함)이면 '직접 입력'
/// 칸에 그대로 둔다 — 손대지 않으면 저장되는 이름도 그대로다.
class CategoryChoice extends ChangeNotifier {
  CategoryChoice(this.kind, String? initial, {required bool editing}) {
    final name = initial?.trim();
    QuickCategory? chip;
    if (name == null || name.isEmpty) {
      // 고치는 행의 미분류는 기타 칩으로 보인다. 새 기록은 아무것도 고르지 않은 채로 연다.
      chip = editing ? _otherOf(kind) : null;
    } else {
      chip = _byName(kind, name);
      if (chip == null) {
        _custom = true;
        text.text = name;
      }
    }
    _chip = chip;
    initialChip = chip;
  }

  final QuickMoneyKind kind;

  /// '직접 입력' 칸의 글자.
  final text = TextEditingController();

  /// 폼을 열 때 고른 칩 — 간편 입력 목록에 없으면 줄 앞에 따로 보인다.
  late final QuickCategory? initialChip;

  QuickCategory? _chip;
  bool _custom = false;

  bool get custom => _custom;

  bool isPicked(QuickCategory c) => !_custom && _chip?.id == c.id;

  /// 저장할 분류 이름. 기타·고르지 않음·빈 칸은 null.
  String? get value {
    if (_custom) {
      final t = text.text.trim();
      return t.isEmpty ? null : t;
    }
    return _chip?.name;
  }

  /// 칩을 고른다. 이미 고른 칩을 다시 누르면 고르지 않은 상태로.
  void pick(QuickCategory c) {
    if (isPicked(c)) {
      _chip = null;
    } else {
      _chip = c;
      _custom = false;
    }
    notifyListeners();
  }

  /// '직접 입력'을 켜거나 끈다.
  void toggleCustom() {
    _custom = !_custom;
    if (_custom) _chip = null;
    notifyListeners();
  }

  static QuickCategory? _byName(QuickMoneyKind kind, String name) {
    for (final c in catalogFor(kind)) {
      if (c.name == name) return c;
    }
    return null;
  }

  static QuickCategory? _otherOf(QuickMoneyKind kind) {
    for (final c in catalogFor(kind)) {
      if (c.isOther) return c;
    }
    return null;
  }

  @override
  void dispose() {
    text.dispose();
    super.dispose();
  }
}

/// 분류 칩 한 줄(가로로 민다) + '직접 입력'을 고르면 그 아래 이름 칸.
class CategoryChipField extends ConsumerStatefulWidget {
  const CategoryChipField({
    super.key,
    required this.choice,
    this.textInputAction = TextInputAction.done,
    this.onSubmitted,
  });

  final CategoryChoice choice;

  /// '직접 입력' 칸의 키보드 동작.
  final TextInputAction textInputAction;
  final ValueChanged<String>? onSubmitted;

  @override
  ConsumerState<CategoryChipField> createState() => _CategoryChipFieldState();
}

class _CategoryChipFieldState extends ConsumerState<CategoryChipField> {
  final _scroll = ScrollController();
  final _customFocus = FocusNode(debugLabel: 'categoryCustom');

  /// 열 때 고른 칩 — 줄 끝 쪽에 있어도 보이게 그 자리로 민다.
  final _initialKey = GlobalKey();
  late final String? _initialId = widget.choice.custom
      ? _customId
      : widget.choice.initialChip?.id;
  static const _customId = '\u0000custom';

  /// 사용자가 칩을 고르기 전까지만 처음 고른 칩으로 민다(저장된 목록이 늦게 와도).
  bool _touched = false;

  @override
  void initState() {
    super.initState();
    widget.choice.addListener(_changed);
    _scheduleReveal();
  }

  @override
  void dispose() {
    widget.choice.removeListener(_changed);
    _scroll.dispose();
    _customFocus.dispose();
    super.dispose();
  }

  void _changed() {
    if (mounted) setState(() {});
  }

  void _scheduleReveal() {
    if (_initialId == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _touched || !_scroll.hasClients) return;
      final box = _initialKey.currentContext?.findRenderObject();
      if (box is! RenderBox) return;
      final viewport = RenderAbstractViewport.maybeOf(box);
      if (viewport == null) return;
      final target = viewport
          .getOffsetToReveal(box, 0.5)
          .offset
          .clamp(0.0, _scroll.position.maxScrollExtent);
      _scroll.jumpTo(target);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final choice = widget.choice;
    final kind = choice.kind;
    ref.listen(quickCategoriesProvider(kind), (_, _) => _scheduleReveal());
    final visible = ref.watch(quickCategoriesProvider(kind));
    final extra = choice.initialChip;
    final chips = [
      if (extra != null && !visible.any((c) => c.id == extra.id)) extra,
      ...visible,
    ];
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 4),
          child: Text(
            l.categoryLabel,
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        // 마우스로도 끌어 밀 수 있게. 키보드 초점이 가면 그 칩이 보이게 굴러간다.
        ScrollConfiguration(
          behavior: ScrollConfiguration.of(
            context,
          ).copyWith(dragDevices: PointerDeviceKind.values.toSet()),
          child: SingleChildScrollView(
            controller: _scroll,
            scrollDirection: Axis.horizontal,
            child: Row(
              children: [
                for (final c in chips) ...[
                  ChoiceChip(
                    key: c.id == _initialId ? _initialKey : null,
                    avatar: Icon(c.icon, size: 18),
                    label: Text(c.name ?? l.otherCategory),
                    selected: choice.isPicked(c),
                    onSelected: (_) {
                      _touched = true;
                      choice.pick(c);
                    },
                  ),
                  const SizedBox(width: 6),
                ],
                ChoiceChip(
                  key: _initialId == _customId ? _initialKey : null,
                  avatar: const Icon(Icons.edit_outlined, size: 18),
                  label: Text(l.categoryCustom),
                  selected: choice.custom,
                  onSelected: (_) {
                    _touched = true;
                    choice.toggleCustom();
                  },
                ),
              ],
            ),
          ),
        ),
        if (choice.custom)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: TextField(
              controller: choice.text,
              focusNode: _customFocus,
              // 칩으로 켰을 때만 바로 쓰게 한다(고치는 행을 열 때는 아니다).
              autofocus: _touched,
              textInputAction: widget.textInputAction,
              onSubmitted: widget.onSubmitted,
              decoration: InputDecoration(
                labelText: l.categoryCustomHint,
                prefixIcon: const Icon(Icons.label_outline),
              ),
            ),
          ),
      ],
    );
  }
}

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/clock_provider.dart';
import '../../../providers/expenses_provider.dart';
import '../../../providers/goals_provider.dart';
import '../../../providers/home_refresh.dart';
import '../../../providers/quick_money_provider.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/widgets/tile_label.dart';
import '../../../shared/quick/quick_kind_bar.dart';
import '../../input/data/applied_record.dart';
import '../../input/data/input_result_summary.dart' show undoneMessage;
import '../../input/data/input_undo.dart';
import '../../suggestions/favorite_offers.dart';
import '../../usability/data/usability_probe.dart';
import '../data/quick_amount.dart';
import '../data/quick_money_catalog.dart';
import '../data/quick_money_saver.dart';
import '../data/quick_memo_suggest.dart';
import '../data/quick_order.dart';
import '../presentation/quick_category_editor.dart';
import 'expense_form.dart';
import 'income_form.dart';

/// 분류의 보이는 이름 — 미분류(기타)는 l10n 의 '기타'.
String quickCategoryLabel(AppLocalizations l, QuickCategory c) =>
    c.name ?? l.otherCategory;

/// 간편 입력 시트 — 1단계에서 분류를 고르고, 2단계에서 숫자판·금액 버튼으로 금액을
/// 넣어 바로 기록한다(지출·수입 공용). 1단계 첫 줄은 시트를 여는 시각에 자주 쓰는
/// 분류가 앞에 오고(quick_order — 열려 있는 동안은 자리를 바꾸지 않는다), 2단계 금액
/// 버튼은 그 분류에 자주 쓰는 금액에 맞추며(amount_steps), 메모 칸 아래에는 그 분류에서
/// 자주 쓴 메모가 칩으로 뜬다(memo_suggest).
///
/// 데스크톱(맥 시연 빌드)에서는 2단계에서 숫자 키가 금액으로 들어가고, Backspace 는
/// 한 자리 지우기, Enter 는 기록, Esc 는 1단계로 돌아간다. 메모 칸에 초점이 있거나
/// 한글을 조합하는 중에는 키를 가로채지 않는다.
class QuickMoneySheet extends ConsumerStatefulWidget {
  const QuickMoneySheet({
    super.key,
    this.initialKind = QuickMoneyKind.expense,
    this.initialCategory,
  });

  final QuickMoneyKind initialKind;

  /// 이 분류의 2단계(금액)로 바로 연다 — 홈 위젯 버튼처럼 분류를 알고 오는 길.
  /// 분류 이름('식비') 또는 열쇠('other'). 모르는 값이면 1단계.
  final String? initialCategory;

  /// 시트를 띄운다. 저장하면 시트를 닫고 '되돌리기' 스낵바를, '자세히 입력'을 고르면
  /// 그 종류의 폼 시트를 띄운다. 맨 위 칩 줄로 일정 같은 다른 종류를 고르면 시트를 닫고
  /// 그 종류를 돌려준다(여는 쪽이 이어서 연다 — openQuickEntry).
  static Future<QuickSwitch?> show(
    BuildContext context, {
    QuickMoneyKind kind = QuickMoneyKind.expense,
    String? initialCategory,
  }) async {
    // 시트가 닫힌 뒤에 쓸 것들은 미리 잡아 둔다(입력바가 그사이 다시 그려질 수 있다).
    final messenger = ScaffoldMessenger.of(context);
    final container = ProviderScope.containerOf(context, listen: false);
    final l = AppLocalizations.of(context)!;
    final result = await showModalBottomSheet<Object>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (_) =>
          QuickMoneySheet(initialKind: kind, initialCategory: initialCategory),
    );
    if (result is QuickSwitch) return result;
    if (result is QuickSaved) {
      UsabilityProbe.saved(UsabilityMethod.quick, [
        result.kind == QuickMoneyKind.expense ? 'expense' : 'income',
      ]);
      _announce(messenger, container, l, result);
    } else if (result is QuickMoneyKind && context.mounted) {
      final month = ym(container.read(currentDayProvider));
      if (result == QuickMoneyKind.expense) {
        await ExpenseFormSheet.show(context, month);
      } else {
        await IncomeFormSheet.show(context, month);
      }
    }
    return null;
  }

  /// '간식 3,500원을 기록했어요' + 되돌리기. 저축 목표에 배분된 수입은 되돌리면 넣은
  /// 돈도 영수증대로 뺀다.
  static void _announce(
    ScaffoldMessengerState messenger,
    ProviderContainer container,
    AppLocalizations l,
    QuickSaved saved,
  ) {
    final records = [
      AppliedRecord(
        kind: saved.kind == QuickMoneyKind.expense ? 'expense' : 'income',
        id: saved.id,
        date: saved.date,
        amount: saved.amount,
        month: saved.month,
        category: saved.category.name,
        saving: saved.saving,
      ),
    ];
    final undo = canUndoAll(records);
    showAppSnack(
      messenger,
      l.quickSaved(
        quickCategoryLabel(l, saved.category),
        l.amountWon(saved.amount),
      ),
      replace: true,
      actionLabel: undo ? l.commonUndo : null,
      onAction: undo
          ? () async {
              try {
                await undoApplied(container, records);
                showAppSnack(
                  messenger,
                  undoneMessage(l, records),
                  replace: true,
                );
              } catch (e) {
                debugPrint('quick money undo error: $e');
                showAppSnack(
                  messenger,
                  l.errorMsg,
                  tone: SnackTone.error,
                  replace: true,
                );
              }
            }
          : null,
    );
  }

  @override
  ConsumerState<QuickMoneySheet> createState() => _QuickMoneySheetState();
}

class _QuickMoneySheetState extends ConsumerState<QuickMoneySheet> {
  late QuickMoneyKind _kind = widget.initialKind;

  /// 고른 분류. null 이면 1단계(분류 고르기).
  late QuickCategory? _category = _initialCategory();
  int _amount = 0;
  late DateTime _date = ref.read(currentDayProvider);
  final _memo = TextEditingController();
  final _memoFocus = FocusNode(debugLabel: 'quickMemo');

  /// 시트 전체의 키 처리 자리. 메모 칸 밖에서는 여기에 초점을 둔다.
  final _root = FocusNode(debugLabel: 'quickMoney');
  final _dateMenu = MenuController();
  bool _saving = false;
  String? _error;

  /// 이 시트를 연 동안 쓰는 학습 결과 — 종류마다 열 때 한 번 읽는다(열려 있는 동안
  /// 분류가 자리를 바꾸거나 금액 버튼이 바뀌지 않게).
  final _learned = <QuickMoneyKind, QuickLearned>{};

  static final _digitKeys = <LogicalKeyboardKey, String>{
    LogicalKeyboardKey.digit0: '0',
    LogicalKeyboardKey.digit1: '1',
    LogicalKeyboardKey.digit2: '2',
    LogicalKeyboardKey.digit3: '3',
    LogicalKeyboardKey.digit4: '4',
    LogicalKeyboardKey.digit5: '5',
    LogicalKeyboardKey.digit6: '6',
    LogicalKeyboardKey.digit7: '7',
    LogicalKeyboardKey.digit8: '8',
    LogicalKeyboardKey.digit9: '9',
    LogicalKeyboardKey.numpad0: '0',
    LogicalKeyboardKey.numpad1: '1',
    LogicalKeyboardKey.numpad2: '2',
    LogicalKeyboardKey.numpad3: '3',
    LogicalKeyboardKey.numpad4: '4',
    LogicalKeyboardKey.numpad5: '5',
    LogicalKeyboardKey.numpad6: '6',
    LogicalKeyboardKey.numpad7: '7',
    LogicalKeyboardKey.numpad8: '8',
    LogicalKeyboardKey.numpad9: '9',
  };

  @override
  void initState() {
    super.initState();
    _memoFocus.addListener(_onMemoFocus);
    _memo.addListener(_onMemoText);
    _loadLearned();
  }

  /// 분류를 알고 열렸으면 그 분류 — 이름이 먼저, 미분류처럼 이름이 없는 것은 열쇠로.
  QuickCategory? _initialCategory() {
    final key = widget.initialCategory;
    if (key == null || key.isEmpty) return null;
    final catalog = catalogFor(_kind);
    for (final c in catalog) {
      if (c.name == key) return c;
    }
    for (final c in catalog) {
      if (c.id == key) return c;
    }
    return null;
  }

  /// 지출·수입 학습 결과를 함께 읽어 둔다 — 종류를 바꿔도 격자가 뒤늦게 바뀌지 않게.
  /// 못 읽으면 학습 전처럼(손으로 둔 순서·기본 금액 버튼) 동작한다.
  void _loadLearned() {
    final loader = ref.read(quickLearnedLoaderProvider);
    final now = ref.read(quickLearningClockProvider)();
    for (final kind in QuickMoneyKind.values) {
      loader
          .load(kind, now: now)
          .then(
            (v) {
              if (mounted) setState(() => _learned[kind] = v);
            },
            onError: (Object e) {
              debugPrint('quick learning load failed: $e');
            },
          );
    }
  }

  /// 분류 편집에서 돌아오면 다시 읽는다(자동 정렬 스위치를 바꿨을 수 있다). 홈 위젯의
  /// 간편 입력 버튼도 보이는 분류 앞의 셋이라 함께 갱신한다.
  Future<void> _editCategories() async {
    await QuickCategoryEditor.open(context, kind: _kind);
    notifyMoneyChanged();
    if (mounted) _loadLearned();
  }

  @override
  void dispose() {
    _memoFocus.removeListener(_onMemoFocus);
    _memo.removeListener(_onMemoText);
    _memoFocus.dispose();
    _root.dispose();
    _memo.dispose();
    super.dispose();
  }

  /// 메모 칸에 들어가면 숫자판을 접고(휴대폰 키보드 위로 메모·기록 버튼이 보이게),
  /// 나오면 숫자 키가 다시 금액으로 가도록 시트에 초점을 돌려 둔다.
  void _onMemoFocus() {
    if (!mounted) return;
    setState(() {});
    if (_memoFocus.hasFocus) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_root.hasFocus && !_memoFocus.hasFocus) {
        _root.requestFocus();
      }
    });
  }

  /// 메모 칩이 친 글자를 따라가게 — 글자가 바뀔 때만 다시 그린다(커서 이동은 무시).
  String _memoText = '';

  void _onMemoText() {
    if (!mounted || _memo.text == _memoText) return;
    setState(() => _memoText = _memo.text);
  }

  /// 메모 칩 — 메모를 채우고, 금액이 아직 0원이면 그 메모로 자주 쓴 금액도 채운다.
  void _pickMemo(MemoSuggestion m) {
    _memo.value = TextEditingValue(
      text: m.text,
      selection: TextSelection.collapsed(offset: m.text.length),
    );
    if (_amount == 0) _setAmount(m.amount);
  }

  void _pick(QuickCategory c) {
    setState(() {
      _category = c;
      _error = null;
    });
    _root.requestFocus();
  }

  /// 1단계로 — 넣던 금액·메모·날짜는 남겨 둔다(분류를 잘못 골랐을 때 다시 치지 않게).
  void _back() {
    setState(() {
      _category = null;
      _error = null;
    });
    _root.requestFocus();
  }

  void _setAmount(int next) {
    if (next == _amount) return;
    setState(() {
      _amount = next;
      _error = null;
    });
  }

  void _type(String digits) => _setAmount(QuickAmount.type(_amount, digits));

  void _backspace() => _setAmount(QuickAmount.backspace(_amount));

  KeyEventResult _onKey(FocusNode node, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final key = event.logicalKey;
    if (_memoFocus.hasFocus) {
      // 메모 칸은 글자 입력이 먼저다. Esc 만 칸을 놓는 데 쓴다(시트가 닫혀 넣던 금액을
      // 잃지 않게). 한글 조합 중에는 어떤 키도 앱이 쓰지 않고 IME 에 돌려준다 — 그냥
      // 흘려보내면 위의 Esc(시트 닫기) 같은 단축키가 조합을 끝내는 키를 먹는다.
      final v = _memo.value;
      if (v.composing.isValid && !v.composing.isCollapsed) {
        return KeyEventResult.skipRemainingHandlers;
      }
      if (event is KeyDownEvent && key == LogicalKeyboardKey.escape) {
        _root.requestFocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored;
    }
    // 1단계의 Esc 는 기본 동작(시트 닫기)에 맡긴다.
    if (_category == null) return KeyEventResult.ignored;
    final keyboard = HardwareKeyboard.instance;
    if (keyboard.isMetaPressed ||
        keyboard.isControlPressed ||
        keyboard.isAltPressed) {
      return KeyEventResult.ignored;
    }
    if (key == LogicalKeyboardKey.escape) {
      // 날짜 메뉴가 열려 있으면 메뉴만 닫는다.
      if (event is KeyDownEvent) {
        _dateMenu.isOpen ? _dateMenu.close() : _back();
      }
      return KeyEventResult.handled;
    }
    final digit = _digitKeys[key];
    if (digit != null) {
      _type(digit);
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.backspace) {
      _backspace();
      return KeyEventResult.handled;
    }
    if (key == LogicalKeyboardKey.enter ||
        key == LogicalKeyboardKey.numpadEnter) {
      // 버튼(날짜·뒤로 등)에 키보드 초점이 있으면 Enter 는 그 버튼을 누른다.
      if (FocusManager.instance.primaryFocus != _root) {
        return KeyEventResult.ignored;
      }
      if (event is KeyDownEvent) _save();
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _save() async {
    final category = _category;
    if (category == null || _amount <= 0 || _saving) return;
    final l = AppLocalizations.of(context)!;
    // 저장 중에 시트를 닫아도 반영되게 위젯 ref 대신 컨테이너로 무효화한다.
    final container = ProviderScope.containerOf(context, listen: false);
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final saved = await saveQuickMoney(
        repo: container.read(expensesRepositoryProvider),
        saving: container.read(savingServiceProvider),
        kind: _kind,
        category: category,
        amount: _amount,
        memo: _memo.text,
        date: _date,
      );
      quickEntrySaved(container, saved, memo: _memo.text); // 즐겨찾기 제안
      final income = saved.kind == QuickMoneyKind.income;
      invalidateMoneyRelatedIn(
        container,
        month: saved.month,
        income: income,
        expense: !income,
      );
      if (saved.allocated) invalidateTaskRelatedIn(container); // 목표 완료 → XP
      if (mounted) Navigator.of(context).pop(saved);
    } catch (e) {
      debugPrint('quick money save failed: $e');
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = l.errorMsg;
      });
    }
  }

  // ── 날짜 ──────────────────────────────────────────────

  DateTime get _today => ref.read(currentDayProvider);

  String _dateLabel(AppLocalizations l) {
    final today = _today;
    if (ymd(_date) == ymd(today)) return l.todayLabel;
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    if (ymd(_date) == ymd(yesterday)) return l.yesterdayLabel;
    return DateFormat.MMMd(
      Localizations.localeOf(context).toString(),
    ).format(_date);
  }

  void _setDate(DateTime d) => setState(() => _date = d);

  Future<void> _pickDate() async {
    final today = _today;
    final picked = await showDatePicker(
      context: context,
      useRootNavigator: false,
      initialDate: _date.isAfter(today) ? today : _date,
      firstDate: DateTime(2020),
      lastDate: today,
    );
    if (picked != null && mounted) _setDate(picked);
  }

  // ── 화면 ──────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final category = _category;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Focus(
        focusNode: _root,
        autofocus: true,
        onKeyEvent: _onKey,
        child: category == null
            ? _categoryStep(context)
            : _amountStep(context, category),
      ),
    );
  }

  Widget _categoryStep(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final tt = Theme.of(context).textTheme;
    final categories = orderFirstRow(
      ref.watch(quickCategoriesProvider(_kind)),
      _learned[_kind]?.order ?? const {},
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 좁은 폭·큰 글자에서는 버튼들이 제목 아래 줄로 내려간다.
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            runSpacing: 4,
            children: [
              Text(
                keepAll(
                  _kind == QuickMoneyKind.expense
                      ? l.quickExpenseTitle
                      : l.quickIncomeTitle,
                ),
                style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: l.quickEditCategories,
                    icon: const Icon(Icons.edit_rounded, size: 20),
                    onPressed: _editCategories,
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(_kind),
                    child: Text(l.quickDetailEntry),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          // 지출 · 수입은 이 시트 안에서 바꾸고, 일정 같은 다른 종류는 그 시트로 옮긴다.
          QuickKindBar(
            current: _kind == QuickMoneyKind.income
                ? QuickEntryKind.income
                : QuickEntryKind.expense,
            onSelected: (kind) {
              final money = switch (kind) {
                QuickEntryKind.expense => QuickMoneyKind.expense,
                QuickEntryKind.income => QuickMoneyKind.income,
                _ => null,
              };
              if (money == null) return false;
              setState(() => _kind = money);
              return true;
            },
          ),
          const SizedBox(height: 16),
          Flexible(
            child: SingleChildScrollView(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // 휴대폰 폭은 4칸, 좁거나 글자가 크면 3칸.
                  final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
                  final cols = constraints.maxWidth / 4 >= 72 && scale <= 1.35
                      ? 4
                      : 3;
                  final w = (constraints.maxWidth / cols).floorToDouble();
                  return Wrap(
                    runSpacing: 12,
                    children: [
                      for (final c in categories)
                        SizedBox(
                          width: w,
                          child: _CategoryTile(
                            icon: c.icon,
                            label: quickCategoryLabel(l, c),
                            onTap: () => _pick(c),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _amountStep(BuildContext context, QuickCategory category) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final locale = Localizations.localeOf(context);
    final korean = locale.languageCode == 'ko';
    final nf = NumberFormat.decimalPattern(locale.toString());
    final label = quickCategoryLabel(l, category);
    final frequent =
        ref
            .watch(
              quickFrequentAmountsProvider((kind: _kind, name: category.name)),
            )
            .asData
            ?.value ??
        const <int>[];
    // 이 분류에 자주 쓰는 금액에 맞춘 버튼(배운 게 없으면 목록의 기본 버튼).
    final steps = _learned[_kind]?.steps[category.id] ?? category.steps;
    // 이 분류에서 자주 쓴 메모 — 치는 중이면 친 글자로 거른다.
    final memoChips =
        _learned[_kind]?.memos[category.id]?.suggest(_memoText) ??
        const <MemoSuggestion>[];
    final padOpen = !_memoFocus.hasFocus;

    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    tooltip: l.quickBackToCategories,
                    onPressed: _back,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  Icon(category.icon, color: scheme.primary, size: 22),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: tt.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: scheme.primary,
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(left: 8, right: 8),
                child: MenuAnchor(
                  controller: _dateMenu,
                  menuChildren: [
                    MenuItemButton(
                      onPressed: () => _setDate(_today),
                      child: Text(l.todayLabel),
                    ),
                    MenuItemButton(
                      onPressed: () {
                        final t = _today;
                        _setDate(DateTime(t.year, t.month, t.day - 1));
                      },
                      child: Text(l.yesterdayLabel),
                    ),
                    MenuItemButton(
                      onPressed: _pickDate,
                      child: Text(l.quickPickDate),
                    ),
                  ],
                  builder: (context, controller, _) => ActionChip(
                    avatar: const Icon(Icons.event_rounded, size: 18),
                    label: Text(_dateLabel(l)),
                    tooltip: l.quickChangeDate,
                    onPressed: () => controller.isOpen
                        ? controller.close()
                        : controller.open(),
                  ),
                ),
              ),
            ],
          ),
          // 금액은 굴러가지 않는다 — 큰 글씨·좁은 화면에서 숫자판을 누르는 동안에도 보인다.
          const SizedBox(height: 8),
          Semantics(
            container: true,
            liveRegion: true,
            label: l.quickAmountLabel(l.amountWon(_amount)),
            excludeSemantics: true,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.baseline,
                textBaseline: TextBaseline.alphabetic,
                children: [
                  Text(
                    nf.format(_amount),
                    style: tt.displaySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.5,
                      color: scheme.onSurface,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    l.wonSuffix,
                    style: tt.titleLarge?.copyWith(color: scheme.onSurface),
                  ),
                ],
              ),
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (frequent.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Wrap(
                      alignment: WrapAlignment.center,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(
                          l.quickFrequentAmounts,
                          style: tt.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                        for (final v in frequent)
                          ActionChip(
                            label: Text(l.amountWon(v)),
                            visualDensity: VisualDensity.compact,
                            onPressed: () => _setAmount(v),
                          ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (var i = 0; i < steps.length; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Expanded(
                          child: FilledButton.tonal(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                vertical: 14,
                                horizontal: 4,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(
                                  AppRadius.md,
                                ),
                              ),
                            ),
                            onPressed: () =>
                                _setAmount(QuickAmount.add(_amount, steps[i])),
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                quickStepLabel(steps[i], korean: korean),
                                semanticsLabel: l.quickAddAmount(
                                  l.amountWon(steps[i]),
                                ),
                                // 크기만 — 글자색은 버튼(토널)이 정한다.
                                style: AppType.size(
                                  tt.titleMedium,
                                ).copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _memo,
                    focusNode: _memoFocus,
                    textInputAction: TextInputAction.done,
                    // 휴대폰 키보드의 완료: 금액이 있으면 바로 기록, 없으면 숫자판으로.
                    onSubmitted: (_) => _amount > 0 ? _save() : null,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: _kind == QuickMoneyKind.expense
                          ? l.quickMemoHintExpense
                          : l.quickMemoHintIncome,
                      prefixIcon: const Icon(Icons.edit_note_rounded),
                    ),
                  ),
                  if (memoChips.isNotEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        children: [
                          for (final m in memoChips)
                            ActionChip(
                              visualDensity: VisualDensity.compact,
                              label: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 200,
                                ),
                                child: Text(
                                  m.text,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              onPressed: () => _pickMemo(m),
                            ),
                        ],
                      ),
                    ),
                  AnimatedSize(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    alignment: Alignment.topCenter,
                    child: padOpen
                        ? Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: _NumberPad(
                              onDigits: _type,
                              onBackspace: _backspace,
                              onClear: () => _setAmount(0),
                              backspaceLabel: l.quickBackspace,
                              clearHint: l.quickClearAmount,
                            ),
                          )
                        : const SizedBox(width: double.infinity),
                  ),
                ],
              ),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 8, 8, 0),
              child: Text(
                keepAll(_error!),
                style: tt.bodySmall?.copyWith(color: scheme.error),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 8, 0),
            child: FilledButton(
              style: FilledButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 16,
                ),
              ),
              onPressed: _amount > 0 && !_saving ? _save : null,
              child: Text(
                keepAll(
                  _amount > 0
                      ? l.quickSaveButton(l.amountWon(_amount))
                      : l.quickEnterAmount,
                ),
                textAlign: TextAlign.center,
                style: AppType.size(
                  tt.titleMedium,
                ).copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// 1단계 분류 타일 — 동그란 아이콘 + 이름. 타일 전체가 버튼이다.
class _CategoryTile extends StatelessWidget {
  const _CategoryTile({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Semantics(
      button: true,
      container: true,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadius.md),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: scheme.surfaceContainerHighest,
                ),
                child: Icon(icon, size: 28, color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 6),
              TileLabel(
                label,
                style: tt.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w500,
                  color: scheme.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 숫자판 1–9 · 00 · 0 · 지우기(길게 누르면 모두 지우기).
///
/// 키는 Tab 순서에 넣지 않는다 — 데스크톱은 숫자 키가 바로 금액으로 들어가고, 열두 칸을
/// 지나야 메모·기록 버튼에 닿으면 불편하다.
class _NumberPad extends StatelessWidget {
  const _NumberPad({
    required this.onDigits,
    required this.onBackspace,
    required this.onClear,
    required this.backspaceLabel,
    required this.clearHint,
  });

  final ValueChanged<String> onDigits;
  final VoidCallback onBackspace;
  final VoidCallback onClear;
  final String backspaceLabel;
  final String clearHint;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    Widget key({
      required Widget child,
      required VoidCallback onTap,
      VoidCallback? onLongPress,
    }) => Expanded(
      child: Semantics(
        button: true,
        container: true,
        child: InkWell(
          canRequestFocus: false,
          onTap: onTap,
          onLongPress: onLongPress,
          borderRadius: BorderRadius.circular(AppRadius.md),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 52),
            child: Center(child: child),
          ),
        ),
      ),
    );
    Widget digit(String s) => key(
      onTap: () => onDigits(s),
      child: Text(
        s,
        style: tt.headlineSmall?.copyWith(
          fontWeight: FontWeight.w500,
          color: scheme.onSurface,
        ),
      ),
    );
    return Column(
      children: [
        for (final row in const [
          ['1', '2', '3'],
          ['4', '5', '6'],
          ['7', '8', '9'],
        ])
          Row(children: [for (final s in row) digit(s)]),
        Row(
          children: [
            digit('00'),
            digit('0'),
            key(
              onTap: onBackspace,
              onLongPress: onClear,
              // 툴팁은 달지 않는다 — 휴대폰에서 툴팁이 길게 누르기를 가져가 '모두 지우기'가
              // 되지 않는다.
              child: Semantics(
                label: backspaceLabel,
                onLongPressHint: clearHint,
                child: Icon(Icons.backspace_outlined, color: scheme.onSurface),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

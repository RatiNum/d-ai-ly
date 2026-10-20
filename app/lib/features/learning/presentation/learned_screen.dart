import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/learning/learning_source.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/layout.dart';
import '../learning_registry.dart';

/// "D-AI-LY가 배운 것" — 기기 안 기록으로 배운 것을 학습마다 카드 하나로 보여 주고,
/// 끄고 켜거나 처음부터 다시 배우게 한다.
///
/// 묶음 순서는 입력 습관 → 가계부 → 일정. 끄면 그 학습을 쓰는 화면(입력바 칩·홈 카드
/// 등)이 바로 학습 전처럼 돌아간다([refreshAfterLearningChange]).
class LearnedScreen extends ConsumerWidget {
  const LearnedScreen({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(
    context,
  ).push(MaterialPageRoute<void>(builder: (_) => const LearnedScreen()));

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context)!;
    final entries = ref.watch(learningEntriesProvider);
    return Scaffold(
      appBar: AppBar(title: Text(l.learnedTitle)),
      body: ListView(
        padding: EdgeInsets.fromLTRB(16, 8, 16, listBottomPadding(context)),
        children: [
          const _PrivacyNote(),
          for (final section in LearningSection.values)
            if (entries.any((e) => e.section == section)) ...[
              _SectionLabel(learningSectionLabel(l, section)),
              for (final e in entries)
                if (e.section == section)
                  _LearningCard(key: ValueKey(e.source.id), entry: e),
            ],
        ],
      ),
    );
  }
}

/// 맨 위 한 줄 — 어디서 배우는지.
class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 4, 4, 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(
              Icons.lock_outline_rounded,
              size: 18,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              keepAll(l.learnedHeader),
              style: AppType.size(
                tt.bodyMedium,
              ).copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 20, 4, 8),
      child: Semantics(
        header: true,
        child: Text(
          text,
          style: AppType.size(
            tt.titleSmall,
          ).copyWith(color: scheme.primary, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }
}

/// 학습 하나 — 제목·설명·켜기 스위치, 배운 것 목록, '처음부터 다시 배우기'.
class _LearningCard extends ConsumerStatefulWidget {
  const _LearningCard({super.key, required this.entry});

  final LearningEntry entry;

  @override
  ConsumerState<_LearningCard> createState() => _LearningCardState();
}

class _LearningCardState extends ConsumerState<_LearningCard> {
  bool? _enabled;
  List<LearnedFact>? _facts;
  bool _busy = false;
  Locale? _locale;

  LearningSource get _source => widget.entry.source;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // 배운 것은 문장이라 언어가 바뀌면 다시 만든다.
    final locale = Localizations.localeOf(context);
    if (locale != _locale) {
      _locale = locale;
      _load();
    }
  }

  Future<void> _load() async {
    final l = AppLocalizations.of(context)!;
    bool enabled;
    List<LearnedFact> facts;
    try {
      enabled = await _source.isEnabled();
    } catch (e) {
      debugPrint('learning ${_source.id} state unavailable: $e');
      enabled = true;
    }
    try {
      facts = await _source.facts(l);
    } catch (e) {
      // 배운 것을 못 읽어도 끄기·초기화는 그대로 쓸 수 있다.
      debugPrint('learning ${_source.id} facts unavailable: $e');
      facts = const [];
    }
    if (!mounted) return;
    setState(() {
      _enabled = enabled;
      _facts = facts;
    });
  }

  Future<void> _toggle(bool on) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _enabled = on;
    });
    try {
      await _source.setEnabled(on);
    } catch (e) {
      debugPrint('learning ${_source.id} toggle failed: $e');
      if (mounted) {
        setState(() => _enabled = !on);
        showAppSnackOf(
          context,
          AppLocalizations.of(context)!.errorMsg,
          tone: SnackTone.error,
        );
      }
    }
    if (!mounted) return;
    refreshAfterLearningChange(ref, widget.entry);
    setState(() => _busy = false);
  }

  Future<void> _reset() async {
    if (_busy) return;
    final l = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: Text(keepAll(l.learnedResetConfirmTitle)),
        content: SingleChildScrollView(
          child: Text(keepAll(l.learnedResetConfirmBody(_source.title(l)))),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l.learnedResetAction),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await _source.reset();
      if (!mounted) return;
      refreshAfterLearningChange(ref, widget.entry);
      showAppSnackOf(context, l.learnedResetDone(_source.title(l)));
    } catch (e) {
      debugPrint('learning ${_source.id} reset failed: $e');
      if (mounted) showAppSnackOf(context, l.errorMsg, tone: SnackTone.error);
    }
    if (!mounted) return;
    setState(() => _busy = false);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final scheme = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final enabled = _enabled;
    final facts = _facts;
    final off = enabled == false;
    final factColor = off ? scheme.onSurfaceVariant : scheme.onSurface;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 제목 줄 전체가 스위치다(마우스로 줄 아무 데나 눌러도, 키보드로 초점을 옮겨
          // 스페이스를 눌러도 켜고 끈다).
          SwitchListTile(
            contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 0),
            title: Text(
              keepAll(_source.title(l)),
              style: AppType.size(
                tt.titleMedium,
              ).copyWith(fontWeight: FontWeight.w700),
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(keepAll(_source.description(l))),
            ),
            value: enabled ?? true,
            onChanged: enabled == null || _busy ? null : _toggle,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: facts == null
                ? const SizedBox(height: 20)
                : facts.isEmpty
                ? Text(
                    keepAll(l.learnedEmpty),
                    style: AppType.size(
                      tt.bodyMedium,
                    ).copyWith(color: scheme.onSurfaceVariant),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final f in facts)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 1),
                                child: Icon(
                                  f.icon ?? Icons.auto_awesome_outlined,
                                  size: 18,
                                  color: off
                                      ? scheme.onSurfaceVariant
                                      : scheme.primary,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  keepAll(f.text),
                                  style: AppType.size(
                                    tt.bodyMedium,
                                  ).copyWith(color: factColor),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
          ),
          if (off)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                keepAll(l.learnedOffNote),
                style: AppType.size(
                  tt.bodySmall,
                ).copyWith(color: scheme.onSurfaceVariant),
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton.icon(
                onPressed: _busy || facts == null ? null : _reset,
                icon: const Icon(Icons.restart_alt_rounded, size: 18),
                label: Text(keepAll(l.learnedReset)),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

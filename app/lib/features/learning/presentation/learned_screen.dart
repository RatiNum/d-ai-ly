import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/learning/learning_source.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';
import '../../../shared/layout.dart';
import '../learning_registry.dart';

/// 문장형 글의 줄바꿈 — 어절 단위([keepAll])에 더해, 마지막 줄에 한 낱말만 남지 않게
/// 끝의 두 어절을 붙이고(세 어절 이상일 때), ' · '로 이은 목록은 '·'가 줄 첫머리에 오지
/// 않게 앞 띄어쓰기를 붙인다(줄을 바꾸지 않는 띄어쓰기 U+00A0).
String _wrap(String text) {
  var t = text.replaceAll(' · ', '\u00A0· ');
  if (' '.allMatches(t).length >= 2) {
    final i = t.lastIndexOf(' ');
    t = '${t.substring(0, i)}\u00A0${t.substring(i + 1)}';
  }
  return keepAll(t);
}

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
              _wrap(l.learnedHeader),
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
          child: Text(_wrap(l.learnedResetConfirmBody(_source.title(l)))),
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
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 제목 줄 전체가 스위치다(마우스로 줄 아무 데나 눌러도, 키보드로 초점을 옮겨
          // 스페이스를 눌러도 켜고 끈다). 설명은 그 아래 카드 폭 그대로 — 스위치 옆에 두면
          // 칸이 좁아 한 낱말만 남은 줄이 생긴다.
          SwitchListTile(
            contentPadding: const EdgeInsets.fromLTRB(16, 4, 12, 0),
            title: Text(
              keepAll(_source.title(l)),
              style: AppType.size(
                tt.titleMedium,
              ).copyWith(fontWeight: FontWeight.w700),
            ),
            value: enabled ?? true,
            onChanged: enabled == null || _busy ? null : _toggle,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
            child: Text(
              _wrap(_source.description(l)),
              style: AppType.size(
                tt.bodyMedium,
              ).copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: facts == null
                ? const SizedBox(height: 20)
                // 꺼 둔 학습은 아래 '꺼 뒀어요' 줄만(배운 게 없다는 말과 겹치지 않게).
                : facts.isEmpty && off
                ? const SizedBox.shrink()
                : facts.isEmpty
                ? _FactRow(
                    icon: Icons.hourglass_empty_rounded,
                    text: l.learnedEmpty,
                    iconColor: scheme.onSurfaceVariant,
                    textColor: scheme.onSurfaceVariant,
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (final f in facts)
                        _FactRow(
                          icon: f.icon ?? Icons.auto_awesome_outlined,
                          text: f.text,
                          iconColor: off
                              ? scheme.onSurfaceVariant
                              : scheme.primary,
                          textColor: off
                              ? scheme.onSurfaceVariant
                              : scheme.onSurface,
                        ),
                    ],
                  ),
          ),
          if (off)
            Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                facts?.isEmpty ?? true ? 0 : 6,
                16,
                0,
              ),
              child: _FactRow(
                icon: Icons.pause_circle_outline_rounded,
                text: l.learnedOffNote,
                iconColor: scheme.onSurfaceVariant,
                textColor: scheme.onSurfaceVariant,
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

/// 배운 것 한 줄(아이콘 + 문장). 아직 배운 게 없을 때의 안내도 같은 모양이다.
class _FactRow extends StatelessWidget {
  const _FactRow({
    required this.icon,
    required this.text,
    required this.iconColor,
    required this.textColor,
  });

  final IconData icon;
  final String text;
  final Color iconColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 18, color: iconColor),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              _wrap(text),
              style: AppType.size(tt.bodyMedium).copyWith(color: textColor),
            ),
          ),
        ],
      ),
    );
  }
}

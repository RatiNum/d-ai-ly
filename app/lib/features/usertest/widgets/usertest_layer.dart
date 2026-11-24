import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/web_ocr.dart' show webDownload;
import '../data/usertest_plan.dart';
import '../data/usertest_survey.dart';
import '../usertest_controller.dart';

/// 웹 사용자 테스트 — 앱 전체를 감싸 안내·과제·설문을 보여 주고, 과제 중 누른 횟수를 센다.
///
/// MaterialApp.builder 에서 내비게이터 바깥을 감싸므로 입력칸이 쓸 Overlay 를 직접 둔다.
/// 넓은 화면(PC)에서는 왼쪽에 과제 안내, 오른쪽에 휴대폰 크기의 앱을 두고, 좁은
/// 화면(휴대폰)에서는 위쪽 띠에 과제 안내를 둔다.
class UserTestLayer extends StatefulWidget {
  const UserTestLayer({super.key, required this.child});

  final Widget child;

  @override
  State<UserTestLayer> createState() => _UserTestLayerState();
}

class _UserTestLayerState extends State<UserTestLayer> {
  late final OverlayEntry _entry = OverlayEntry(
    builder: (_) => _UserTestBody(app: widget.child),
  );

  @override
  void didUpdateWidget(covariant UserTestLayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.child != widget.child) {
      // 앱(내비게이터)이 새로 만들어졌으면 다음 프레임에 다시 그린다.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _entry.markNeedsBuild();
      });
    }
  }

  @override
  Widget build(BuildContext context) => Overlay(initialEntries: [_entry]);
}

class _UserTestBody extends ConsumerWidget {
  const _UserTestBody({required this.app});

  final Widget app;

  /// 안내 카드(340) + 간격(24) + 휴대폰 화면(430) + 여백이 들어가는 폭.
  static const _wide = 840.0;
  static const _phoneWidth = 430.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final st = ref.watch(utControllerProvider);
    final c = ref.read(utControllerProvider.notifier);
    final theme = Theme.of(context);
    final page = switch (st.stage) {
      UtStage.intro => _IntroPage(c: c),
      UtStage.profile => _ProfilePage(c: c),
      UtStage.survey => _SurveyPage(c: c),
      UtStage.done => _DonePage(code: c.code),
      _ => null,
    };
    return Material(
      color: theme.colorScheme.surfaceContainerLow,
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= _wide;
          final counted = Listener(
            behavior: HitTestBehavior.translucent,
            onPointerDown: (_) => c.noteTap(),
            child: app,
          );
          // 앱 안의 화면·시트가 거는 BlockSemantics 가 과제 안내까지 지우지 않게, 앱을
          // 따로 의미 그룹으로 묶는다(화면 낭독기로도 과제 안내를 읽을 수 있다).
          Widget frame(double w, double h) => MediaQuery(
            data: MediaQuery.of(context).copyWith(size: Size(w, h)),
            child: SizedBox(
              width: w,
              height: h,
              child: Semantics(container: true, child: counted),
            ),
          );
          Widget appArea;
          if (wide) {
            final h = (box.maxHeight - 32).clamp(560.0, 920.0);
            final radius = BorderRadius.circular(20);
            appArea = Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 340,
                    height: h,
                    decoration: BoxDecoration(
                      border: Border.all(color: theme.colorScheme.outlineVariant),
                      borderRadius: radius,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: _Panel(st: st, c: c, wide: true),
                  ),
                  const SizedBox(width: 24),
                  Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: theme.colorScheme.outline),
                      borderRadius: radius,
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: frame(_phoneWidth, h),
                  ),
                ],
              ),
            );
          } else {
            appArea = Column(
              children: [
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * 0.42),
                  child: _Panel(st: st, c: c, wide: false),
                ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, inner) =>
                        frame(inner.maxWidth, inner.maxHeight),
                  ),
                ),
              ],
            );
          }
          return Stack(
            children: [
              // 안내·설문 화면에서도 앱은 살아 있어야 한다(진행 중인 상태·DB 연결).
              Offstage(offstage: page != null, child: appArea),
              if (page != null) Positioned.fill(child: page),
              if (st.stage == UtStage.rating)
                Positioned.fill(child: _EaseSheet(st: st, c: c)),
              if (!st.loaded)
                const Positioned.fill(
                  child: ColoredBox(
                    color: Colors.black26,
                    child: Center(child: CircularProgressIndicator()),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

// ── 공용 ─────────────────────────────────────────────────────────

/// 안내·설문 화면 — 가운데 정렬, 폭 제한, 스크롤.
class _Page extends StatelessWidget {
  const _Page({required this.children, this.bottom});

  final List<Widget> children;
  final Widget? bottom;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(20, 24, 20, 24),
                  children: children,
                ),
              ),
              if (bottom != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
                  child: SizedBox(width: double.infinity, child: bottom),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _H extends StatelessWidget {
  const _H(this.text, {this.top = 20});
  final String text;
  final double top;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.only(top: top, bottom: 8),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

class _P extends StatelessWidget {
  const _P(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(text, style: Theme.of(context).textTheme.bodyMedium),
  );
}

// ── 안내·동의 ────────────────────────────────────────────────────

class _IntroPage extends StatefulWidget {
  const _IntroPage({required this.c});
  final UtController c;

  @override
  State<_IntroPage> createState() => _IntroPageState();
}

class _IntroPageState extends State<_IntroPage> {
  bool _agree = false;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return _Page(
      bottom: FilledButton(
        onPressed: !_agree || _busy
            ? null
            : () async {
                setState(() => _busy = true);
                final mq = MediaQuery.of(context);
                await widget.c.acceptConsent({
                  'platform': defaultTargetPlatform.name,
                  'w': mq.size.width.round(),
                  'h': mq.size.height.round(),
                  'dpr': mq.devicePixelRatio,
                  'lang': Localizations.localeOf(context).toLanguageTag(),
                });
              },
        child: const Text('시작하기'),
      ),
      children: [
        Text(
          'D-AI-LY 사용자 테스트',
          style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        const _P(
          'D-AI-LY는 "내일 3시 치과", "점심 9천원"처럼 평소 말투로 적으면 일정·가계부·할 일·알람으로 '
          '정리해 주는 앱입니다. 졸업 프로젝트의 사용성 평가로, 실제 앱을 써 보며 불편한 점을 찾으려고 합니다.',
        ),
        const _H('진행 (15분 안팎)'),
        const _P('1. 간단한 질문 3개'),
        const _P('2. 과제 8개 — 상황을 읽고 앱으로 기록해 보세요. 정답 문장은 없어요. 평소처럼 하시면 됩니다.'),
        const _P('3. 자유롭게 입력해 보기'),
        const _P('4. 설문'),
        const _H('수집하는 것'),
        const _P('· 입력한 문장과 앱이 저장한 결과'),
        const _P('· 과제마다 걸린 시간, 누른 횟수, 사용한 입력 방법'),
        const _P('· 질문과 설문의 답'),
        const _P(
          '이름·연락처는 받지 않습니다. 전화번호·이메일처럼 보이는 글자는 가려서 저장합니다. '
          '입력한 문장은 해석을 위해 서버를 거쳐 Google Gemini로 전달됩니다. 테스트 기록은 '
          '프로젝트 평가와 앱 개선(평가 문장·모델 학습)에만 쓰고, 프로젝트가 끝나면(2026년 12월 말) 삭제합니다.',
        ),
        const _H('부탁드려요'),
        const _P('· 실제 이름·전화번호·주소 같은 개인정보는 넣지 마세요.'),
        const _P('· 앱에 넣은 기록은 이 브라우저에만 남습니다. 언제든 창을 닫고 그만두셔도 되고, 그때까지의 기록만 쓰입니다.'),
        const _P('· 웹에서는 알림과 알람이 실제로 울리지 않아요. 사진은 브라우저 안에서 읽고 서버로 보내지 않으며, 처음 사진을 읽을 때 인식 엔진(약 9MB)을 한 번 받아요.'),
        const _P('· 만 14세 이상만 참여할 수 있어요.'),
        const SizedBox(height: 12),
        CheckboxListTile(
          value: _agree,
          onChanged: (v) => setState(() => _agree = v ?? false),
          controlAffinity: ListTileControlAffinity.leading,
          contentPadding: EdgeInsets.zero,
          title: const Text('위 내용을 읽었고, 만 14세 이상이며 테스트에 참여합니다.'),
        ),
      ],
    );
  }
}

// ── 기본 정보 ────────────────────────────────────────────────────

class _ProfilePage extends StatefulWidget {
  const _ProfilePage({required this.c});
  final UtController c;

  @override
  State<_ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<_ProfilePage> {
  String? _age;
  final _tools = <String>{};
  String? _freq;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final ready = _age != null && _tools.isNotEmpty && _freq != null;
    return _Page(
      bottom: FilledButton(
        onPressed: !ready || _busy
            ? null
            : () async {
                setState(() => _busy = true);
                await widget.c.submitProfile(
                  age: _age!,
                  tools: _tools.toList(),
                  frequency: _freq!,
                );
              },
        child: const Text('과제 시작'),
      ),
      children: [
        const _H('나이대', top: 0),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final a in ageGroups)
              ChoiceChip(
                label: Text(a),
                selected: _age == a,
                onSelected: (_) => setState(() => _age = a),
              ),
          ],
        ),
        const _H('지금 일정이나 지출을 어디에 기록하나요? (여러 개 선택)'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (key, label) in currentTools)
              FilterChip(
                label: Text(label),
                selected: _tools.contains(key),
                onSelected: (on) => setState(() {
                  if (key == 'none' && on) _tools.clear();
                  if (key != 'none') _tools.remove('none');
                  on ? _tools.add(key) : _tools.remove(key);
                }),
              ),
          ],
        ),
        const _H('얼마나 자주 기록하나요?'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final f in recordFrequency)
              ChoiceChip(
                label: Text(f),
                selected: _freq == f,
                onSelected: (_) => setState(() => _freq = f),
              ),
          ],
        ),
      ],
    );
  }
}

// ── 과제 안내 ────────────────────────────────────────────────────

class _Panel extends StatelessWidget {
  const _Panel({required this.st, required this.c, required this.wide});

  final UtState st;
  final UtController c;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final content = switch (st.stage) {
      UtStage.free => _FreeCard(st: st, c: c),
      _ => _TaskCard(st: st, c: c),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.55),
        border: wide
            ? null
            : Border(bottom: BorderSide(color: scheme.outlineVariant)),
      ),
      child: SafeArea(
        bottom: false,
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, wide ? 24 : 10, 16, wide ? 24 : 10),
          child: wide
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'D-AI-LY 사용자 테스트',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 16),
                    content,
                    const SizedBox(height: 24),
                    Text(
                      '오른쪽 휴대폰 화면이 실제 앱이에요. 마우스로 누르고 키보드로 입력하면 됩니다.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                  ],
                )
              : content,
        ),
      ),
    );
  }
}

class _TaskCard extends StatefulWidget {
  const _TaskCard({required this.st, required this.c});
  final UtState st;
  final UtController c;

  @override
  State<_TaskCard> createState() => _TaskCardState();
}

class _TaskCardState extends State<_TaskCard> {
  final _answer = TextEditingController();

  @override
  void dispose() {
    _answer.dispose();
    super.dispose();
  }

  @override
  void didUpdateWidget(covariant _TaskCard old) {
    super.didUpdateWidget(old);
    if (old.st.taskIndex != widget.st.taskIndex) _answer.clear();
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final c = widget.c;
    final task = st.task;
    final t = Theme.of(context).textTheme;
    final dates = UtDates(st.running?.startedAt ?? DateTime.now());
    final running = st.isRunning;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '과제 ${st.taskIndex + 1} / ${utTasks.length} · ${task.title}',
          style: t.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(task.body(dates), style: t.bodyLarge),
        if (task.sampleImage != null) ...[
          const SizedBox(height: 8),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: Image.network(task.sampleImage!, height: 96),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          webDownload(task.sampleImage!, 'D-AI-LY_poster.png'),
                      icon: const Icon(Icons.download, size: 18),
                      label: const Text('사진 받기'),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '받은 사진은 다운로드(파일) 폴더에 있어요.',
                      style: t.bodySmall,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        // 쉬움 정도에 답하는 동안에는 버튼을 숨긴다(다음 과제로 넘어가는 중).
        if (st.stage != UtStage.task)
          const SizedBox.shrink()
        else if (!running) ...[
          if (st.taskIndex == 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                '앱 소개 화면이 보이면 먼저 넘겨도 돼요. 준비되면 [시작]을 누르고 앱에서 해 보세요.',
                style: t.bodySmall,
              ),
            ),
          Row(
            children: [
              FilledButton(
                onPressed: st.prepared ? c.startTask : null,
                child: const Text('시작'),
              ),
              const SizedBox(width: 8),
              TextButton(
                onPressed: st.prepared ? c.giveUp : null,
                child: const Text('건너뛰기'),
              ),
            ],
          ),
        ] else if (task.needsAnswer) ...[
          TextField(
            controller: _answer,
            keyboardType: TextInputType.number,
            decoration: InputDecoration(
              labelText: task.answerLabel,
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              FilledButton(
                onPressed: st.checking
                    ? null
                    : () => c.submitAnswer(_answer.text),
                child: const Text('제출'),
              ),
              const SizedBox(width: 8),
              TextButton(onPressed: c.giveUp, child: const Text('못 찾겠어요')),
            ],
          ),
        ] else if (st.notFound) ...[
          Text(
            '아직 저장된 기록을 찾지 못했어요. 앱 화면에서 저장됐는지 확인해 보세요.',
            style: t.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.error,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              FilledButton(
                onPressed: st.checking ? null : c.claimDone,
                child: const Text('다시 확인'),
              ),
              const SizedBox(width: 8),
              TextButton(onPressed: c.giveUp, child: const Text('그냥 넘어가기')),
            ],
          ),
        ] else
          Row(
            children: [
              FilledButton(
                onPressed: st.checking ? null : c.claimDone,
                child: const Text('다 했어요'),
              ),
              const SizedBox(width: 8),
              TextButton(onPressed: c.giveUp, child: const Text('못 하겠어요')),
            ],
          ),
      ],
    );
  }
}

// ── 쉬움 정도 ────────────────────────────────────────────────────

class _EaseSheet extends StatefulWidget {
  const _EaseSheet({required this.st, required this.c});
  final UtState st;
  final UtController c;

  @override
  State<_EaseSheet> createState() => _EaseSheetState();
}

class _EaseSheetState extends State<_EaseSheet> {
  int? _score;
  final _comment = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final ok = widget.st.lastSuccess == true;
    return ColoredBox(
      color: Colors.black45,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Card(
            margin: const EdgeInsets.all(16),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      ok ? '저장된 것을 확인했어요.' : '이번 과제는 넘어갈게요. 괜찮아요.',
                      style: t.bodyMedium,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      '이 과제는 얼마나 쉬웠나요?',
                      style: t.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        for (var i = 1; i <= 7; i++)
                          _ScoreButton(
                            label: '$i',
                            selected: _score == i,
                            onTap: () => setState(() => _score = i),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(seqLow, style: t.bodySmall),
                        Text(seqHigh, style: t.bodySmall),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: _comment,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        hintText: '헷갈리거나 불편했던 점이 있으면 적어 주세요 (선택)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: _score == null || _busy
                            ? null
                            : () async {
                                setState(() => _busy = true);
                                await widget.c.submitEase(_score!, _comment.text);
                              },
                        child: const Text('다음'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ScoreButton extends StatelessWidget {
  const _ScoreButton({
    required this.label,
    required this.selected,
    required this.onTap,
    this.semanticsLabel,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  /// 화면 낭독기가 읽을 이름(없으면 [label]).
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      selected: selected,
      label: semanticsLabel ?? label,
      excludeSemantics: true,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: selected ? scheme.primary : null,
            border: Border.all(
              color: selected ? scheme.primary : scheme.outline,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              color: selected ? scheme.onPrimary : scheme.onSurface,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

// ── 자유 입력 ────────────────────────────────────────────────────

class _FreeCard extends StatefulWidget {
  const _FreeCard({required this.st, required this.c});
  final UtState st;
  final UtController c;

  @override
  State<_FreeCard> createState() => _FreeCardState();
}

class _FreeCardState extends State<_FreeCard> {
  final _comment = TextEditingController();
  String? _askingWhy;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final st = widget.st;
    final c = widget.c;
    final t = Theme.of(context).textTheme;
    final item = st.unrated;
    final n = st.free.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          '마지막 · 자유롭게 입력해 보기',
          style: t.labelLarge?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          '요즘 실제로 기록하고 싶은 일정·지출·할 일을 평소 말투로 $utFreeSuggested개 이상 입력해 보세요. '
          '입력할 때마다 원하는 대로 저장됐는지 알려 주세요.',
          style: t.bodyLarge,
        ),
        const SizedBox(height: 10),
        if (item != null) ...[
          Text('방금 입력: "${item.typed}"', style: t.bodyMedium),
          const SizedBox(height: 6),
          if (_askingWhy == item.id) ...[
            TextField(
              controller: _comment,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: '어떻게 저장되길 바랐나요? (선택)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
            ),
            const SizedBox(height: 6),
            FilledButton(
              onPressed: () async {
                await c.rateFree(item.id, false, comment: _comment.text);
                _comment.clear();
                setState(() => _askingWhy = null);
              },
              child: const Text('보내기'),
            ),
          ] else
            Row(
              children: [
                const Text('원하는 대로 저장됐나요?'),
                const SizedBox(width: 8),
                FilledButton.tonal(
                  onPressed: () => c.rateFree(item.id, true),
                  child: const Text('네'),
                ),
                const SizedBox(width: 6),
                OutlinedButton(
                  onPressed: () => setState(() => _askingWhy = item.id),
                  child: const Text('아니요'),
                ),
              ],
            ),
          const SizedBox(height: 10),
        ],
        Row(
          children: [
            Text('입력한 문장 $n개', style: t.bodySmall),
            const Spacer(),
            n >= utFreeSuggested
                ? FilledButton(
                    onPressed: c.finishFree,
                    child: const Text('설문으로'),
                  )
                : TextButton(
                    onPressed: c.finishFree,
                    child: const Text('설문으로 넘어가기'),
                  ),
          ],
        ),
      ],
    );
  }
}

// ── 설문 ─────────────────────────────────────────────────────────

class _SurveyPage extends StatefulWidget {
  const _SurveyPage({required this.c});
  final UtController c;

  @override
  State<_SurveyPage> createState() => _SurveyPageState();
}

class _SurveyPageState extends State<_SurveyPage> {
  final _sus = List<int?>.filled(susItems.length, null);
  final _custom = <String, int?>{for (final (k, _) in customItems) k: null};
  String? _best;
  int? _nps;
  final _good = TextEditingController();
  final _bad = TextEditingController();
  final _wish = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _good.dispose();
    _bad.dispose();
    _wish.dispose();
    super.dispose();
  }

  /// 1~5 동그라미 + 양 끝 설명(휴대폰에서도 한 줄). 고른 값의 뜻은 아래에 보여 준다.
  Widget _likert(int? value, ValueChanged<int> onPick, {bool allowNotUsed = false}) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            for (var i = 1; i <= 5; i++) ...[
              _ScoreButton(
                label: '$i',
                semanticsLabel: likertLabels[i - 1],
                selected: value == i,
                onTap: () => onPick(i),
              ),
              if (i < 5) const SizedBox(width: 12),
            ],
          ],
        ),
        if (allowNotUsed)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: ChoiceChip(
              label: const Text('안 써 봤어요'),
              selected: value == notUsed,
              onSelected: (_) => onPick(notUsed),
            ),
          ),
        const SizedBox(height: 4),
        Text(
          value != null && value >= 1 && value <= 5
              ? likertLabels[value - 1]
              : '1 ${likertLabels.first} · 5 ${likertLabels.last}',
          style: t.bodySmall,
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final done = _sus.every((v) => v != null);
    return _Page(
      bottom: FilledButton(
        onPressed: !done || _busy
            ? null
            : () async {
                setState(() => _busy = true);
                await widget.c.submitSurvey(
                  sus: _sus,
                  custom: _custom,
                  bestMethod: _best,
                  nps: _nps,
                  good: _good.text,
                  bad: _bad.text,
                  wish: _wish.text,
                );
              },
        child: Text(done ? '제출' : '앞의 10문항에 답해 주세요'),
      ),
      children: [
        Text(
          '설문',
          style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const _P('방금 써 본 앱에 대해 느낀 대로 골라 주세요.'),
        for (var i = 0; i < susItems.length; i++) ...[
          _H('${i + 1}. ${susItems[i]}', top: 16),
          _likert(_sus[i], (v) => setState(() => _sus[i] = v)),
        ],
        const Divider(height: 40),
        for (final (key, text) in customItems) ...[
          _H(text, top: 12),
          _likert(
            _custom[key],
            (v) => setState(() => _custom[key] = v),
            allowNotUsed: key == 'evidence',
          ),
        ],
        const _H('가장 편했던 입력 방법은?'),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (key, label) in bestMethods)
              ChoiceChip(
                label: Text(label),
                selected: _best == key,
                onSelected: (_) => setState(() => _best = key),
              ),
          ],
        ),
        const _H('친구에게 이 앱을 추천할 가능성은? (0~10)'),
        Wrap(
          spacing: 4,
          runSpacing: 4,
          children: [
            for (var i = 0; i <= 10; i++)
              ChoiceChip(
                label: Text('$i'),
                selected: _nps == i,
                onSelected: (_) => setState(() => _nps = i),
              ),
          ],
        ),
        const _H('좋았던 점'),
        TextField(controller: _good, maxLines: 3, decoration: _box),
        const _H('불편하거나 헷갈렸던 점'),
        TextField(controller: _bad, maxLines: 3, decoration: _box),
        const _H('있었으면 하는 기능'),
        TextField(controller: _wish, maxLines: 3, decoration: _box),
      ],
    );
  }

  static const _box = InputDecoration(
    border: OutlineInputBorder(),
    hintText: '선택',
    isDense: true,
  );
}

// ── 끝 ───────────────────────────────────────────────────────────

class _DonePage extends StatelessWidget {
  const _DonePage({required this.code});
  final String code;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return _Page(
      children: [
        const SizedBox(height: 40),
        Text(
          '참여해 주셔서 감사합니다!',
          style: t.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        const _P('답변이 저장됐어요. 이제 창을 닫으셔도 됩니다.'),
        const SizedBox(height: 12),
        Text('참여 코드: $code', style: t.titleMedium),
        const _P('나중에 기록 삭제를 원하시면 이 코드를 알려 주세요.'),
      ],
    );
  }
}

/// 테스트용 — 레이어를 앱 없이 그릴 때 쓰는 빈 앱.
@visibleForTesting
Widget userTestLayerForTest() =>
    const UserTestLayer(child: SizedBox.expand(key: ValueKey('app')));

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../../../l10n/app_localizations.dart';
import '../../../shared/keep_all.dart';

/// 설정 > 개인정보 처리방침. docs/PRIVACY.md 1~5절의 사본(assets/privacy_ko.md)을 보여 준다
/// — 문서 하나를 고치면 앱도 같이 바뀌게(test/privacy_policy_test.dart 가 두 파일을 비교).
/// 처리방침에 쓰는 마크다운은 제목·문단·목록·표뿐이라 작은 해석기로 그린다. 표는 폰 폭에
/// 맞게 행마다 카드로 펼친다(첫 칸이 제목, 나머지는 '열 이름: 값').
class PrivacyPolicyScreen extends StatelessWidget {
  const PrivacyPolicyScreen({super.key});

  static const asset = 'assets/privacy_ko.md';

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l.setPrivacy)),
      body: FutureBuilder<String>(
        future: rootBundle.loadString(asset),
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final blocks = parsePolicyMarkdown(snap.data!);
          final korean = Localizations.localeOf(context).languageCode == 'ko';
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              if (!korean)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(l.setPrivacyKoreanOnly),
                ),
              for (final b in blocks) _BlockView(b),
            ],
          );
        },
      ),
    );
  }
}

sealed class PolicyBlock {}

class PolicyHeading extends PolicyBlock {
  PolicyHeading(this.text, this.level);
  final String text;
  final int level;
}

class PolicyParagraph extends PolicyBlock {
  PolicyParagraph(this.text);
  final String text;
}

class PolicyBullet extends PolicyBlock {
  PolicyBullet(this.text);
  final String text;
}

class PolicyTableRow extends PolicyBlock {
  PolicyTableRow(this.title, this.fields);
  final String title;
  final List<(String, String)> fields;
}

/// 처리방침 마크다운을 블록으로. 인라인 코드 표시(`)는 떼고, 이어진 줄은 한 문단·한 항목으로 잇는다.
List<PolicyBlock> parsePolicyMarkdown(String md) {
  String clean(String s) => s.replaceAll('`', '').trim();
  List<String> cells(String line) => line
      .trim()
      .replaceFirst(RegExp(r'^\|'), '')
      .replaceFirst(RegExp(r'\|$'), '')
      .split('|')
      .map(clean)
      .toList();

  final out = <PolicyBlock>[];
  final buf = StringBuffer();
  var bullet = false;
  List<String>? header;

  void flush() {
    if (buf.isEmpty) return;
    final text = buf.toString().trim();
    out.add(bullet ? PolicyBullet(text) : PolicyParagraph(text));
    buf.clear();
    bullet = false;
  }

  for (final raw in md.split('\n')) {
    final line = raw.trimRight();
    if (line.trim().isEmpty) {
      flush();
      header = null;
      continue;
    }
    final h = RegExp(r'^(#{1,3})\s+(.*)$').firstMatch(line);
    if (h != null) {
      flush();
      out.add(PolicyHeading(clean(h.group(2)!), h.group(1)!.length));
      continue;
    }
    if (line.trimLeft().startsWith('|')) {
      flush();
      final c = cells(line);
      if (c.every((x) => RegExp(r'^:?-+:?$').hasMatch(x))) continue;
      if (header == null) {
        header = c;
      } else {
        out.add(
          PolicyTableRow(c.first, [
            for (var i = 1; i < c.length && i < header.length; i++)
              (header[i], c[i]),
          ]),
        );
      }
      continue;
    }
    if (line.startsWith('- ')) {
      flush();
      bullet = true;
      buf.write(clean(line.substring(2)));
      continue;
    }
    if (buf.isNotEmpty) buf.write(' ');
    buf.write(clean(line));
  }
  flush();
  return out;
}

class _BlockView extends StatelessWidget {
  const _BlockView(this.block);

  final PolicyBlock block;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return switch (block) {
      PolicyHeading(:final text, :final level) => Padding(
        padding: EdgeInsets.only(top: level == 1 ? 4 : 20, bottom: 8),
        child: Text(text, style: level == 1 ? t.titleLarge : t.titleMedium),
      ),
      PolicyParagraph(:final text) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        // 긴 한글 문단은 어절 단위로 줄을 바꾼다(단어 가운데서 잘리지 않게).
        child: Text(keepAll(text), style: t.bodyMedium),
      ),
      PolicyBullet(:final text) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('•  ', style: t.bodyMedium),
            Expanded(child: Text(keepAll(text), style: t.bodyMedium)),
          ],
        ),
      ),
      PolicyTableRow(:final title, :final fields) => Card(
        margin: const EdgeInsets.only(bottom: 8),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: t.titleSmall),
              for (final (k, v) in fields)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text('$k: $v', style: t.bodySmall),
                ),
            ],
          ),
        ),
      ),
    };
  }
}

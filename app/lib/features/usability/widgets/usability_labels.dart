import 'package:flutter/widgets.dart';

import '../../../l10n/app_localizations.dart';
import '../data/usability_models.dart';
import '../data/usability_report.dart';

String usabilityMethodLabel(AppLocalizations l, UsabilityMethod m) =>
    switch (m) {
      UsabilityMethod.sentence => l.usabilityMethodSentence,
      UsabilityMethod.voice => l.usabilityMethodVoice,
      UsabilityMethod.quick => l.usabilityMethodQuick,
      UsabilityMethod.tile => l.usabilityMethodTile,
      UsabilityMethod.photo => l.usabilityMethodPhoto,
      UsabilityMethod.other => l.usabilityMethodOther,
      UsabilityMethod.none => l.usabilityMethodNone,
    };

String attemptEndLabel(AppLocalizations l, AttemptEnd e) => switch (e) {
  AttemptEnd.saved => l.usabilityEndSaved,
  AttemptEnd.stopped => l.usabilityEndStopped,
  AttemptEnd.skipped => l.usabilityEndSkipped,
};

bool isKorean(BuildContext context) =>
    Localizations.localeOf(context).languageCode == 'ko';

/// '성공 · 문장 · 6탭 · 9.8초 · 정정함' — 결과 화면과 패널이 함께 쓴다.
String attemptSummary(AppLocalizations l, UsabilityAttempt a) {
  final parts = [
    attemptEndLabel(l, a.end),
    l.usabilityAttemptLine(
      usabilityMethodLabel(l, a.method),
      a.taps,
      formatStat(a.seconds),
    ),
    if (a.corrected) l.usabilityCorrected,
    if (a.wrongSaves > 0) l.usabilityWrongSaves(a.wrongSaves),
  ];
  return parts.join(' · ');
}

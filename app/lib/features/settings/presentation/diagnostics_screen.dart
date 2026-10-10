import 'package:flutter/material.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/services/error_log.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../l10n/app_localizations.dart';
import 'share_origin.dart';
import '../../../shared/keep_all.dart';

/// 기기 안에 쌓인 진단 로그 열람·공유·삭제.
///
/// 이 화면이 없으면 릴리스 빌드에서 예외를 확인할 방법이 없다(외부 크래시 리포터를
/// 쓰지 않으므로). 공유는 **사용자가 눌렀을 때만** 일어나고 자동 전송은 없다.
class DiagnosticsScreen extends StatefulWidget {
  const DiagnosticsScreen({super.key});

  @override
  State<DiagnosticsScreen> createState() => _DiagnosticsScreenState();
}

class _DiagnosticsScreenState extends State<DiagnosticsScreen> {
  late Future<String> _log = ErrorLog.read();

  // 블록 본문이어야 한다 — 화살표 본문은 대입된 Future 를 돌려줘 디버그 빌드의
  // setState 단언에 걸리고, 비운 직후 화면이 옛 기록을 그대로 보여 준다.
  void _reload() => setState(() {
    _log = ErrorLog.read();
  });

  Future<void> _share() async {
    // async 갭 이전에 잡는다(위젯이 사라진 뒤엔 계산할 수 없다).
    final origin = sharePopoverOrigin(context);
    final path = await ErrorLog.filePath();
    if (path == null) return;
    await Share.shareXFiles(
      [XFile(path, mimeType: 'text/plain')],
      subject: 'D-AI-LY diagnostics',
      // iPad 팝오버 기준 — 없으면 크래시하거나 UI 가 멈춘다.
      sharePositionOrigin: origin,
    );
  }

  Future<void> _clear() async {
    await ErrorLog.clear();
    _reload();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(
        title: Text(l.setDiagnostics),
        actions: [
          IconButton(
            icon: const Icon(Icons.ios_share),
            tooltip: l.setDiagnosticsShare,
            onPressed: _share,
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline),
            tooltip: l.setDiagnosticsClear,
            onPressed: _clear,
          ),
        ],
      ),
      body: FutureBuilder<String>(
        future: _log,
        builder: (context, snap) {
          if (!snap.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final text = snap.data!.trim();
          if (text.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text(
                  keepAll(l.setDiagnosticsEmpty),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodyMedium,
                ),
              ),
            );
          }
          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: SelectableText(
              text,
              style: AppType.size(
                Theme.of(context).textTheme.bodySmall,
              ).copyWith(fontFamily: 'monospace'),
            ),
          );
        },
      ),
    );
  }
}

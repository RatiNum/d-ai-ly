import 'dart:io' show Directory, File;

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/function_gemma_llm.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/settings_provider.dart';
import '../../backup/backup_service.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static String _themeLabel(AppLocalizations l, ThemeChoice c) => switch (c) {
        ThemeChoice.light => l.themeLight,
        ThemeChoice.dark => l.themeDark,
        ThemeChoice.auto => l.themeAuto,
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeControllerProvider);
    final language = ref.watch(languageControllerProvider);
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l.setTitle)),
      body: ListView(
        children: [
          ListTile(
            title: Text(l.setTheme,
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          for (final c in ThemeChoice.values)
            ListTile(
              title: Text(_themeLabel(l, c)),
              trailing: c == theme ? const Icon(Icons.check) : null,
              onTap: () => ref.read(themeControllerProvider.notifier).set(c),
            ),
          const Divider(),
          ListTile(
            title: Text(l.setLanguage,
                style: const TextStyle(fontWeight: FontWeight.bold)),
          ),
          for (final c in LanguageChoice.values)
            ListTile(
              title: Text(switch (c) {
                LanguageChoice.ko => l.langKorean,
                LanguageChoice.en => l.langEnglish,
                LanguageChoice.system => l.langSystem,
              }),
              trailing: c == language ? const Icon(Icons.check) : null,
              onTap: () => ref.read(languageControllerProvider.notifier).set(c),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.replay),
            title: Text(l.setReplayOnboarding),
            subtitle: Text(l.setReplayOnboardingSub),
            onTap: () async {
              await ref.read(appPrefsProvider).setOnboarded(false);
              ref.invalidate(onboardedProvider);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(l.setReplayOnboardingDone)),
                );
              }
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: Text(l.setExport),
            subtitle: Text(l.setExportSub),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final path = await BackupService().exportToFile();
              messenger.showSnackBar(SnackBar(content: Text(l.setExportDone(path))));
            },
          ),
          ListTile(
            leading: const Icon(Icons.download),
            title: Text(l.setImport),
            subtitle: Text(l.setImportSub),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final ok = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: Text(l.setImportConfirmTitle),
                  content: Text(l.setImportConfirmBody),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: Text(l.commonCancel)),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l.commonRestore)),
                  ],
                ),
              );
              if (ok == true) {
                final restored = await BackupService().importFromFile();
                messenger.showSnackBar(SnackBar(
                  content: Text(restored ? l.setImportDone : l.setImportMissing),
                ));
              }
            },
          ),
          const Divider(),
          const _OfflineModelTile(),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.cloud),
            title: Text(l.setBackend),
            subtitle: Text(ApiConstants.baseUrl),
          ),
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(l.setVersion),
            subtitle: const Text('D-AI-LY 1.0.0'),
          ),
        ],
      ),
    );
  }
}

/// 오프라인 AI 모델(FunctionGemma) 다운로드/삭제 타일.
class _OfflineModelTile extends StatefulWidget {
  const _OfflineModelTile();

  @override
  State<_OfflineModelTile> createState() => _OfflineModelTileState();
}

class _OfflineModelTileState extends State<_OfflineModelTile> {
  bool? _installed;
  double? _progress; // null=대기, 0~1=다운로드 중

  @override
  void initState() {
    super.initState();
    _refresh();
  }

  Future<void> _refresh() async {
    final ok = await FunctionGemmaLlm.instance.isAvailable();
    if (mounted) setState(() => _installed = ok);
  }

  Future<void> _download() async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _progress = 0);
    try {
      final path = await FunctionGemmaLlm.instance.modelPath();
      await Directory(File(path).parent.path).create(recursive: true);
      await Dio().download(
        FunctionGemmaLlm.modelUrl,
        path,
        onReceiveProgress: (got, total) {
          final t = total > 0 ? total : FunctionGemmaLlm.modelSizeBytes;
          if (mounted) setState(() => _progress = got / t);
        },
      );
      await FunctionGemmaLlm.instance.reset();
      messenger.showSnackBar(SnackBar(content: Text(l.modelDownloadDone)));
    } catch (e) {
      debugPrint('model download failed: $e');
      messenger.showSnackBar(SnackBar(content: Text(l.modelDownloadFail)));
    } finally {
      if (mounted) setState(() => _progress = null);
      _refresh();
    }
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final path = await FunctionGemmaLlm.instance.modelPath();
      final f = File(path);
      if (await f.exists()) await f.delete();
      await FunctionGemmaLlm.instance.reset();
      messenger.showSnackBar(SnackBar(content: Text(l.modelDeleted)));
    } catch (e) {
      debugPrint('model delete failed: $e');
    }
    _refresh();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final downloading = _progress != null;
    return ListTile(
      leading: const Icon(Icons.offline_bolt_outlined),
      title: Text(l.setOfflineModel),
      subtitle: downloading
          ? Padding(
              padding: const EdgeInsets.only(top: 6),
              child: LinearProgressIndicator(
                value: _progress == 0 ? null : _progress,
                minHeight: 6,
                borderRadius: BorderRadius.circular(3),
              ),
            )
          : Text(
              _installed == true ? l.setOfflineModelOn : l.setOfflineModelOff,
            ),
      trailing: downloading
          ? Text('${((_progress ?? 0) * 100).round()}%')
          : (_installed == true
                ? IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: _delete,
                  )
                : FilledButton.tonal(
                    onPressed: _download,
                    child: Text(l.modelDownloadBtn),
                  )),
    );
  }
}

import 'dart:io' show Directory, File;

import 'package:dio/dio.dart';
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/constants/api_constants.dart';
import '../../../core/services/app_lock_service.dart';
import '../../../core/services/function_gemma_llm.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/settings_provider.dart';
import '../../backup/backup_service.dart';

/// 앱 버전(pubspec version 자동 반영 — 하드코딩 방지).
final packageInfoProvider =
    FutureProvider<PackageInfo>((_) => PackageInfo.fromPlatform());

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
              // 앱 전용 저장소는 기기 밖으로 못 나가므로 공유 시트로 내보낸다.
              await Share.shareXFiles(
                [XFile(path, mimeType: 'application/json')],
                subject: 'D-AI-LY backup',
              );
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
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: Text(l.setImportPick)),
                  ],
                ),
              );
              if (ok != true) return;
              const jsonGroup = XTypeGroup(
                label: 'JSON',
                extensions: ['json'],
                mimeTypes: ['application/json'],
              );
              final picked = await openFile(acceptedTypeGroups: [jsonGroup]);
              if (picked == null) return;
              try {
                await BackupService().importFromJson(await picked.readAsString());
                messenger.showSnackBar(SnackBar(content: Text(l.setImportDone)));
              } catch (e) {
                debugPrint('backup import failed: $e');
                messenger.showSnackBar(SnackBar(content: Text(l.setImportMissing)));
              }
            },
          ),
          // 백업(내보내기/가져오기)과 같은 '데이터 보호' 묶음이라 이 위치에 둔다.
          if (AppLockService.supported) ...[
            const Divider(),
            const _AppLockTile(),
          ],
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
            subtitle: Text(switch (ref.watch(packageInfoProvider)) {
              AsyncData(:final value) =>
                'D-AI-LY ${value.version}+${value.buildNumber}',
              _ => 'D-AI-LY',
            }),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(l.setLicenses),
            subtitle: Text(l.setLicensesSub),
            onTap: () {
              final info = ref.read(packageInfoProvider).valueOrNull;
              showLicensePage(
                context: context,
                applicationName: 'D-AI-LY',
                applicationVersion: info?.version,
              );
            },
          ),
        ],
      ),
    );
  }
}

/// 앱 잠금(생체인증) 토글 — 모바일에서만 노출.
class _AppLockTile extends StatefulWidget {
  const _AppLockTile();

  @override
  State<_AppLockTile> createState() => _AppLockTileState();
}

class _AppLockTileState extends State<_AppLockTile> {
  bool? _enabled; // null=저장값 로딩 중

  @override
  void initState() {
    super.initState();
    AppLockService().isEnabled().then((v) {
      if (mounted) setState(() => _enabled = v);
    });
  }

  Future<void> _toggle(bool value) async {
    final l = AppLocalizations.of(context)!;
    // 켤 때 즉시 인증을 요구해 '잠갔는데 못 여는' 사고를 막고,
    // 끌 때도 본인 확인 없이는 보안이 해제되지 않게 한다.
    final ok = await AppLockService().authenticate(l.appLockReason);
    if (!ok) return;
    await AppLockService().setEnabled(value);
    if (mounted) setState(() => _enabled = value);
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return SwitchListTile(
      secondary: const Icon(Icons.fingerprint),
      title: Text(l.setAppLock),
      subtitle: Text(l.setAppLockSub),
      value: _enabled ?? false,
      onChanged: _enabled == null ? null : _toggle,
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

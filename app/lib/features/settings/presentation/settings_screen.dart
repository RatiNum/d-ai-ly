import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_constants.dart';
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

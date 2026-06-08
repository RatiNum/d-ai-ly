import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/constants/api_constants.dart';
import '../../../providers/settings_provider.dart';
import '../../backup/backup_service.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static String _themeLabel(ThemeChoice c) => switch (c) {
        ThemeChoice.light => '라이트',
        ThemeChoice.dark => '다크',
        ThemeChoice.auto => '시간 자동',
      };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(themeControllerProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('설정')),
      body: ListView(
        children: [
          const ListTile(
            title: Text('테마', style: TextStyle(fontWeight: FontWeight.bold)),
          ),
          for (final c in ThemeChoice.values)
            ListTile(
              title: Text(_themeLabel(c)),
              trailing: c == theme ? const Icon(Icons.check) : null,
              onTap: () => ref.read(themeControllerProvider.notifier).set(c),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.replay),
            title: const Text('온보딩 다시 보기'),
            subtitle: const Text('다음 실행 시 소개 화면을 표시합니다.'),
            onTap: () async {
              await ref.read(appPrefsProvider).setOnboarded(false);
              ref.invalidate(onboardedProvider);
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('다음 실행 시 온보딩이 표시됩니다.')),
                );
              }
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.upload_file),
            title: const Text('데이터 내보내기'),
            subtitle: const Text('전체 데이터를 백업 파일로 저장'),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final path = await BackupService().exportToFile();
              messenger.showSnackBar(SnackBar(content: Text('백업 저장: $path')));
            },
          ),
          ListTile(
            leading: const Icon(Icons.download),
            title: const Text('데이터 가져오기'),
            subtitle: const Text('백업 파일로 복원(기존 데이터 대체)'),
            onTap: () async {
              final messenger = ScaffoldMessenger.of(context);
              final ok = await showDialog<bool>(
                context: context,
                builder: (context) => AlertDialog(
                  title: const Text('데이터 가져오기'),
                  content: const Text('현재 데이터를 백업 파일 내용으로 대체합니다. 계속할까요?'),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('취소')),
                    FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('복원')),
                  ],
                ),
              );
              if (ok == true) {
                final restored = await BackupService().importFromFile();
                messenger.showSnackBar(SnackBar(
                  content: Text(restored ? '복원 완료. 앱을 다시 시작해 주세요.' : '백업 파일이 없어요.'),
                ));
              }
            },
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.cloud),
            title: const Text('백엔드 주소'),
            subtitle: Text(ApiConstants.baseUrl),
          ),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('버전'),
            subtitle: Text('D-AI-LY 1.0.0'),
          ),
        ],
      ),
    );
  }
}

import 'dart:io' show File;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/services/rewards_service.dart';
import '../../../providers/rewards_provider.dart';
import '../../rewards/presentation/rewards_screen.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:share_plus/share_plus.dart';

import '../../../app_restart.dart';
import '../../../core/constants/api_constants.dart';
import '../../../core/services/app_lock_service.dart';
import '../../../core/services/function_gemma_llm.dart';
import '../../../core/settings/app_prefs.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/theme/app_tokens.dart';
import '../../../core/utils/date_keys.dart';
import '../../../l10n/app_localizations.dart';
import '../../../providers/home_refresh.dart';
import '../../../providers/input_provider.dart' show inputSuggestionsProvider;
import '../../../providers/settings_provider.dart';
import '../../../shared/app_snack.dart';
import '../../alarms/presentation/alarms_screen.dart';
import '../../backup/backup_crypto.dart';
import '../../backup/backup_service.dart';
import '../../calendar/device/device_calendar_section.dart';
import '../../expenses/widgets/budget_card.dart' show budgetsProvider;
import '../../input/widgets/input_suggestions_tile.dart';
import '../../learning/widgets/learned_settings_tile.dart';
import '../../payments/widgets/payment_settings_section.dart';
import '../../recurrence/recurrence_service.dart';
import '../../suggestions/widgets/clipboard_suggest_tile.dart';
import '../../insights/data/insights_uploader.dart';
import '../../nudge/data/morning_brief.dart';
import '../../exhibit/widgets/exhibit_log_widgets.dart';
import '../../usability/widgets/usability_settings_tile.dart';
import '../data/demo_seed_service.dart';
import '../data/device_data_wiper.dart';
import 'share_origin.dart';
import 'account_section.dart';
import 'diagnostics_screen.dart';
import 'privacy_policy_screen.dart';
import '../../../shared/keep_all.dart';

/// 앱 버전(pubspec version 자동 반영 — 하드코딩 방지).
final packageInfoProvider = FutureProvider<PackageInfo>(
  (_) => PackageInfo.fromPlatform(),
);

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
    final palette = ref.watch(paletteControllerProvider);
    final language = ref.watch(languageControllerProvider);
    final level = ref.watch(rewardStateProvider).valueOrNull?.level ?? 1;
    final l = AppLocalizations.of(context)!;
    return Scaffold(
      appBar: AppBar(title: Text(l.setTitle)),
      body: ListView(
        children: [
          ListTile(
            title: Text(
              l.setTheme,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          // 고른 줄은 체크 아이콘과 함께 선택 상태로 알린다(팔레트 줄과 같다).
          for (final c in ThemeChoice.values)
            MergeSemantics(
              child: Semantics(
                selected: c == theme,
                inMutuallyExclusiveGroup: true,
                child: ListTile(
                  title: Text(_themeLabel(l, c)),
                  trailing: c == theme ? const Icon(Icons.check) : null,
                  onTap: () =>
                      ref.read(themeControllerProvider.notifier).set(c),
                ),
              ),
            ),
          // 색 팔레트 — 밝기와 별개로 고른다. 견본 원은 그 팔레트의 primary·primaryContainer.
          ListTile(
            title: Text(
              l.setPalette,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          for (final p in ThemePalette.values)
            // 체크 아이콘만으로는 화면 낭독기가 고른 줄을 모른다 — 선택 상태를 알린다.
            // MergeSemantics 로 이름·누르기·선택됨을 한 노드로 읽게 한다.
            // 레벨 보상 팔레트는 그 레벨에 닿기 전까지 잠겨 있다(보상 화면에서도 고른다).
            if (RewardsService.paletteUnlocked(p, level))
              MergeSemantics(
                child: Semantics(
                  selected: p == palette,
                  inMutuallyExclusiveGroup: true,
                  child: ListTile(
                    leading: _PaletteSwatch(palette: p),
                    title: Text(paletteLabel(l, p)),
                    trailing: p == palette ? const Icon(Icons.check) : null,
                    onTap: () =>
                        ref.read(paletteControllerProvider.notifier).set(p),
                  ),
                ),
              )
            else
              ListTile(
                enabled: false,
                leading: Opacity(
                  opacity: 0.4,
                  child: _PaletteSwatch(palette: p),
                ),
                title: Text(paletteLabel(l, p)),
                subtitle: Text(
                  l.paletteLockedSub(RewardsService.paletteUnlockLevel(p)),
                ),
                trailing: const Icon(Icons.lock_outline),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const RewardsScreen()),
                ),
              ),
          const Divider(),
          ListTile(
            title: Text(
              l.setLanguage,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          for (final c in LanguageChoice.values)
            MergeSemantics(
              child: Semantics(
                selected: c == language,
                inMutuallyExclusiveGroup: true,
                child: ListTile(
                  title: Text(switch (c) {
                    LanguageChoice.ko => l.langKorean,
                    LanguageChoice.en => l.langEnglish,
                    LanguageChoice.system => l.langSystem,
                  }),
                  trailing: c == language ? const Icon(Icons.check) : null,
                  onTap: () =>
                      ref.read(languageControllerProvider.notifier).set(c),
                ),
              ),
            ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.alarm),
            title: Text(l.setAlarms),
            subtitle: Text(keepAll(l.setAlarmsSub)),
            onTap: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const AlarmsScreen())),
          ),
          const NotificationSettingsSection(),
          ListTile(
            leading: const Icon(Icons.replay),
            title: Text(l.setReplayOnboarding),
            subtitle: Text(keepAll(l.setReplayOnboardingSub)),
            onTap: () async {
              await ref.read(appPrefsProvider).setOnboarded(false);
              ref.invalidate(onboardedProvider);
              if (context.mounted) {
                showAppSnackOf(context, l.setReplayOnboardingDone);
              }
            },
          ),
          // 기기 캘린더(Android·iOS) — 스스로 구분선·머리를 그리고, 없는 플랫폼에서는 숨는다.
          const DeviceCalendarSection(),
          const Divider(),
          const AccountSection(),
          const Divider(),
          const _BackupSection(),
          const _WipeTile(),
          // 백업(내보내기/가져오기)과 같은 '데이터 보호' 묶음이라 이 위치에 둔다.
          if (AppLockService.supported) ...[
            const Divider(),
            const _AppLockTile(),
          ],
          const Divider(),
          const _OfflineModelTile(),
          const _DraftPreviewTile(),
          const LearnedSettingsTile(),
          const InputSuggestionsTile(),
          const ClipboardSuggestTile(),
          // 결제 알림으로 자동 기록(Android 뿐 — 다른 플랫폼은 그리지 않는다).
          const PaymentSettingsSection(),
          const _InsightsSyncTile(),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.cloud),
            title: Text(l.setBackend),
            subtitle: Text(ApiConstants.baseUrl),
          ),
          ListTile(
            leading: const Icon(Icons.bug_report_outlined),
            title: Text(l.setDiagnostics),
            subtitle: Text(keepAll(l.setDiagnosticsSub)),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const DiagnosticsScreen()),
            ),
          ),
          const _DemoSeedTile(),
          // 전시 부스 사용성 측정(기본 꺼짐) — 같은 '운영·점검' 묶음.
          const UsabilitySettingsTile(),
          // 전시 동안 입력·정정 기록(기본 꺼짐) — 전시 뒤 평가·재학습 재료.
          const ExhibitLogSettingsTile(),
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
            leading: const Icon(Icons.privacy_tip_outlined),
            title: Text(l.setPrivacy),
            subtitle: Text(keepAll(l.setPrivacySub)),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const PrivacyPolicyScreen()),
            ),
          ),
          ListTile(
            leading: const Icon(Icons.description_outlined),
            title: Text(l.setLicenses),
            subtitle: Text(keepAll(l.setLicensesSub)),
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

/// 아침 브리핑·저녁 한 줄 기록 — 켜고 끄기와 시각. 바꾸면 그 자리에서 다시 건다.
/// 시각 줄은 스위치가 켜져 있을 때만 눌리고, 값은 부제로 보인다(320dp·큰 글씨에서
/// 제목 옆에 두면 자리가 없다).
class NotificationSettingsSection extends StatefulWidget {
  const NotificationSettingsSection({
    super.key,
    @visibleForTesting this.pickTime,
  });

  /// 테스트에서 시각 선택기를 바꿔 끼운다(기본 [showTimePicker]).
  final Future<TimeOfDay?> Function(BuildContext context, TimeOfDay initial)?
  pickTime;

  @override
  State<NotificationSettingsSection> createState() =>
      _NotificationSettingsSectionState();
}

class _NotificationSettingsSectionState
    extends State<NotificationSettingsSection> {
  final _settings = DailyBriefSettings();
  bool? _morningOn; // null=저장값 로딩 중
  bool? _eveningOn;
  String _morningTime = DailyBriefSettings.defaultMorningTime;
  String _eveningTime = DailyBriefSettings.defaultEveningTime;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final morningOn = await _settings.morningEnabled();
    final eveningOn = await _settings.eveningEnabled();
    final morningTime = await _settings.morningTime();
    final eveningTime = await _settings.eveningTime();
    if (!mounted) return;
    setState(() {
      _morningOn = morningOn;
      _eveningOn = eveningOn;
      _morningTime = morningTime;
      _eveningTime = eveningTime;
    });
  }

  TimeOfDay _timeOf(String hhmm, String fallback) {
    final (h, m) = parseHhmm(hhmm, fallback: fallback);
    return TimeOfDay(hour: h, minute: m);
  }

  String _label(String hhmm, String fallback) => MaterialLocalizations.of(
    context,
  ).formatTimeOfDay(_timeOf(hhmm, fallback));

  Future<TimeOfDay?> _pick(TimeOfDay initial) =>
      (widget.pickTime ?? (c, t) => showTimePicker(context: c, initialTime: t))(
        context,
        initial,
      );

  static String _hhmm(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  Future<void> _toggleMorning(bool v) async {
    setState(() => _morningOn = v);
    await _settings.setMorningEnabled(v);
    await scheduleDailyBriefs();
  }

  Future<void> _toggleEvening(bool v) async {
    setState(() => _eveningOn = v);
    await _settings.setEveningEnabled(v);
    await scheduleDailyBriefs();
  }

  Future<void> _pickMorning() async {
    final picked = await _pick(
      _timeOf(_morningTime, DailyBriefSettings.defaultMorningTime),
    );
    if (picked == null || !mounted) return;
    setState(() => _morningTime = _hhmm(picked));
    await _settings.setMorningTime(_morningTime);
    await scheduleDailyBriefs();
  }

  Future<void> _pickEvening() async {
    final picked = await _pick(
      _timeOf(_eveningTime, DailyBriefSettings.defaultEveningTime),
    );
    if (picked == null || !mounted) return;
    setState(() => _eveningTime = _hhmm(picked));
    await _settings.setEveningTime(_eveningTime);
    await scheduleDailyBriefs();
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.wb_sunny_outlined),
          title: Text(l.setMorningBrief),
          subtitle: Text(keepAll(l.setMorningBriefSub)),
          value: _morningOn ?? false,
          onChanged: _morningOn == null ? null : _toggleMorning,
        ),
        ListTile(
          leading: const SizedBox.square(dimension: 24),
          title: Text(l.setBriefTime),
          subtitle: Text(
            _label(_morningTime, DailyBriefSettings.defaultMorningTime),
          ),
          trailing: const Icon(Icons.schedule_outlined),
          enabled: _morningOn == true,
          onTap: _pickMorning,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.nightlight_outlined),
          title: Text(l.setEveningPrompt),
          subtitle: Text(keepAll(l.setEveningPromptSub)),
          value: _eveningOn ?? false,
          onChanged: _eveningOn == null ? null : _toggleEvening,
        ),
        ListTile(
          leading: const SizedBox.square(dimension: 24),
          title: Text(l.setBriefTime),
          subtitle: Text(
            _label(_eveningTime, DailyBriefSettings.defaultEveningTime),
          ),
          trailing: const Icon(Icons.schedule_outlined),
          enabled: _eveningOn == true,
          onTap: _pickEvening,
        ),
      ],
    );
  }
}

/// 팔레트 견본(24dp) — 원을 반으로 갈라 왼쪽은 primary, 오른쪽은 primaryContainer.
/// 현재 밝기의 값이라 다크에서는 다크 쌍이 보인다.
class _PaletteSwatch extends StatelessWidget {
  const _PaletteSwatch({required this.palette});

  final ThemePalette palette;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = AppTheme.scheme(theme.brightness, palette);
    // 이름이 바로 옆에 있으니 견본은 장식 — 낭독에서 뺀다.
    return ExcludeSemantics(child: _swatch(theme, scheme));
  }

  Widget _swatch(ThemeData theme, ColorScheme scheme) {
    // 반원 둘을 끊긴 그라데이션 하나로 그린다. Row 에 빈 ColoredBox 를 넣으면 높이가 0 이
    // 되어 견본이 빈 원으로 보였다.
    return Container(
      width: 24,
      height: 24,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        border: Border.all(color: theme.colorScheme.outlineVariant),
        gradient: LinearGradient(
          colors: [
            scheme.primary,
            scheme.primary,
            scheme.primaryContainer,
            scheme.primaryContainer,
          ],
          stops: const [0, 0.5, 0.5, 1],
        ),
      ),
    );
  }
}

/// 백업 섹션: 내보내기/가져오기 + 백업 비밀번호 + 자동 백업.
/// 비밀번호는 저장하지 않고(단방향 검증값만 보관) 사용할 때마다 입력받는다.
class _BackupSection extends StatefulWidget {
  const _BackupSection();

  @override
  State<_BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends State<_BackupSection> {
  final _service = BackupService();
  bool? _autoBackup; // null=저장값 로딩 중
  bool _hasPassphrase = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final auto = await _service.isAutoBackupEnabled();
    final verifier = await _service.passphraseVerifier();
    if (mounted) {
      setState(() {
        _autoBackup = auto;
        _hasPassphrase = verifier != null;
      });
    }
  }

  /// 비밀번호 1회 입력 다이얼로그. [verify]=true 면 저장된 검증값과 대조해
  /// 오타로 암호화하면 본인도 못 여는 사고를 막는다. 취소 시 null.
  Future<String?> _promptPassphrase({required bool verify}) async {
    final l = AppLocalizations.of(context)!;
    final controller = TextEditingController();
    String? error;
    bool checking = false;
    final result = await showDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(l.backupPassEnterTitle),
          content: TextField(
            controller: controller,
            obscureText: true,
            autofocus: true,
            decoration: InputDecoration(
              labelText: l.backupPassField,
              errorText: error,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l.commonCancel),
            ),
            FilledButton(
              onPressed: checking
                  ? null
                  : () async {
                      final value = controller.text;
                      if (value.isEmpty) return;
                      if (verify) {
                        setDialogState(() => checking = true);
                        final verifier = await _service.passphraseVerifier();
                        final ok =
                            verifier != null &&
                            await BackupCrypto.checkVerifier(value, verifier);
                        if (!context.mounted) return;
                        if (!ok) {
                          setDialogState(() {
                            checking = false;
                            error = l.backupPassWrong;
                          });
                          return;
                        }
                      }
                      if (context.mounted) Navigator.pop(context, value);
                    },
              child: Text(l.commonSave),
            ),
          ],
        ),
      ),
    );
    controller.dispose();
    return result;
  }

  /// 새 비밀번호 설정/변경 다이얼로그(입력 2회로 오타 방지). 취소 시 null.
  Future<String?> _promptNewPassphrase() async {
    final l = AppLocalizations.of(context)!;
    final pw = TextEditingController();
    final confirm = TextEditingController();
    String? error;
    final result = await showDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(l.backupPassSetTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: pw,
                obscureText: true,
                autofocus: true,
                decoration: InputDecoration(labelText: l.backupPassNew),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: confirm,
                obscureText: true,
                decoration: InputDecoration(
                  labelText: l.backupPassConfirmField,
                  errorText: error,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: Text(l.commonCancel),
            ),
            FilledButton(
              onPressed: () {
                if (pw.text.length < 4) {
                  setDialogState(() => error = l.backupPassTooShort);
                  return;
                }
                if (pw.text != confirm.text) {
                  setDialogState(() => error = l.backupPassMismatch);
                  return;
                }
                Navigator.pop(context, pw.text);
              },
              child: Text(l.commonSave),
            ),
          ],
        ),
      ),
    );
    pw.dispose();
    confirm.dispose();
    return result;
  }

  Future<void> _setOrChangePassphrase() async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final value = await _promptNewPassphrase();
    if (value == null) return;
    await _service.setPassphraseVerifier(
      await BackupCrypto.makeVerifier(value),
    );
    if (mounted) setState(() => _hasPassphrase = true);
    showAppSnack(messenger, l.backupPassSaved);
  }

  Future<void> _clearPassphrase() async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: Text(l.backupPassClear),
        content: Text(keepAll(l.backupPassClearConfirm)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.backupPassClear),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _service.setPassphraseVerifier(null);
    if (mounted) setState(() => _hasPassphrase = false);
    showAppSnack(messenger, l.backupPassCleared);
  }

  /// 비밀번호가 이미 있을 때: 변경/해제 중 선택.
  Future<void> _managePassphrase() async {
    final l = AppLocalizations.of(context)!;
    final action = await showDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: Text(l.backupPassTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: Text(l.commonCancel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, 'clear'),
            child: Text(l.backupPassClear),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, 'change'),
            child: Text(l.backupPassChange),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (action == 'change') await _setOrChangePassphrase();
    if (action == 'clear') await _clearPassphrase();
  }

  Future<void> _export() async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    // async 갭 이전에 잡는다 — 나중에 계산하면 위젯이 사라졌을 수 있다.
    final origin = sharePopoverOrigin(context);
    String? passphrase;
    if (_hasPassphrase) {
      // 비밀번호는 보관하지 않으므로 내보내기 시점마다 입력받아 암호화한다.
      passphrase = await _promptPassphrase(verify: true);
      if (passphrase == null) return;
    }
    final path = await BackupService().exportToFile(passphrase: passphrase);
    showAppSnack(messenger, l.setExportDone(path));
    // 앱 전용 저장소는 기기 밖으로 못 나가므로 공유 시트로 내보낸다.
    await Share.shareXFiles(
      [XFile(path, mimeType: 'application/json')],
      subject: 'D-AI-LY backup',
      // iPad 는 공유 시트가 팝오버라 기준 사각형이 필요하다. 없으면 share_plus 가
      // 크래시하거나 UI 가 멈춘다(iPhone 에서는 무시되는 값).
      sharePositionOrigin: origin,
    );
  }

  Future<void> _import() async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: Text(l.setImportConfirmTitle),
        content: Text(keepAll(l.setImportConfirmBody)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.setImportPick),
          ),
        ],
      ),
    );
    if (ok != true) return;
    const jsonGroup = XTypeGroup(
      label: 'JSON',
      extensions: ['json'],
      mimeTypes: ['application/json'],
      // iOS 는 UTI 가 비어 있으면 ArgumentError 를 던진다(파일 선택 자체가 실패).
      // extensions/mimeTypes 는 iOS 에서 무시되므로 이 줄이 없으면 백업 가져오기가
      // iOS 에서 아예 동작하지 않는다.
      uniformTypeIdentifiers: ['public.json'],
    );
    final picked = await openFile(acceptedTypeGroups: [jsonGroup]);
    if (picked == null) return;
    final content = await picked.readAsString();
    String? passphrase;
    if (BackupCrypto.isEncrypted(content)) {
      if (!mounted) return;
      // 파일에 쓰인 비밀번호는 현재 설정과 다를 수 있어 검증 없이 입력만 받는다.
      passphrase = await _promptPassphrase(verify: false);
      if (passphrase == null) return;
    }
    try {
      await BackupService().importFromJson(content, passphrase: passphrase);
      // DB 전체가 바뀌었다 — 화면마다 무효화하는 대신 앱을 새로 만든다(남는 캐시 없음).
      if (mounted) AppRestart.restart(context, notice: l.setImportDone);
    } on BackupPassphraseException {
      showAppSnack(messenger, l.backupPassWrong, tone: SnackTone.error);
    } catch (e) {
      debugPrint('backup import failed: $e');
      showAppSnack(messenger, l.setImportMissing, tone: SnackTone.error);
    }
  }

  Future<void> _toggleAutoBackup(bool value) async {
    setState(() => _autoBackup = value);
    await _service.setAutoBackupEnabled(value);
    if (!value) return;
    // 켜는 즉시 오늘 자 백업을 하나 만들어 효과를 바로 보여준다.
    try {
      await _service.runAutoBackup();
    } catch (e) {
      debugPrint('auto backup failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ListTile(
          leading: const Icon(Icons.upload_file),
          title: Text(l.setExport),
          subtitle: Text(
            keepAll(_hasPassphrase ? l.setExportSubEncrypted : l.setExportSub),
          ),
          onTap: _export,
        ),
        ListTile(
          leading: const Icon(Icons.download),
          title: Text(l.setImport),
          subtitle: Text(keepAll(l.setImportSub)),
          onTap: _import,
        ),
        ListTile(
          leading: const Icon(Icons.key_outlined),
          title: Text(l.backupPassTitle),
          subtitle: Text(
            keepAll(_hasPassphrase ? l.backupPassOn : l.backupPassOff),
          ),
          onTap: _hasPassphrase ? _managePassphrase : _setOrChangePassphrase,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.backup_outlined),
          title: Text(l.backupAutoTitle),
          subtitle: Text(keepAll(l.backupAutoSub)),
          value: _autoBackup ?? false,
          onChanged: _autoBackup == null ? null : _toggleAutoBackup,
        ),
      ],
    );
  }
}

/// 기기 기록 모두 지우기(docs/PRIVACY.md 5절). 두 번 확인한 뒤 [DeviceDataWiper] 로 지우고
/// 앱을 새로 만든다. 백업 묶음 바로 아래에 두어 '먼저 내보내기'를 안내하는 문구와 이어진다.
class _WipeTile extends StatefulWidget {
  const _WipeTile();

  @override
  State<_WipeTile> createState() => _WipeTileState();
}

class _WipeTileState extends State<_WipeTile> {
  bool _busy = false;

  Future<bool> _confirm({
    required String title,
    required String body,
    required String action,
    bool destructive = false,
  }) async {
    final l = AppLocalizations.of(context)!;
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(keepAll(body))),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l.commonCancel),
          ),
          FilledButton(
            style: destructive
                ? FilledButton.styleFrom(
                    backgroundColor: Theme.of(ctx).colorScheme.error,
                    foregroundColor: Theme.of(ctx).colorScheme.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(action),
          ),
        ],
      ),
    );
    return ok == true;
  }

  Future<void> _wipe() async {
    final l = AppLocalizations.of(context)!;
    if (!await _confirm(
      title: l.setWipeConfirmTitle,
      body: l.setWipeConfirmBody,
      action: l.setWipeContinue,
    )) {
      return;
    }
    if (!mounted) return;
    if (!await _confirm(
      title: l.setWipeFinalTitle,
      body: l.setWipeFinalBody,
      action: l.setWipeAction,
      destructive: true,
    )) {
      return;
    }
    setState(() => _busy = true);
    try {
      await const DeviceDataWiper().wipeAll();
      if (mounted) AppRestart.restart(context, notice: l.setWipeDone);
    } catch (e) {
      debugPrint('wipe failed: $e');
      if (mounted) {
        setState(() => _busy = false);
        showAppSnackOf(context, l.errorMsg, tone: SnackTone.error);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    final error = Theme.of(context).colorScheme.error;
    return ListTile(
      leading: Icon(Icons.delete_forever_outlined, color: error),
      title: Text(l.setWipe, style: TextStyle(color: error)),
      subtitle: Text(keepAll(l.setWipeSub)),
      trailing: _busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      onTap: _busy ? null : _wipe,
    );
  }
}

/// 시연용 시드 데이터 넣기/지우기.
///
/// 데모 직전에 빈 앱을 "한 달 쓴 앱"으로 만든다. 사용자 데이터와 섞여도 시드만 지운다
/// ([DemoSeedService.marker]). 진단 로그 옆에 두는 이유: 같은 '운영·점검' 묶음이고,
/// 일반 사용자에게 눈에 띄는 자리가 아니어야 해서다.
class _DemoSeedTile extends ConsumerStatefulWidget {
  const _DemoSeedTile();

  @override
  ConsumerState<_DemoSeedTile> createState() => _DemoSeedTileState();
}

class _DemoSeedTileState extends ConsumerState<_DemoSeedTile> {
  static const _service = DemoSeedService();
  bool _seeded = false;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _service.isSeeded().then((v) {
      if (mounted) setState(() => _seeded = v);
    });
  }

  /// 시드가 건드린 달(이번 달·지난 달)과 일정·목표 화면을 모두 새로고침한다.
  void _refreshAll() {
    final now = DateTime.now();
    invalidateCalendarRelated(ref);
    invalidateMoneyRelated(ref, month: ym(now));
    invalidateMoneyRelated(
      ref,
      month: ym(DateTime(now.year, now.month - 1, 1)),
    );
    invalidateTaskRelated(ref);
    // 시드가 예산도 넣는다 — 모두 지우기 뒤 넣으면 예산 카드가 '예산 설정하기'로 남았다
    // (10-06 리허설 결함 7).
    ref.invalidate(budgetsProvider);
    // 입력 기록도 넣는다 — 입력바의 최근 입력 칩이 바로 보이게.
    ref.invalidate(inputSuggestionsProvider);
  }

  Future<void> _run(Future<String> Function(AppLocalizations l) action) async {
    if (_busy) return;
    final l = AppLocalizations.of(context)!;
    setState(() => _busy = true);
    try {
      final msg = await action(l);
      _seeded = await _service.isSeeded();
      if (!mounted) return;
      _refreshAll();
      showAppSnackOf(context, msg);
    } catch (e) {
      debugPrint('demo seed failed: $e');
      if (mounted) {
        showAppSnackOf(context, l.errorMsg, tone: SnackTone.error);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _ask() async {
    final l = AppLocalizations.of(context)!;
    final choice = await showDialog<String>(
      context: context,
      useRootNavigator: false,
      builder: (ctx) => AlertDialog(
        title: Text(l.setDemoSeed),
        content: Text(keepAll(l.setDemoSeedPrompt)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: Text(l.commonCancel),
          ),
          if (_seeded)
            TextButton(
              onPressed: () => Navigator.pop(ctx, 'clear'),
              child: Text(l.setDemoSeedClear),
            ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, 'seed'),
            child: Text(l.setDemoSeedInsert),
          ),
        ],
      ),
    );
    if (choice == 'seed') {
      await _run((l) async {
        final total = (await _service.seed()).total;
        // 반복 일정·월급 회차는 앱 시작 때만 펼쳐진다 — 넣은 직후 주 보기의 월·화·목이
        // 비지 않게 지금 펼친다(10-28 확인, 관람객 사이 정리는 재실행을 건너뛸 수 있다).
        await RecurrenceService().run();
        return l.setDemoSeedDone(total);
      });
    } else if (choice == 'clear') {
      await _run((l) async {
        await _service.clear();
        return l.setDemoSeedCleared;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return ListTile(
      leading: const Icon(Icons.science_outlined),
      title: Text(l.setDemoSeed),
      subtitle: Text(
        keepAll(_seeded ? l.setDemoSeedSubSeeded : l.setDemoSeedSub),
      ),
      trailing: _busy
          ? const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : null,
      onTap: _busy ? null : _ask,
    );
  }
}

/// 온디바이스 선행 초안 토글.
///
/// 기본 off 다(10-05 결정). 맥에서는 온디바이스 지연 중앙 321ms 로 온라인(821ms)보다
/// 빨랐지만 3초 넘는 문장이 있고, 제품 기기(폰)의 지연·배터리는 재지 않았다. 켜면 같은
/// 문장을 두 번 추론한다. 시연에서 보여 줄 때만 사용자가 직접 켠다.
class _DraftPreviewTile extends StatefulWidget {
  const _DraftPreviewTile();

  @override
  State<_DraftPreviewTile> createState() => _DraftPreviewTileState();
}

class _DraftPreviewTileState extends State<_DraftPreviewTile> {
  bool? _enabled; // null = 저장값 로딩 중

  @override
  void initState() {
    super.initState();
    AppPrefs().draftPreview().then((v) {
      if (mounted) setState(() => _enabled = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return SwitchListTile(
      secondary: const Icon(Icons.bolt_outlined),
      title: Text(l.setDraftPreview),
      subtitle: Text(keepAll(l.setDraftPreviewSub)),
      value: _enabled ?? false,
      onChanged: _enabled == null
          ? null
          : (v) async {
              setState(() => _enabled = v);
              await AppPrefs().setDraftPreview(v);
            },
    );
  }
}

/// 상호작용 기록 서버 동기화 **동의** 토글.
///
/// 전송 경로는 아직 없다 — 이 스위치는 동의 상태만 기록한다. 부제가 그 사실을
/// 말한다: 켜 놓았는데 아무것도 안 나가는 상태를 "동기화 중"으로 오해하면
/// 프라이버시 정책과 어긋난다. 업로더가 생기면 **동의 이후** 기록만 보낸다.
class _InsightsSyncTile extends StatefulWidget {
  const _InsightsSyncTile();

  @override
  State<_InsightsSyncTile> createState() => _InsightsSyncTileState();
}

class _InsightsSyncTileState extends State<_InsightsSyncTile> {
  bool? _enabled; // null = 저장값 로딩 중

  @override
  void initState() {
    super.initState();
    AppPrefs().insightsServerSync().then((v) {
      if (mounted) setState(() => _enabled = v);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return SwitchListTile(
      secondary: const Icon(Icons.cloud_sync_outlined),
      title: Text(l.setInsightsSync),
      subtitle: Text(keepAll(l.setInsightsSyncSub)),
      value: _enabled ?? false,
      onChanged: _enabled == null
          ? null
          : (v) async {
              setState(() => _enabled = v);
              await AppPrefs().setInsightsServerSync(v);
              // 끄면 서버에 올라간 사본도 지운다(철회). 켜면 다음 일일 작업부터 올린다.
              if (!v) await InsightsUploader().withdraw();
            },
    );
  }
}

/// 앱 잠금(생체인증) 토글 — local_auth 지원 플랫폼(Android·iOS·macOS)에서만 노출.
class _AppLockTile extends StatefulWidget {
  const _AppLockTile();

  @override
  State<_AppLockTile> createState() => _AppLockTileState();
}

class _AppLockTileState extends State<_AppLockTile> {
  bool? _enabled; // null=저장값 로딩 중
  bool _busy = false; // 인증 진행 중 재탭 방지(auth_in_progress 예외 악용 차단)

  @override
  void initState() {
    super.initState();
    AppLockService().isEnabled().then((v) {
      if (mounted) setState(() => _enabled = v);
    });
  }

  Future<void> _toggle(bool value) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final l = AppLocalizations.of(context)!;
      // 켤 때 즉시 인증을 요구해 '잠갔는데 못 여는' 사고를 막고,
      // 끌 때도 본인 확인 없이는 보안이 해제되지 않게 한다.
      final ok = await AppLockService().authenticate(l.appLockReason);
      if (!ok) return;
      await AppLockService().setEnabled(value);
      if (mounted) setState(() => _enabled = value);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return SwitchListTile(
      secondary: const Icon(Icons.fingerprint),
      title: Text(l.setAppLock),
      subtitle: Text(keepAll(l.setAppLockSub)),
      value: _enabled ?? false,
      onChanged: (_enabled == null || _busy) ? null : _toggle,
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
      // 다운로드 3단계는 FunctionGemmaLlm.downloadModel 단일 구현이 갖는다.
      await FunctionGemmaLlm.instance.downloadModel(
        onProgress: (p) {
          if (mounted) setState(() => _progress = p);
        },
      );
      await FunctionGemmaLlm.instance.reset();
      showAppSnack(messenger, l.modelDownloadDone);
    } catch (e) {
      debugPrint('model download failed: $e');
      showAppSnack(messenger, l.modelDownloadFail, tone: SnackTone.error);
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
      showAppSnack(messenger, l.modelDeleted);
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
                borderRadius: BorderRadius.circular(AppRadius.xs),
              ),
            )
          : Text(
              keepAll(
                _installed == true ? l.setOfflineModelOn : l.setOfflineModelOff,
              ),
            ),
      trailing: downloading
          ? Text('${((_progress ?? 0) * 100).round()}%')
          : (_installed == true
                ? IconButton(
                    tooltip: l.a11yDeleteModel,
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

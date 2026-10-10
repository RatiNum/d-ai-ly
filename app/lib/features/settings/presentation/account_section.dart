import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';

import '../../../core/network/dio_factory.dart';
import '../../../core/services/auth_service.dart';
import '../../../l10n/app_localizations.dart';
import '../../../shared/app_snack.dart';
import '../../../shared/keep_all.dart';

/// 설정 > 계정 — 소셜 로그인(Google·Apple)·로그아웃·계정 삭제.
///
/// **로그인은 선택이다.** 비로그인 문구가 그 사실을 명시한다("모든 기능은 로그인
/// 없이 사용 가능"). 로그인을 강요하는 앱처럼 보이는 순간 로컬 우선이라는 이 앱의
/// 정체성이 흐려진다.
class AccountSection extends StatefulWidget {
  const AccountSection({super.key});

  @override
  State<AccountSection> createState() => _AccountSectionState();
}

class _AccountSectionState extends State<AccountSection> {
  bool _busy = false; // 로그인 연타·중복 삭제 방지

  Future<void> _run(Future<void> Function() action, {String? failMsg}) async {
    if (_busy) return;
    setState(() => _busy = true);
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    try {
      await action();
    } on AuthCancelledException {
      // 사용자가 시트를 닫았다 — 실패 스낵을 띄우면 오히려 이상하다.
    } catch (e) {
      debugPrint('account action 실패: $e');
      showAppSnack(
        messenger,
        failMsg ?? l.acctSignInFail,
        tone: SnackTone.error,
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final l = AppLocalizations.of(context)!;
    final messenger = ScaffoldMessenger.of(context);
    final ok = await showDialog<bool>(
      context: context,
      useRootNavigator: false,
      builder: (context) => AlertDialog(
        title: Text(l.acctDelete),
        content: Text(keepAll(l.acctDeleteConfirm)),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l.commonDelete),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await _run(() async {
      // 순서가 중요하다: 서버 삭제 → Firebase 계정 삭제 → 로그아웃.
      // 서버 삭제는 살아 있는 토큰이 필요하므로 반드시 먼저다.
      await buildDio().delete('/account');
      try {
        await AuthService.instance.deleteAccount();
      } on FirebaseAuthException catch (e) {
        // requires-recent-login: 오래된 세션은 재인증 없이 삭제가 안 된다.
        // 서버 데이터는 이미 지웠으므로 로그아웃으로 마무리한다 — Firebase
        // 계정 껍데기는 다음 로그인 때 재사용되고 개인 정보는 남지 않는다.
        debugPrint('firebase 계정 삭제 보류(${e.code}) — 로그아웃으로 마무리');
      }
      await AuthService.instance.signOut();
      showAppSnack(messenger, l.acctDeleteDone);
    });
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context)!;
    return StreamBuilder<User?>(
      stream: AuthService.instance.userChanges,
      initialData: AuthService.instance.currentUser,
      builder: (context, snapshot) {
        final user = snapshot.data;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            ListTile(
              title: Text(
                l.acctSection,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
            if (user == null) ...[
              ListTile(
                leading: const Icon(Icons.account_circle_outlined),
                // 제목은 짧은 상태 한마디, 설명은 부제로(예전엔 제목이 길어 '가능' 한 단어만
                // 둘째 줄로 넘어갔다). 부제는 어절 단위로 줄을 바꾼다.
                title: Text(l.acctSignedOut),
                subtitle: Text(keepAll(l.acctWhySignIn)),
              ),
              ListTile(
                leading: const Icon(Icons.login),
                title: Text(l.acctGoogle),
                enabled: !_busy,
                onTap: () =>
                    _run(() => AuthService.instance.signInWithGoogle()),
              ),
              // Apple 로그인은 iOS 에서만 — 심사 지침 4.8(타사 로그인을 넣으면
              // Apple 로그인 필수)은 iOS 요건이고, Android 웹뷰 경유는 UX 가 나쁘다.
              if (AuthService.appleAvailable)
                ListTile(
                  leading: const Icon(Icons.apple),
                  title: Text(l.acctApple),
                  enabled: !_busy,
                  onTap: () =>
                      _run(() => AuthService.instance.signInWithApple()),
                ),
            ] else ...[
              ListTile(
                leading: const Icon(Icons.account_circle),
                title: Text(user.displayName ?? user.email ?? user.uid),
                subtitle: Text(user.email ?? ''),
              ),
              ListTile(
                leading: const Icon(Icons.logout),
                title: Text(l.acctSignOut),
                // 요청 시점 install→계정 승격(백엔드)의 프라이버시 트레이드오프를 숨기지 않는다.
                subtitle: Text(keepAll(l.acctLinkedNote)),
                enabled: !_busy,
                onTap: () => _run(() => AuthService.instance.signOut()),
              ),
              ListTile(
                leading: const Icon(Icons.delete_forever_outlined),
                title: Text(l.acctDelete),
                enabled: !_busy,
                onTap: _delete,
              ),
            ],
          ],
        );
      },
    );
  }
}

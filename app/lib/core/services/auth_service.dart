import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:sign_in_with_apple/sign_in_with_apple.dart';

import '../../firebase_options.dart';
import '../platform/platform_caps.dart';

/// 소셜 로그인(Google·Apple) — Firebase Auth 래퍼.
///
/// **로그인은 선택이다.** 이 앱은 로컬 우선이라 로그인 없이 전 기능이 동작하고,
/// 로그인이 여는 것은 서버 측 부가 기능(프리미엄·동의 기반 동기화)뿐이다.
/// 비밀번호·세션 저장은 전부 Firebase SDK 몫이고, 우리는 ID 토큰을 받아
/// Authorization 헤더로 보내기만 한다(검증은 백엔드 firebase-admin).
///
/// ■ Apple 로그인이 있는 이유
/// iOS 심사 지침 4.8: 타사 소셜 로그인을 넣으면 Apple 로그인을 함께 제공해야
/// 한다. Google 만 넣고 내면 리젝이다. Android 에서는 Apple 버튼을 숨긴다
/// (동작은 하지만 웹뷰 경유라 UX 가 나쁘고, 요건도 iOS 에만 있다). macOS 는
/// 같은 네이티브 시트가 있어 보여 준다(서명에 Sign in with Apple 자격 필요).
class AuthService {
  AuthService._();

  static final AuthService instance = AuthService._();

  FirebaseAuth get _auth => FirebaseAuth.instance;

  /// Firebase 앱이 떠 있음을 보장한다.
  ///
  /// 초기화는 원래 PushService.init(비동기, unawaited)이 하는데, 사용자가 앱을
  /// 켜자마자 설정 > 로그인부터 누르면 그보다 먼저 도착할 수 있다. initializeApp
  /// 을 중복 호출하면 duplicate-app 예외가 나므로 apps 가 비어 있을 때만 부른다.
  Future<void> _ensureFirebase() async {
    if (Firebase.apps.isNotEmpty) return;
    await Firebase.initializeApp(
      options: DefaultFirebaseOptions.currentPlatform,
    );
  }

  /// 현재 로그인 상태 스트림(설정 화면이 구독).
  Stream<User?> get userChanges async* {
    // 초기화 전에 FirebaseAuth.instance 를 만지면 예외가 난다 — 설정 화면이
    // 로그인 전에 열리는 것은 정상 경로이므로 여기서 보장한다.
    await _ensureFirebase();
    yield* _auth.userChanges();
  }

  User? get currentUser =>
      Firebase.apps.isEmpty ? null : _auth.currentUser;

  /// Apple 버튼을 보여 줄 플랫폼인가.
  static bool get appleAvailable => PlatformCaps.appleSignIn;

  /// 서버 요청에 실을 ID 토큰. 비로그인이면 null — 호출부는 헤더를 생략한다.
  ///
  /// Firebase SDK 가 만료(1시간) 전 자동 갱신을 관리하므로 여기서는 꺼내기만
  /// 한다. 실패해도 던지지 않는다 — 토큰이 없으면 익명으로 동작하면 된다.
  Future<String?> idToken() async {
    try {
      // Firebase 미초기화면 로그인한 적도 없다 — 익명으로 진행.
      if (Firebase.apps.isEmpty) return null;
      return await _auth.currentUser?.getIdToken();
    } catch (e) {
      debugPrint('idToken 획득 실패(익명 진행): $e');
      return null;
    }
  }

  Future<UserCredential> signInWithGoogle() async {
    await _ensureFirebase();
    final googleUser = await GoogleSignIn().signIn();
    if (googleUser == null) {
      // 사용자가 시트를 닫았다 — 에러가 아니라 취소다.
      throw const AuthCancelledException();
    }
    final googleAuth = await googleUser.authentication;
    final credential = GoogleAuthProvider.credential(
      accessToken: googleAuth.accessToken,
      idToken: googleAuth.idToken,
    );
    return _auth.signInWithCredential(credential);
  }

  Future<UserCredential> signInWithApple() async {
    await _ensureFirebase();
    final apple = await SignInWithApple.getAppleIDCredential(
      scopes: [
        AppleIDAuthorizationScopes.email,
        AppleIDAuthorizationScopes.fullName,
      ],
    );
    final credential = OAuthProvider('apple.com').credential(
      idToken: apple.identityToken,
      accessToken: apple.authorizationCode,
    );
    return _auth.signInWithCredential(credential);
  }

  Future<void> signOut() async {
    // Google 세션도 함께 끊는다 — 안 끊으면 다음 로그인 때 계정 선택지가
    // 안 뜨고 이전 계정으로 바로 들어가 계정 전환이 불가능해진다.
    try {
      await GoogleSignIn().signOut();
    } catch (_) {
      // Google 로그인으로 들어온 게 아니면 실패할 수 있다 — 무해.
    }
    await _auth.signOut();
  }

  /// Firebase 계정 삭제. 서버 데이터는 백엔드 DELETE /account 가 지운다
  /// (호출 순서: 서버 먼저 — 토큰이 살아 있을 때 해야 한다).
  Future<void> deleteAccount() async {
    await _auth.currentUser?.delete();
  }
}

/// 사용자가 로그인 시트를 닫은 경우 — 실패 스낵을 띄우면 안 되는 상황.
class AuthCancelledException implements Exception {
  const AuthCancelledException();
}

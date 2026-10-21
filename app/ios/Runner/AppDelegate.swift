import Flutter
import UIKit
import UserNotifications
import flutter_local_notifications

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {

  /// 앱 잠금이 켜져 있는가(= Dart 쪽 setSecureFlag). Android 의 FLAG_SECURE 와 같은
  /// 채널(`daily/secure`)을 쓰지만 **보호 수준은 플랫폼상 동일하지 않다** — 아래 참고.
  private var secureEnabled = false
  private var privacyOverlay: UIView?

  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    let center = NotificationCenter.default
    // 앱 전환기 스냅샷은 '비활성화되는 순간'에 찍힌다 — 그 전에 가려야 한다.
    center.addObserver(
      self, selector: #selector(handleWillResignActive),
      name: UIApplication.willResignActiveNotification, object: nil)
    center.addObserver(
      self, selector: #selector(handleDidBecomeActive),
      name: UIApplication.didBecomeActiveNotification, object: nil)
    // 화면 녹화·미러링은 진행 중 감지가 가능하다.
    center.addObserver(
      self, selector: #selector(handleCaptureChanged),
      name: UIScreen.capturedDidChangeNotification, object: nil)
    // 앱이 앞에 떠 있을 때 울린 로컬 알림(시작 넛지·일정 알림·FCM 포그라운드 중계)도
    // 배너로 보이게 한다. 대리자가 없으면 iOS 는 포그라운드 알림을 조용히 버린다 —
    // FlutterAppDelegate 가 받은 콜백을 flutter_local_notifications 로 넘긴다.
    UNUserNotificationCenter.current().delegate = self
    // 앱을 띄우지 않는 알림 버튼(완료·내일로·30분 뒤 다시·답장)은 플러그인이 별도
    // 엔진을 띄워 처리한다. 그 엔진에도 플러그인(DB·설정)을 등록해야 Dart 쪽 처리가
    // 돌아간다 — 없으면 버튼이 눌려도 조용히 아무 일도 일어나지 않는다.
    FlutterLocalNotificationsPlugin.setPluginRegistrantCallback { registry in
      GeneratedPluginRegistrant.register(with: registry)
    }
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    // Android MainActivity 의 `daily/secure` 핸들러와 짝을 이룬다. Dart 쪽
    // AppLockService.setSecureFlag 는 두 플랫폼에서 같은 호출을 보낸다.
    let secureChannel = FlutterMethodChannel(
      name: "daily/secure",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    secureChannel.setMethodCallHandler { [weak self] call, result in
      guard call.method == "setSecure" else {
        result(FlutterMethodNotImplemented)
        return
      }
      self?.secureEnabled = (call.arguments as? Bool) ?? false
      self?.updateOverlayForCapture()
      result(nil)
    }

    // 284MB 온디바이스 모델을 iCloud 백업에서 제외한다. Application Support 는
    // 기본 백업 대상이라 그냥 두면 사용자 iCloud 용량을 말없이 먹고, Apple 의
    // iOS Data Storage Guidelines("다시 받을 수 있는 데이터는 백업 금지") 위반이라
    // 심사 거절 사유가 된다. 모델은 GitHub 릴리스에서 언제든 다시 받을 수 있다.
    let storageChannel = FlutterMethodChannel(
      name: "daily/storage",
      binaryMessenger: engineBridge.applicationRegistrar.messenger()
    )
    storageChannel.setMethodCallHandler { call, result in
      guard call.method == "excludeFromBackup",
            let path = call.arguments as? String else {
        result(FlutterMethodNotImplemented)
        return
      }
      var url = URL(fileURLWithPath: path)
      var values = URLResourceValues()
      values.isExcludedFromBackup = true
      do {
        try url.setResourceValues(values)
        result(nil)
      } catch {
        result(FlutterError(
          code: "EXCLUDE_FAILED",
          message: error.localizedDescription,
          details: path
        ))
      }
    }
  }

  // MARK: - 화면 보호
  //
  // ⚠️ iOS 에는 Android 의 FLAG_SECURE 에 해당하는 API 가 없다. 스크린샷을 막을
  // 방법이 공식적으로 없으므로 **보호 범위가 Android 보다 좁다**. 여기서 막는 것은
  //   ① 앱 전환기(최근 앱) 미리보기에 내용이 남는 것
  //   ② 화면 녹화·외부 미러링 중 내용이 보이는 것
  // 이고, 스크린샷 자체는 막지 못한다(사후 감지만 가능). 이 차이는 문서에 그대로
  // 적는다 — '두 플랫폼이 같은 수준으로 보호된다'고 말하면 거짓이 된다.

  @objc private func handleWillResignActive() {
    guard secureEnabled else { return }
    showOverlay()
  }

  @objc private func handleDidBecomeActive() {
    // 녹화 중이라면 활성 상태로 돌아와도 계속 가려야 한다.
    if secureEnabled && UIScreen.main.isCaptured { return }
    hideOverlay()
  }

  @objc private func handleCaptureChanged() {
    updateOverlayForCapture()
  }

  private func updateOverlayForCapture() {
    if secureEnabled && UIScreen.main.isCaptured {
      showOverlay()
    } else if UIApplication.shared.applicationState == .active {
      hideOverlay()
    }
  }

  private func keyWindow() -> UIWindow? {
    return UIApplication.shared.connectedScenes
      .compactMap { $0 as? UIWindowScene }
      .flatMap { $0.windows }
      .first { $0.isKeyWindow }
  }

  private func showOverlay() {
    guard privacyOverlay == nil, let window = keyWindow() else { return }
    let blur = UIVisualEffectView(effect: UIBlurEffect(style: .systemMaterial))
    blur.frame = window.bounds
    blur.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    window.addSubview(blur)
    privacyOverlay = blur
  }

  private func hideOverlay() {
    privacyOverlay?.removeFromSuperview()
    privacyOverlay = nil
  }
}

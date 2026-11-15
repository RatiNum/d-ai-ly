import Cocoa
import CoreImage
import FlutterMacOS
import Vision

/// macOS 시연 모드의 네이티브 진입점.
///
/// Dart 쪽 계약은 iOS AppDelegate 와 같은 채널 이름을 쓴다 — 서비스 코드가
/// 플랫폼별로 갈라지지 않게 하기 위해서다(core/platform/platform_caps.dart).
///   · `daily/secure`     — 앱 잠금 켜짐 ↔ 창 캡처 방지(NSWindow.sharingType)
///   · `daily/vision_ocr` — 이미지 경로 → 인식 텍스트(recognize, 영수증) 또는
///     글자 상자 목록(recognizeBoxes, 시간표 격자)(Apple Vision).
///                          ML Kit 이 macOS 를 지원하지 않아 여기서 대체한다.
///   · `daily/window`     — 창 크기 조정. 시연 레이아웃(DEMO_STAGE)이 칸 4개 폭으로
///                          창을 맞출 때 쓴다.
///   · `daily/chat_capture` — 대화 읽기용 이미지 두 가지: 클립보드의 캡처(⌘⇧⌃4)를 PNG 로
///                          꺼내기(clipboardImage), 화면 영역을 잡아 찍기(captureRegion).
///
/// 알림 대리자(UNUserNotificationCenter.delegate)는 여기서 정하지 않는다. macOS 의
/// flutter_local_notifications 는 등록될 때 스스로 대리자가 되고(앱이 앞에 있을 때
/// 배너·소리 표시), firebase_messaging 은 그 대리자를 감싸 넘겨준다. 여기서 바꾸면
/// 포그라운드 알림이 조용히 사라진다(iOS 는 반대로 AppDelegate 가 대리자여야 한다).
@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}

/// 앱 채널 등록 — MainFlutterWindow.awakeFromNib 에서 FlutterViewController 가
/// 만들어진 직후 부른다(플러그인 등록과 같은 시점, 같은 메신저).
enum DailyChannels {
  static func register(window: NSWindow, controller: FlutterViewController) {
    let messenger = controller.engine.binaryMessenger
    registerSecureChannel(window: window, messenger: messenger)
    registerVisionChannel(messenger: messenger)
    registerWindowChannel(window: window, messenger: messenger)
    registerChatCaptureChannel(messenger: messenger)
  }

  // MARK: - 대화 캡처
  //
  // 둘 다 앱 임시 폴더에 PNG 를 만들고 그 경로를 돌려준다(없으면 nil). Dart 가 글자를
  // 읽은 뒤 지운다. 이미지는 기기 밖으로 나가지 않는다.
  //   · clipboardImage — 클립보드에 이미지가 있으면(⌘⇧⌃4 캡처, 이미지 복사) PNG 로 쓴다.
  //   · captureRegion  — 시스템 screencapture 의 영역 선택(-i)으로 찍는다. Esc 로 취소하면
  //     파일이 없어 nil. 처음 한 번 '화면 기록' 권한을 묻고, 허락이 없으면 바탕화면만
  //     찍히거나 실패한다 — 그때는 NO_PERMISSION 을 돌려 Dart 가 설정 방법을 알린다.
  private static func tempPng(_ prefix: String) -> URL {
    let name = "\(prefix)_\(Int(Date().timeIntervalSince1970 * 1000)).png"
    return FileManager.default.temporaryDirectory.appendingPathComponent(name)
  }

  private static func registerChatCaptureChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "daily/chat_capture", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      switch call.method {
      case "clipboardImage":
        let board = NSPasteboard.general
        guard let image = NSImage(pasteboard: board),
              let tiff = image.tiffRepresentation,
              let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:])
        else {
          result(nil)
          return
        }
        let url = tempPng("chat_clip")
        do {
          try png.write(to: url)
          result(url.path)
        } catch {
          result(FlutterError(code: "WRITE_FAILED", message: error.localizedDescription, details: nil))
        }
      case "captureRegion":
        let url = tempPng("chat_capture")
        DispatchQueue.global(qos: .userInitiated).async {
          let task = Process()
          task.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
          // -i 영역·창 선택(스페이스로 창 선택), -x 소리 없음, -o 창 그림자 없음
          task.arguments = ["-i", "-x", "-o", url.path]
          do {
            try task.run()
            task.waitUntilExit()
          } catch {
            DispatchQueue.main.async {
              result(FlutterError(code: "NO_PERMISSION", message: error.localizedDescription, details: nil))
            }
            return
          }
          let exists = FileManager.default.fileExists(atPath: url.path)
          DispatchQueue.main.async { result(exists ? url.path : nil) }
        }
      default:
        result(FlutterMethodNotImplemented)
      }
    }
  }

  // MARK: - 창 크기
  //
  // MainFlutterWindow 는 폰 비율(430×900)로 시작한다. 시연 레이아웃은 네 칸을
  // 가로로 펼치므로 Dart 가 시작 직후 이 채널로 창을 넓힌다. 화면보다 크면
  // 화면에 맞춰 줄이고 가운데로 옮긴다 — 나머지는 Dart 쪽이 가로 스크롤로 감당.
  private static func registerWindowChannel(window: NSWindow, messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "daily/window", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "resize",
            let args = call.arguments as? [String: Any],
            let width = args["width"] as? Double,
            let height = args["height"] as? Double else {
        result(FlutterMethodNotImplemented)
        return
      }
      let visible = window.screen?.visibleFrame ?? NSScreen.main?.visibleFrame
      var size = NSSize(width: width, height: height)
      if let v = visible {
        size.width = min(size.width, v.width)
        size.height = min(size.height, v.height)
      }
      window.setContentSize(size)
      window.center()
      result(nil)
    }
  }

  // MARK: - 화면 보호
  //
  // macOS 에는 Android FLAG_SECURE 와 가장 가까운 것으로 `NSWindow.sharingType`
  // 이 있다 — `.none` 이면 화면 공유·녹화·스크린샷 API(ScreenCaptureKit·CGWindow)
  // 에서 이 창의 내용이 비워진다. iOS 보다 넓고 Android 와 거의 같은 범위지만,
  // 외부 카메라로 화면을 찍는 것은 어느 플랫폼도 못 막는다.
  private static func registerSecureChannel(window: NSWindow, messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "daily/secure", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "setSecure" else {
        result(FlutterMethodNotImplemented)
        return
      }
      let enabled = (call.arguments as? Bool) ?? false
      window.sharingType = enabled ? .none : .readOnly
      result(nil)
    }
  }

  // MARK: - 영수증 OCR (Apple Vision)
  //
  // 인식 언어는 ko-KR 우선, en-US 보조(영수증의 영문 상호·품목). 정확도 우선
  // 모드 + 언어 보정 켜짐 — 실시간이 아니라 한 장짜리 처리라 속도보다 정확도다.
  // 결과는 ML Kit 과 같은 형태(줄바꿈으로 이어진 텍스트)로 돌려 /ocr/parse 가
  // 플랫폼을 구분하지 않게 한다.
  private static func desaturated(_ image: CGImage) -> CGImage? {
    let ci = CIImage(cgImage: image).applyingFilter(
      "CIColorControls", parameters: [kCIInputSaturationKey: 0])
    return CIContext().createCGImage(ci, from: ci.extent)
  }

  private static func registerVisionChannel(messenger: FlutterBinaryMessenger) {
    let channel = FlutterMethodChannel(name: "daily/vision_ocr", binaryMessenger: messenger)
    channel.setMethodCallHandler { call, result in
      guard call.method == "recognize" || call.method == "recognizeBoxes",
            let path = call.arguments as? String
      else {
        result(FlutterMethodNotImplemented)
        return
      }
      let wantsBoxes = call.method == "recognizeBoxes"
      guard let image = NSImage(contentsOfFile: path),
            let original = image.cgImage(forProposedRect: nil, context: nil, hints: nil)
      else {
        result(FlutterError(code: "IMAGE_LOAD_FAILED", message: "이미지를 열 수 없어요", details: path))
        return
      }
      // 시간표는 흑백으로 바꿔 읽는다. 앱 캡처형 시간표의 요일 머리글·시간 눈금은
      // 연한 색 글자라 컬러 그대로면 Vision 이 '수·목·금'과 눈금 숫자 대부분을
      // 놓치고, 색칠 칸 사이 글자를 한 줄로 합친다(fixture 실측). 채도만 빼면 셋 다
      // 잡힌다. 영수증(recognize)은 그대로 둔다.
      let cgImage = wantsBoxes ? (desaturated(original) ?? original) : original
      let request = VNRecognizeTextRequest { request, error in
        if let error = error {
          DispatchQueue.main.async {
            result(FlutterError(code: "OCR_FAILED", message: error.localizedDescription, details: nil))
          }
          return
        }
        let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
        // Vision 은 관측을 좌표순으로 보장하지 않는다 — 위→아래, 같은 줄이면
        // 왼쪽→오른쪽으로 정렬해 영수증의 줄 순서를 복원한다(원점은 좌하단).
        let sorted = observations.sorted { a, b in
          let dy = a.boundingBox.midY - b.boundingBox.midY
          if abs(dy) > 0.01 { return dy > 0 }
          return a.boundingBox.minX < b.boundingBox.minX
        }
        if wantsBoxes {
          // 시간표 격자 해석용: 0~1 정규화 좌표를 왼쪽 위 원점으로 바꿔 돌려준다
          // (Vision 은 좌하단 원점). Dart 쪽 OcrBox.fromMap 과 키를 맞춘다.
          let boxes: [[String: Any]] = sorted.compactMap { obs in
            guard let text = obs.topCandidates(1).first?.string else { return nil }
            let r = obs.boundingBox
            return ["text": text, "x": r.minX, "y": 1 - r.maxY, "w": r.width, "h": r.height]
          }
          DispatchQueue.main.async { result(boxes) }
          return
        }
        let lines = sorted.compactMap { $0.topCandidates(1).first?.string }
        DispatchQueue.main.async { result(lines.joined(separator: "\n")) }
      }
      request.recognitionLevel = .accurate
      request.usesLanguageCorrection = true
      // 한국어 인식은 macOS 13(Vision revision 3)부터 — 낮은 OS 는 지원 언어에
      // 없어 설정이 실패하므로 조용히 기본(라틴)으로 둔다. 배포 타깃이 13 이라
      // 실제로는 항상 켜진다.
      request.recognitionLanguages = ["ko-KR", "en-US"]
      let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
      DispatchQueue.global(qos: .userInitiated).async {
        do {
          try handler.perform([request])
        } catch {
          DispatchQueue.main.async {
            result(FlutterError(code: "OCR_FAILED", message: error.localizedDescription, details: nil))
          }
        }
      }
    }
  }
}

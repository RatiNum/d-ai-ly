import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    // 시연 모드 — 앱 UI 는 세로 폰 화면 기준으로 설계돼 있다. 데스크톱 기본 창
    // (가로형)에 그대로 띄우면 하단 입력바·탭이 늘어져 보이므로 폰 비율의 창을
    // 기본으로 잡고, 사용자가 늘릴 수 있게 최소 크기만 제한한다.
    self.setContentSize(NSSize(width: 430, height: 900))
    self.minSize = NSSize(width: 360, height: 640)
    self.center()
    self.title = "D-AI-LY"

    RegisterGeneratedPlugins(registry: flutterViewController)
    DailyChannels.register(window: self, controller: flutterViewController)

    super.awakeFromNib()
  }
}

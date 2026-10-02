#ifndef RUNNER_DAILY_CHANNELS_H_
#define RUNNER_DAILY_CHANNELS_H_

#include <flutter/binary_messenger.h>
#include <flutter/encodable_value.h>
#include <flutter/method_channel.h>
#include <flutter/method_result.h>
#include <windows.h>

#include <map>
#include <memory>
#include <mutex>
#include <string>

// 앱 채널(macOS AppDelegate.swift 와 같은 이름·계약). 8주차 Windows 대체 구현.
//   daily/vision_ocr — recognize(path) → 줄바꿈 텍스트, recognizeBoxes(path) →
//                      [{text, x, y, w, h}] (0~1 정규화, 왼쪽 위 원점)
//                      엔진은 Windows.Media.Ocr(한국어 언어팩 필요).
//   daily/secure     — setSecure(bool) → 창 캡처 방지(WDA_EXCLUDEFROMCAPTURE)
//   daily/window     — resize({width, height}) → 논리 픽셀 크기로 창 조정·가운데
class DailyChannels {
 public:
  // OCR 이 끝나면 작업 스레드가 이 메시지를 창에 보낸다(wparam = 요청 번호).
  // 결과 전달은 플랫폼 스레드에서만 해야 해서 창 메시지로 넘겨 받는다.
  static constexpr UINT kOcrDoneMessage = WM_APP + 0x31;

  DailyChannels(flutter::BinaryMessenger* messenger, HWND window);
  ~DailyChannels();

  // FlutterWindow::MessageHandler 가 kOcrDoneMessage 를 받으면 부른다.
  void CompleteOcr(WPARAM request_id);

 private:
  struct Pending {
    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result;
    bool done = false;
    bool ok = false;
    std::string error_code;
    std::string error_message;
    flutter::EncodableValue value;
  };

  void HandleOcr(const flutter::MethodCall<flutter::EncodableValue>& call,
                 std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void HandleSecure(const flutter::MethodCall<flutter::EncodableValue>& call,
                    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);
  void HandleWindow(const flutter::MethodCall<flutter::EncodableValue>& call,
                    std::unique_ptr<flutter::MethodResult<flutter::EncodableValue>> result);

  HWND window_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> ocr_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> secure_channel_;
  std::unique_ptr<flutter::MethodChannel<flutter::EncodableValue>> window_channel_;

  std::mutex mutex_;
  std::map<WPARAM, Pending> pending_;
  WPARAM next_id_ = 1;
};

#endif  // RUNNER_DAILY_CHANNELS_H_

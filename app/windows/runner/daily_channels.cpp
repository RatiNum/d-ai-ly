#include "daily_channels.h"

#include <flutter/standard_method_codec.h>

#include <algorithm>
#include <thread>
#include <vector>

// C++/WinRT 헤더는 경고 수준 3 으로 읽는다(러너는 /W4 /WX).
#pragma warning(push, 3)
#include <winrt/Windows.Foundation.h>
#include <winrt/Windows.Foundation.Collections.h>
#include <winrt/Windows.Globalization.h>
#include <winrt/Windows.Graphics.Imaging.h>
#include <winrt/Windows.Media.Ocr.h>
#include <winrt/Windows.Storage.Streams.h>
#include <winrt/Windows.Storage.h>
#pragma warning(pop)

#ifndef WDA_EXCLUDEFROMCAPTURE
#define WDA_EXCLUDEFROMCAPTURE 0x00000011
#endif

namespace {

using flutter::EncodableList;
using flutter::EncodableMap;
using flutter::EncodableValue;

namespace imaging = winrt::Windows::Graphics::Imaging;
namespace ocr = winrt::Windows::Media::Ocr;
namespace storage = winrt::Windows::Storage;

std::wstring Utf16FromUtf8(const std::string& utf8) {
  if (utf8.empty()) return std::wstring();
  int length = ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(),
                                     static_cast<int>(utf8.size()), nullptr, 0);
  std::wstring out(static_cast<size_t>(length), L'\0');
  ::MultiByteToWideChar(CP_UTF8, 0, utf8.data(), static_cast<int>(utf8.size()),
                        out.data(), length);
  return out;
}

struct Line {
  std::string text;
  double x, y, w, h;  // 0~1 정규화
};

struct OcrOutcome {
  bool ok = false;
  std::string error_code;
  std::string error_message;
  std::vector<Line> lines;
};

// 이미지 경로 → 줄 목록. 작업 스레드(MTA)에서 돈다 — .get() 으로 기다려도 된다.
OcrOutcome RunOcr(const std::wstring& path, bool grayscale) {
  OcrOutcome out;
  try {
    storage::StorageFile file =
        storage::StorageFile::GetFileFromPathAsync(path).get();
    auto stream = file.OpenAsync(storage::FileAccessMode::Read).get();
    imaging::BitmapDecoder decoder =
        imaging::BitmapDecoder::CreateAsync(stream).get();

    // 엔진 한도보다 큰 사진은 비율을 지켜 줄인다(좌표는 정규화라 영향 없음).
    const uint32_t max_dim = ocr::OcrEngine::MaxImageDimension();
    const uint32_t width = decoder.OrientedPixelWidth();
    const uint32_t height = decoder.OrientedPixelHeight();
    imaging::BitmapTransform transform;
    if (width > max_dim || height > max_dim) {
      const double scale =
          static_cast<double>(max_dim) / static_cast<double>((std::max)(width, height));
      transform.ScaledWidth(static_cast<uint32_t>(width * scale));
      transform.ScaledHeight(static_cast<uint32_t>(height * scale));
    }
    imaging::SoftwareBitmap bitmap =
        decoder
            .GetSoftwareBitmapAsync(imaging::BitmapPixelFormat::Bgra8,
                                    imaging::BitmapAlphaMode::Premultiplied,
                                    transform,
                                    imaging::ExifOrientationMode::RespectExifOrientation,
                                    imaging::ColorManagementMode::DoNotColorManage)
            .get();
    // 시간표는 흑백으로 읽는다 — 연한 색 머리글·눈금을 놓치지 않게(macOS 와 같은 이유).
    if (grayscale) {
      bitmap = imaging::SoftwareBitmap::Convert(
          imaging::SoftwareBitmap::Convert(bitmap, imaging::BitmapPixelFormat::Gray8),
          imaging::BitmapPixelFormat::Bgra8, imaging::BitmapAlphaMode::Premultiplied);
    }

    winrt::Windows::Globalization::Language korean(L"ko");
    ocr::OcrEngine engine = nullptr;
    if (ocr::OcrEngine::IsLanguageSupported(korean)) {
      engine = ocr::OcrEngine::TryCreateFromLanguage(korean);
    }
    if (!engine) {
      out.error_code = "OCR_LANGUAGE_MISSING";
      out.error_message =
          "한국어 OCR 언어 팩이 없어요. 설정 > 시간 및 언어 > 언어 및 지역에서 한국어를 추가해 주세요.";
      return out;
    }

    ocr::OcrResult result = engine.RecognizeAsync(bitmap).get();
    const double bw = static_cast<double>(bitmap.PixelWidth());
    const double bh = static_cast<double>(bitmap.PixelHeight());
    for (const auto& line : result.Lines()) {
      double left = 1e9, top = 1e9, right = -1e9, bottom = -1e9;
      for (const auto& word : line.Words()) {
        const auto r = word.BoundingRect();
        left = (std::min)(left, static_cast<double>(r.X));
        top = (std::min)(top, static_cast<double>(r.Y));
        right = (std::max)(right, static_cast<double>(r.X + r.Width));
        bottom = (std::max)(bottom, static_cast<double>(r.Y + r.Height));
      }
      if (right < left) continue;
      out.lines.push_back({winrt::to_string(line.Text()), left / bw, top / bh,
                           (right - left) / bw, (bottom - top) / bh});
    }
    // 위→아래, 같은 줄이면 왼쪽→오른쪽(macOS Vision 경로와 같은 정렬).
    std::stable_sort(out.lines.begin(), out.lines.end(),
                     [](const Line& a, const Line& b) {
                       const double dy = (a.y + a.h / 2) - (b.y + b.h / 2);
                       if (dy > 0.01 || dy < -0.01) return dy < 0;
                       return a.x < b.x;
                     });
    out.ok = true;
  } catch (const winrt::hresult_error& e) {
    out.error_code = "OCR_FAILED";
    out.error_message = winrt::to_string(e.message());
  } catch (...) {
    out.error_code = "OCR_FAILED";
    out.error_message = "unknown error";
  }
  return out;
}

}  // namespace

DailyChannels::DailyChannels(flutter::BinaryMessenger* messenger, HWND window)
    : window_(window) {
  const auto& codec = flutter::StandardMethodCodec::GetInstance();
  ocr_channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "daily/vision_ocr", &codec);
  ocr_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleOcr(call, std::move(result));
  });
  secure_channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "daily/secure", &codec);
  secure_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleSecure(call, std::move(result));
  });
  window_channel_ = std::make_unique<flutter::MethodChannel<EncodableValue>>(
      messenger, "daily/window", &codec);
  window_channel_->SetMethodCallHandler([this](const auto& call, auto result) {
    HandleWindow(call, std::move(result));
  });
}

DailyChannels::~DailyChannels() {
  ocr_channel_->SetMethodCallHandler(nullptr);
  secure_channel_->SetMethodCallHandler(nullptr);
  window_channel_->SetMethodCallHandler(nullptr);
}

void DailyChannels::HandleOcr(
    const flutter::MethodCall<EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
  const std::string& method = call.method_name();
  const auto* path = std::get_if<std::string>(call.arguments());
  if ((method != "recognize" && method != "recognizeBoxes") || path == nullptr) {
    result->NotImplemented();
    return;
  }
  const bool boxes = method == "recognizeBoxes";
  WPARAM id;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    id = next_id_++;
    pending_[id].result = std::move(result);
  }
  std::wstring wide = Utf16FromUtf8(*path);
  HWND window = window_;
  // 인식은 수백 ms~수 초 — 플랫폼 스레드를 막지 않게 작업 스레드에서.
  std::thread([this, id, wide, boxes, window]() {
    winrt::init_apartment(winrt::apartment_type::multi_threaded);
    OcrOutcome outcome = RunOcr(wide, boxes);
    winrt::uninit_apartment();
    {
      std::lock_guard<std::mutex> lock(mutex_);
      auto it = pending_.find(id);
      if (it == pending_.end()) return;
      Pending& p = it->second;
      p.done = true;
      p.ok = outcome.ok;
      p.error_code = outcome.error_code;
      p.error_message = outcome.error_message;
      if (outcome.ok && boxes) {
        EncodableList list;
        for (const auto& line : outcome.lines) {
          list.push_back(EncodableValue(EncodableMap{
              {EncodableValue("text"), EncodableValue(line.text)},
              {EncodableValue("x"), EncodableValue(line.x)},
              {EncodableValue("y"), EncodableValue(line.y)},
              {EncodableValue("w"), EncodableValue(line.w)},
              {EncodableValue("h"), EncodableValue(line.h)},
          }));
        }
        p.value = EncodableValue(list);
      } else if (outcome.ok) {
        std::string text;
        for (size_t i = 0; i < outcome.lines.size(); ++i) {
          if (i > 0) text += "\n";
          text += outcome.lines[i].text;
        }
        p.value = EncodableValue(text);
      }
    }
    ::PostMessage(window, kOcrDoneMessage, id, 0);
  }).detach();
}

void DailyChannels::CompleteOcr(WPARAM request_id) {
  Pending p;
  {
    std::lock_guard<std::mutex> lock(mutex_);
    auto it = pending_.find(request_id);
    if (it == pending_.end() || !it->second.done) return;
    p = std::move(it->second);
    pending_.erase(it);
  }
  if (p.ok) {
    p.result->Success(p.value);
  } else {
    p.result->Error(p.error_code, p.error_message);
  }
}

void DailyChannels::HandleSecure(
    const flutter::MethodCall<EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
  if (call.method_name() != "setSecure") {
    result->NotImplemented();
    return;
  }
  const auto* enabled = std::get_if<bool>(call.arguments());
  const bool on = enabled != nullptr && *enabled;
  // Windows 10 2004 미만은 WDA_EXCLUDEFROMCAPTURE 를 모른다 — 실패해도 잠금과 무관.
  ::SetWindowDisplayAffinity(window_, on ? WDA_EXCLUDEFROMCAPTURE : WDA_NONE);
  result->Success();
}

void DailyChannels::HandleWindow(
    const flutter::MethodCall<EncodableValue>& call,
    std::unique_ptr<flutter::MethodResult<EncodableValue>> result) {
  const auto* args = std::get_if<EncodableMap>(call.arguments());
  if (call.method_name() != "resize" || args == nullptr) {
    result->NotImplemented();
    return;
  }
  auto number = [args](const char* key) -> double {
    auto it = args->find(EncodableValue(key));
    if (it == args->end()) return 0;
    if (const auto* d = std::get_if<double>(&it->second)) return *d;
    if (const auto* i = std::get_if<int32_t>(&it->second)) return *i;
    return 0;
  };
  const double scale = ::GetDpiForWindow(window_) / 96.0;
  int width = static_cast<int>(number("width") * scale);
  int height = static_cast<int>(number("height") * scale);
  MONITORINFO info{sizeof(MONITORINFO)};
  if (::GetMonitorInfo(::MonitorFromWindow(window_, MONITOR_DEFAULTTONEAREST), &info)) {
    const RECT& work = info.rcWork;
    width = (std::min)(width, static_cast<int>(work.right - work.left));
    height = (std::min)(height, static_cast<int>(work.bottom - work.top));
    const int x = work.left + (work.right - work.left - width) / 2;
    const int y = work.top + (work.bottom - work.top - height) / 2;
    ::SetWindowPos(window_, nullptr, x, y, width, height,
                   SWP_NOZORDER | SWP_NOACTIVATE);
  }
  result->Success();
}

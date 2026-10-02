# Windows 시연 모드 — 노트북 데모 절차

8주차 Windows 대체 구현(OCR·알림·잠금)을 붙인 뒤의 실행·확인 절차다. 코드와 CI 컴파일
범위까지는 끝났고, 아래 "실기 확인" 표는 x64 Windows 노트북에서 채운다.

## 준비물

| 항목 | 요구 | 이유 |
|------|------|------|
| PC | Windows 10 2004 이상(권장 Windows 11), x64 | 캡처 방지 API(WDA_EXCLUDEFROMCAPTURE)가 2004 부터 |
| Visual Studio | 2022, "C++를 사용한 데스크톱 개발" 워크로드 | 러너 C++·C++/WinRT 컴파일 |
| Flutter | stable(3.44 이상) | 저장소 SDK 제약 |
| 한국어 언어팩 | 설정 > 시간 및 언어 > 언어 및 지역 > 한국어 추가(광학 문자 인식 포함) | Windows.Media.Ocr 한국어 인식. 없으면 OCR 이 "한국어 OCR 언어팩이 없습니다" 오류를 낸다 |
| Windows Hello | PIN 이나 지문·얼굴 | 앱 잠금 |

## 빌드·실행

```powershell
cd app
flutter pub get
flutter run -d windows --dart-define=API_KEY=<백엔드 x-api-key>
```

`API_KEY` 는 macOS 와 같다(Railway `BACKEND_API_KEY`). 첫 빌드는 firebase_core 가 Firebase
C++ SDK 를 내려받아 오래 걸린다. 시연 레이아웃은 macOS 와 같이
`--dart-define=DEMO_STAGE=true` — 창 크기 채널(`daily/window`)이 Windows 에도 있어 시작 시
창이 4칸 폭으로 넓혀진다.

## 무엇이 어떻게 대체되었나

| 기능 | Windows 구현 | 위치 |
|------|--------------|------|
| 영수증·일정 사진 OCR | Windows.Media.Ocr(한국어). macOS 와 같은 채널 `daily/vision_ocr`, 같은 계약(경로 → 텍스트 / 0~1 정규화 상자). 시간표는 흑백으로 바꿔 읽는다. 이미지는 기기 밖으로 나가지 않는다 | `windows/runner/daily_channels.cpp` |
| 입력 | 카메라 대신 파일 선택 대화상자 | image_picker_windows |
| 로컬 알림 | 토스트 알림(flutter_local_notifications 19 의 windows 구현). 알람 예약·넛지 | `notification_service.dart` |
| 앱 잠금 | Windows Hello(local_auth_windows) | `app_lock_service.dart` |
| 캡처 방지 | 잠금이 켜지면 `SetWindowDisplayAffinity(WDA_EXCLUDEFROMCAPTURE)` | `daily_channels.cpp` |
| 백그라운드 작업 | 앱 실행 중 타이머(macOS 와 같음) | `background_worker.dart` |
| 온디바이스 모델 | 꺼 둠. x64 실측 뒤 판정 | `platform_caps.dart` |

## 실기 확인(담당자, x64 노트북)

| # | 확인 | 기대 | 결과 |
|---|------|------|------|
| 1 | 앱 실행, 4탭 이동, 입력바 "내일 3시 회의" | 캘린더에 일정 | |
| 2 | 가계부 > 스캔 > 영수증 jpg | 지출 등록(텍스트만 서버로) | |
| 3 | 캘린더 > 사진 → 일정 > 시간표 캡처 png | 매주 반복 수업 미리보기 | |
| 4 | "1분 뒤 알람" 입력 후 기다림 | 토스트 알림 | |
| 5 | 설정 > 앱 잠금 켜기 | Windows Hello 창, 이후 캡처 도구에서 창이 검게 | |
| 6 | 설정 > 오프라인 AI 모델 다운로드 후 비행기 모드 입력 | 모델 판정 확정용(지금은 규칙 파서로 동작) | |
| 7 | `--dart-define=DEMO_STAGE=true` | 창이 4칸 폭으로 넓어짐 | |

결과에 따라 `platform_caps.dart` 의 `onDeviceModel` 판정(6번)을 정하고, 1~5 중 실패한 것은
증상과 함께 기록해 주면 고친다.

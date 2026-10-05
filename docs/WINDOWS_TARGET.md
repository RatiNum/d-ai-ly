# Windows 빌드 타깃 점검 (2026-09-20)

상태(2026-10-03): 지원 중단. D-AI-LY 제품은 Android·iOS 전용으로 정했고, macOS 는 시연·개발
도구로만 남긴다(DECISIONS_W6_10.md 12번). Windows 코드(러너 C++, `PlatformCaps` 판정, 알림
Windows 설정, windows_config_test)는 지우지 않고 그대로 둔다. 로컬 빌드는 통과했지만 실기
확인은 1항목에서 멈췄으므로 "빌드는 되나 동작은 확인하지 않음"으로 본다. CI windows 잡은 뺐다.

제안서 8주차 항목(데스크톱 빌드 Windows)에 앞서, 지금 코드가 Windows 에서 무엇이
되고 무엇을 대체 구현해야 하는지 `PlatformCaps` 와 플러그인 지원 표 기준으로 적는다.
실기기 범위를 뺀 뒤 Windows 는 macOS 와 함께 시연·검증 빌드의 절반이다.

## 현재 판정 (`platform_caps.dart` `forOs('windows')`)

| 기능 | 판정 | 근거 | 대체·활성화 |
|------|------|------|-------------|
| 온디바이스 모델 | ✗ (꺼짐) | `onDeviceModel = mobile \|\| macos` | flutter_gemma 1.5.2 가 windows 플랫폼을 선언하고 LiteRT-LM 네이티브에 `windows_x86_64` 타르볼이 있다. x64 에서 켤 수 있는 후보 — 실측 후 판정을 `desktop` 으로 넓힌다. ARM Windows 는 없음 |
| 영수증 OCR | ✗ | ML Kit 는 모바일 전용, Vision 은 Apple | 방법 채널로 **Windows.Media.Ocr**(WinRT, 한국어 언어팩 필요)을 runner C++ 에 붙인다. 이미지 미전송 원칙을 지키는 유일한 선택지. 서버 OCR 은 원칙 위반이라 제외 |
| OCR 입력 | 파일 선택 | `ocrUsesCamera = mobile` | image_picker_windows 가 file_selector 로 위임 — 그대로 |
| 앱 잠금 | ✗ | `appLock = mobile \|\| macos` | local_auth_windows 가 이미 링크된다(Windows Hello). 판정을 넓히고 실측. 캡처 방지는 `SetWindowDisplayAffinity(WDA_EXCLUDEFROMCAPTURE)` 를 win32_window 에 추가 |
| Apple 로그인 | ✗ | iOS·macOS 만 | 해당 없음 |
| Google 로그인 | 미확인 | google_sign_in 에 windows 구현이 없다 | firebase_auth 의 Windows 플러그인은 링크되지만 Google 공급자 팝업 흐름은 확인 필요. 데스크톱 시연은 로그인 없이 진행 가능(로컬 우선 설계) |
| 백그라운드 작업 | 앱 내 타이머 | `inAppScheduler = desktop` | macOS 와 같은 `DesktopScheduler`(20초 뒤 첫 실행, 6시간 주기). 추가 작업 없음 |
| 로컬 알림 | ✗ (no-op) | flutter_local_notifications 17.x 에 Windows 구현이 없다 → `NotificationService` 가 조용히 비활성 | 19.x 부터 `flutter_local_notifications_windows`(토스트) 지원. 업그레이드 + 초기화 설정 추가가 가장 작은 길. 알람·넛지가 안 보이면 ④ 폴백 시연이 스낵바로만 끝난다 |
| 푸시(FCM) | ✗ | Windows 미지원 | 로컬 알림으로 대체(macOS 와 동일) |
| 홈 위젯 | ✗ | Android 전용 | 해당 없음 |
| SQLite | FFI | `ffiSqlite = desktop` | 이미 `main.dart` 에서 분기. 추가 작업 없음 |
| 백업 제외 속성 | ✗ | iOS 전용 | 해당 없음 |

## 링크되는 Windows 플러그인 (`windows/flutter/generated_plugins.cmake`)

connectivity_plus · file_selector_windows · firebase_auth · firebase_core · flutter_gemma ·
local_auth_windows · share_plus · url_launcher_windows, FFI: jni. 이 목록에 없는 플러그인
(ML Kit, 로컬 알림, workmanager, home_widget, firebase_messaging, google_sign_in,
sign_in_with_apple)은 Windows 에서 Dart 쪽 호출이 `MissingPluginException` 이 되므로
호출부가 전부 `PlatformCaps` 뒤에 있어야 한다 — architecture_test 가 `Platform.isX`
직접 사용을 막고 있어 새 분기는 platform_caps 한 곳에만 생긴다.

## 대체 구현이 필요한 항목 (우선순위)

1. 로컬 알림 — 플러그인 업그레이드로 해결 가능. 알람·넛지 시연에 직결.
2. OCR — WinRT OCR 방법 채널. macOS Vision 채널과 같은 계약(`recognize(path) → text`).
3. 온디바이스 모델 — 판정만 넓히면 켜질 가능성이 높다. x64 Windows 노트북에서 모델
   초기화·추론 실측이 필요하다(GPU 는 WebGPU 가속기, 없으면 CPU).
4. 앱 잠금 — Windows Hello 판정 넓히기 + 캡처 방지 API.
5. Google 로그인 — 확인 후 안 되면 데스크톱은 로그인 없이(동기화 동의 기본 off 라 기능
   손실 없음).

## 빌드 확인

CI 에 `windows` 잡을 soft-fail 로 추가했다(`continue-on-error`). 컴파일이 통과하는지를
먼저 보고, 초록이면 hard-fail 로 바꾼다.

첫 실행(09-20) 결과: configure 단계에서 실패. firebase_core 가 내려받는 Firebase C++
SDK 의 CMakeLists 가 `cmake_minimum_required` 를 3.5 미만으로 선언하고, windows-latest
의 CMake 4 가 그 호환성을 제거해 거부한다. `windows/CMakeLists.txt` 에
`CMAKE_POLICY_VERSION_MINIMUM 3.5` 를 두어 하위 디렉터리로 상속시켰다.

두 번째 실행: configure 통과, 컴파일에서 실패. local_auth_windows 1.0.11 이 `/await`
옵션으로 `<experimental/coroutine>` 을 쓰는데 러너의 MSVC STL(VS 2026 계열)이 그 헤더를
정적 단언 오류로 막는다. 플러그인 타깃에만
`_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS` 를 주어 넘긴다. 근본 해결은
local_auth 3.x(local_auth_windows 2.x)로의 업그레이드 — 앱 잠금 API 변경 여부를 보고
8주차에 함께 처리한다.

세 번째 실행: 통과. `flutter build windows --debug` 가 windows-latest 에서 약 4분에 끝났다
(configure 경고만 남음). 확인된 것은 컴파일뿐이다 — 실행·기능(온디바이스 모델 초기화,
Windows Hello, 파일 선택 OCR 없음, 알림 no-op)은 x64 Windows 노트북에서 실측해야 한다.
잡을 hard-fail 로 올릴지는 담당자 결정으로 남긴다(올리면 Windows 컴파일을 깨는 변경이
CI 에서 바로 막힌다). 로컬에서는:

```powershell
cd app
flutter build windows --debug
```

Visual Studio 2022 "C++ 데스크톱 개발" 워크로드가 필요하다. firebase_core 가 첫 빌드에서
Firebase C++ SDK 를 내려받으므로 첫 빌드가 길다.

## 8주차 완료 기준 (제안서 6.3 대응)

- Windows 에서 4탭·입력바·캘린더·가계부·목표가 macOS 시연 빌드와 같은 동작
- 위 우선순위 1~2 구현, 3~4 는 실측 결과에 따라 판정 확정
- `platform_caps.dart` 표와 `macos_config_test` 에 준하는 `windows_config_test` 추가
- DEMO_MACOS.md 와 같은 형식의 DEMO_WINDOWS.md

## 8주차 구현 결과 (2026-10-02)

우선순위 1·2·4 를 코드로 붙였다. 실기 확인 절차는 DEMO_WINDOWS.md.

| 항목 | 한 일 |
|------|-------|
| 1 로컬 알림 | flutter_local_notifications 17 → 19.5(windows 토스트 구현 포함), timezone 0.10. iOS 쪽 제거된 매개변수 정리, Windows 초기화 설정(앱 이름·AUMID·GUID) |
| 2 OCR | 러너에 `daily_channels.cpp` — Windows.Media.Ocr 로 `daily/vision_ocr` 의 recognize·recognizeBoxes 를 macOS 와 같은 계약으로. 작업 스레드에서 인식하고 창 메시지로 플랫폼 스레드에 결과를 넘긴다. 한국어 언어팩이 없으면 OCR_LANGUAGE_MISSING |
| 3 온디바이스 모델 | 판정 그대로(꺼짐). 실측 필요 |
| 4 앱 잠금 | 판정을 Windows 로 넓힘(Windows Hello). 캡처 방지 `daily/secure` → WDA_EXCLUDEFROMCAPTURE. 창 크기 `daily/window` 도 같이 |
| 기타 | `PlatformCaps.nativeOcrChannel`·`windowChannel` 추가, 러너 `/utf-8`(한국어 Windows 에서 C4819 방지), `windows_config_test` 로 채널 이름·CMake·플러그인 링크 교차 검증 |

이 컨테이너에는 MSVC 가 없어 C++ 은 컴파일하지 못했다. CI `windows` 잡이 컴파일을 맡는데,
10-02 현재 저장소의 Actions 가 모든 잡을 시작 2~9초 만에 로그 없이 실패시키고 있다(계정·
결제 쪽 문제로 보임). 복구되면 첫 Windows 잡 결과를 여기에 적는다.

## 실기 확인 (2026-10-03)

x64 데스크톱에서 처음으로 컴파일했다. Windows 11 Education 26H2, 빌드 10.0.26300.9457,
CPU 13th Gen Intel Core i7-13700KF(16코어 24스레드), RAM 31.8GB. Visual Studio Community 2026
18.6.11822.322 의 C++ 데스크톱 워크로드와 Windows 10 SDK 10.0.26100.0, Flutter 3.44.9(Dart
3.12.2) 를 썼다. 한국어 OCR 언어팩(Language.OCR~~~ko-KR~0.0.1.0)은 Installed, 개발자 모드는
켜져 있었다.

빌드 오류는 한 건 나왔고 고쳤다. 러너와 알림 플러그인이 모두
`<experimental/coroutine>` 의 정적 단언(C2338, STL1011)에서 멈췄다. 프로젝트가 cxx_std_17 로
빌드하므로 C++/WinRT 의 코루틴이 그 헤더를 끌어오는데, MSVC 14.51 의 STL 은 경고가 아니라
오류로 막는다. 억제 매크로 `_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS` 가
`local_auth_windows_plugin` 한 타깃에만 걸려 있어서, 같은 오류가 나는 러너(daily_app)와
`flutter_local_notifications_windows` 까지 넓혔다(`windows/CMakeLists.txt`). 그 뒤
`flutter build windows --debug` 가 `build/windows/x64/runner/Debug/daily_app.exe` 를
만들었다. 남은 경고는 Firebase C++ SDK 가 번들한 libcurl·flatbuffers 에 PDB 가 없어서 나는
LNK4099 뿐이다. 앞서 적어 둔 CMake 4 의 `CMAKE_POLICY_VERSION_MINIMUM 3.5` 와 러너의
`/utf-8`·`windowsapp.lib` 는 예상대로 필요했고 추가 수정 없이 통했다.

실기 확인은 1번(4탭 이동, "내일 3시 회의" → 내일 15:00 일정)까지 통과했다. 백엔드는 Railway
배포본을 썼고 기동 로그에 `prewarm: /health ok` 가 찍혀 인증도 정상이었다. 2번에서 창을
360px 보다 좁게 줄이면 뷰 전환 버튼이 넘친다. 시간 격자가 아니라
`lib/shared/view_toggle.dart` 의 `SegmentedButton` 이고, 세그먼트 하나에 아이콘 18px 과 간격
8px 이 들어가는데 세그먼트 폭이 24.8px 로 눌려 오른쪽으로 1.2px 넘친다(이어서 하단 4.8px 넘침도
반복). 이 구간에 들어갈 수 있는 것 자체가 Windows 쪽 누락으로 보인다. macOS 는
`MainFlutterWindow.swift` 가 `minSize = NSSize(width: 360, height: 640)` 으로 하한을 걸지만
`windows/runner` 에는 `WM_GETMINMAXINFO` 처리가 없다. 레이아웃이 360x640 이상을 전제로 만들어져
있으므로 Windows 러너에도 같은 하한을 거는 것이 맞아 보이는데, 담당자 판단으로 이번에는 기록만
한다. 창 종횡비를 고정하는 방안도 논의했으나 시연 레이아웃(DEMO_STAGE)이 창을 4칸 폭으로 넓히는
가변 폭 전제와 어긋난다.

3번부터 12번은 하지 않았다. 확인 도중 D-AI-LY 를 모바일 전용으로 가기로 정해 Windows 실기 확인을
더 진행할 이유가 없어졌다. 따라서 영수증 OCR, 사진 → 일정, 토스트 알림, Windows Hello 와 캡처
방지, 시연 창 크기, 온디바이스 모델 판정 재료는 미확인으로 남는다. D-5 의 모델 재료도 모으지
않았고 `platform_caps.dart` 는 손대지 않았다. 기기 사양만 위에 적어 둔다.

같이 걸린 문제가 하나 더 있다. 이 머신에서 `flutter test` 가 전혀 돌지 않는다.
`flutter_tester.exe` 가 테스트 dill 을 받은 직후 0xC0000409(STATUS_STACK_BUFFER_OVERRUN) 로
죽어 모든 파일이 "Connection closed before test suite loaded" 로 끝난다. 저장소 문제가 아니라
새로 만든 빈 `flutter create` 프로젝트도 같다. `build/test_cache` 삭제와
`flutter precache --force` 로는 낫지 않았다. 그래서 커밋 전 조건 가운데 `flutter analyze`(문제 0)
는 충족했지만 `flutter test` 는 이 머신에서 충족시킬 수 없다. 대신
`test/windows_config_test.dart` 의 단정 31개(채널 이름·메서드·상자 키, 러너의 채널 생성과 OCR
완료 메시지, CMake 의 소스·windowsapp.lib·/utf-8, 알림·Hello 플러그인 링크와 알림 초기화 설정)를
같은 문자열 비교로 직접 확인해 전부 통과했다. 테스트 러너 복구는 범위 D 밖이라 그대로 남긴다.

10-03 클라우드 세션 후속. 뷰 전환 버튼 넘침은 Windows 러너가 아니라 버튼 쪽에서 고쳤다. 같은
SegmentedButton 이 320dp 보다 좁은 폰이나 큰 글자 설정에서도 같은 자리에 들어갈 수 있기 때문이다.
세그먼트 하나가 72px 보다 좁아지면 글자를 빼고 아이콘만 보이며, 글자는 툴팁과 스크린리더 라벨로
남는다(`view_toggle.dart`, `test/view_toggle_test.dart`: 120~400px 넘침 없음, 288px 에서 글자 표시).
위젯 테스트로 재 보니 고치기 전에는 토글 폭 210px 이하(좌우 여백 16px 을 더한 화면 폭 약 240px 이하)에서 넘쳤다. Windows
러너의 `WM_GETMINMAXINFO` 하한은 지원 중단으로 넣지 않는다.

10-05 추가. 위 `flutter_tester` 충돌은 저장소 루트 README 가 8월부터 적어 둔 증상과 같다. Windows 사용자명(홈
경로)에 한글이 있으면 `flutter test` 가 전부 "Connection closed before test suite loaded" 로 끝나고, ASCII
임시 경로를 주면(`TMP=C:/tmp/ftest TEMP=C:/tmp/ftest flutter test`) 돈다. 그 PC 에서 다시 확인하지는 않았다.
지원 중단이라 확인할 계획도 없다.


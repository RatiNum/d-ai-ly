# macOS 시연 모드 — 맥북 데모 절차

전시(11월) 진행 순서와 준비·정리는 [EXHIBIT_SCRIPT.md](EXHIBIT_SCRIPT.md) 에 있다. 이 문서는 빌드·실행과 맥에서 모바일과
다른 점의 기준으로 둔다.

4주차 데모(2026-09-29 주)를 맥북으로 시연하기 위한 **네이티브 macOS 빌드** 안내다.
iOS 시뮬레이터가 아니라 macOS 앱으로 띄운다 — 시뮬레이터에는 ML Kit(OCR)과 Metal
(온디바이스 모델)이 빠지므로 macOS 네이티브 빌드가 실기기에 가장 가깝다.

## 준비물

| 항목 | 요구 | 이유 |
|------|------|------|
| Mac | **Apple Silicon**(M1 이상), macOS 13 이상 | LiteRT-LM 네이티브가 arm64 전용 · Vision 한국어 OCR 이 macOS 13 부터 |
| Xcode | 15 이상 + Command Line Tools | 컴파일·서명(개인 계정의 "Sign to Run Locally"로 충분 — 유료 개발자 계정 불필요) |
| CocoaPods | `sudo gem install cocoapods` | `macos/Podfile`(LiteRT-LM 가속기 번들 단계) |
| Flutter | stable(3.44 이상) | 저장소 SDK 제약 |
| 네트워크 | 첫 빌드·모델 다운로드 시 | 네이티브 라이브러리(빌드 훅)·모델 289MB |

Intel Mac 은 온디바이스 모델이 돌지 않는다(빌드는 되나 모델 초기화 실패 → 규칙
파서 폴백). 그 외 기능은 동작한다.

## 빌드·실행

```bash
cd app
flutter pub get                       # LiteRT-LM macos_arm64 네이티브를 훅이 내려받는다
flutter run -d macos --dart-define=API_KEY=<백엔드 x-api-key>
```

`API_KEY` 는 Railway Variables 의 `BACKEND_API_KEY` 와 같은 값이어야 한다. Gemini 키가
아니다 — Gemini 키는 서버에만 있고 앱 명령줄에는 들어가지 않는다. 값이 다르면 `/parse`
가 401 을 돌려주고, 401 은 인증 오류라 온디바이스로 강등되지 않고 오류 스낵바로 보인다.

- 백엔드는 기본 Railway 배포 URL 을 본다. 로컬 백엔드로 시연하려면
  `--dart-define=API_BASE=http://localhost:8000` 을 추가한다.
- **시연 레이아웃**: `--dart-define=DEMO_STAGE=true` 를 더하면 앱 셸 네 개가 한 창에
  가로로 펼쳐진다. 칸마다 탭바와 입력바가 그대로 있고 홈·목표·캘린더·가계부로 시작하되
  어느 칸에서든 탭을 옮길 수 있다(어느 화면에서나 같은 기능이라는 것을 보인다). 같은
  상태를 공유하므로 한 칸에서 보낸 문장이 다른 칸에 즉시 나타나고, 결과 스낵바(시각
  정정 액션 포함)는 입력한 칸에만 뜨고 입력창을 가리지 않는다. 일정·목표 추가 시트,
  삭제 확인, 설정 화면도 그 칸 안에만 뜬다(칸마다 내비게이터). 창은 시작 시 1723×900
  으로 맞춰지고, 화면이 그보다 작으면 칸을 줄이거나 가로 스크롤한다. 프로젝터가
  1920×1080 이면 4칸이 그대로 들어간다.
- 첫 실행에 macOS 가 **알림 권한** 시트를 띄운다 — 허용해야 알람·넛지가 보인다.
- 창은 폰 비율(430×900)로 열린다. 늘려도 되지만 세로형이 시연에 낫다.
- 처음 `pod install` 이 오래 걸린다(Firebase). 두 번째부터는 빠르다.

빌드가 `[flutter_gemma] ERROR: macOS companion dylibs not found` 로 멈추면
`flutter clean && flutter pub get` 으로 네이티브 캐시(`~/Library/Caches/flutter_gemma/
native/macos_arm64`)를 다시 채운다.

## 시연 전 세팅 (한 번)

1. **오프라인 모델** — 설정 > 오프라인 AI 모델 > 다운로드(289MB, GitHub Release).
   완료 후 설정 화면에 "설치됨" 이 보이면 온디바이스 경로가 열린 것이다.
2. **로그인(선택)** — 설정 > 계정 > Google. macOS 는 iOS 와 같은 Firebase/OAuth
   설정(번들 ID `com.ratinum.daily`)을 쓴다. Apple 로그인은 Sign in with Apple
   자격이 서명에 들어가야 해 개인 팀 서명으로는 실패할 수 있다 — Google 로 시연한다.
3. **앱 잠금(선택)** — 설정 > 앱 잠금 켜기 → Touch ID 시트. 켜 두면 화면 공유·녹화에
   창 내용이 비워지므로(캡처 방지) **화면을 프로젝터로 미러링할 때는 꺼 둔다.**
4. **영수증 이미지** — 바탕화면에 영수증 사진(jpg/png) 2~3장을 미리 둔다.
   macOS 는 카메라 대신 파일 선택 대화상자가 열린다.

## 시연 순서 (기능 → 확인할 것)

| # | 조작 | 보이는 것 |
|---|------|-----------|
| 1 | 입력바에 "내일 오후 3시 치과 예약" | 캘린더에 일정 카드 + 결과 카드(온라인 `/parse`) |
| 2 | "점심 9천원 썼어" | 가계부 지출 행, 카테고리 자동 분류 |
| 3 | "12월까지 토익 800점 받기" → 분해 | 목표 탭 계획 초안(주차별 태스크) → 확인 → 생성 |
| 4 | Wi-Fi 끄기 → "모레 아침 8시 알람" | **온디바이스 FunctionGemma** 로 알람 등록, 스낵바 "오프라인으로 처리했어요." |
| 5 | 가계부 > 영수증 스캔 → 파일 선택 | Apple Vision OCR → `/ocr/parse` → 지출 여러 건 등록 |
| 6 | 설정 > 진단 로그 | 예외·크래시만 기록된다(처리 경로는 안 남는다). 시연 중 비어 있는 것을 보이는 화면 |
| 7 | 넛지 | 앱 내 스케줄러가 20초 뒤 첫 점검 → 이탈 목표가 있으면 로컬 알림 |
| 8 | 백업 > 내보내기 | 암호화 파일이 파일 대화상자로 저장됨 |
| 9 | ⌘⇧⌃4 로 카톡 창의 대화를 잡아 복사 → 입력바의 사진 버튼 → [복사한 캡처 붙여넣기] (또는 [사진·대화 파일 고르기], [화면에서 잡기], 대화 글을 입력바에 붙여 넣고 보내기) | Apple Vision 으로 말풍선 좌우를 읽어 `/chat/parse` → 미리보기에 합의된 약속·내 몫의 돈과 근거 메시지. [화면에서 잡기]는 처음에 화면 기록 권한을 묻는다 |

4번은 Wi-Fi 를 끄기 전에 모델 설치가 끝나 있어야 한다. 오프라인에서 모델이 없으면
규칙 파서로 떨어지는데 그것도 동작은 하지만 "온디바이스 LLM" 시연은 아니다.

## macOS 에서 다른 것 (정직 기록)

| 기능 | 모바일 | macOS |
|------|--------|-------|
| 영수증 OCR | ML Kit(카메라) | **Apple Vision**(파일 선택) — `macos/Runner/AppDelegate.swift` |
| 백그라운드 작업 | workmanager(OS 스케줄러) | **앱 내 타이머**(20초 뒤 첫 실행, 6시간 주기, 앱 실행 중만) |
| 푸시(FCM) | 동작 | **없음** — APNs 자격(유료 계정 서명) 필요. 넛지는 로컬 알림으로 대체 |
| 홈 위젯 | Android | 없음 |
| 캡처 방지 | FLAG_SECURE / 블러 | `NSWindow.sharingType = .none`(화면 공유·녹화에서 창이 비워짐) |
| 모델 백업 제외 | iOS 만 | 해당 없음(Time Machine 은 사용자 몫) |

기능 가용성 표의 단일 정의는 `app/lib/core/platform/platform_caps.dart` 이고,
설정 ↔ 코드 정합은 `app/test/macos_config_test.dart`, 컴파일은 CI `macos` 잡이 본다.

## 실기 확인 (2026-09-19, MacBook Air Apple Silicon)

빌드·실행 → 모델 다운로드("설치됨") · 자연어 입력 → 일정 생성 · 영수증 스캔 파일
선택 창 — 세 가지 모두 동작 확인. 실행 로그에 남는 아래 두 줄은 무해하다:

- `Failed to foreground app; open returned 1` — Flutter 도구가 창을 앞으로 못 가져온 것.
  앱은 떠 있으니 Dock 에서 클릭.
- `The operation couldn't be completed. (OSStatus error 13.)` — 샌드박스의 권한 거부
  코드(EACCES). 어느 플러그인인지 특정되지 않았고 위 세 기능에 영향이 없었다.

## 자주 막히는 곳

- **`"Runner" has entitlements that require signing with a development certificate`** —
  entitlements 에 `com.apple.developer.*` 항목이 들어가면 유료 개발자 팀 서명 없이는
  빌드가 거부된다(로컬 서명 "Sign to Run Locally" 는 `com.apple.security.*` 만 허용).
  09-19 에 iOS 용 메모리 자격 2종을 제거해 해결했다 — 같은 오류가 다시 나면 두
  entitlements 파일에 `com.apple.developer.` 가 있는지 먼저 본다(macos_config_test 가 막는다).

- **모델 초기화 실패(진단 로그에 dlopen)** — Podfile 의 `[flutter_gemma] Setup
  LiteRT-LM macOS` 단계가 돌지 않았다. `flutter clean` 후 재빌드.
- **Google 로그인 창이 안 뜸** — `macos/Runner/Info.plist` 의 `GIDClientID`·URL 스킴이
  iOS 와 같은지(macos_config_test), 번들 ID 가 `com.ratinum.daily` 인지 확인.
- **알림이 안 보임** — 시스템 설정 > 알림 > D-AI-LY 허용. 집중 모드도 끈다.
- **OCR 결과가 영문만** — macOS 12 이하다(한국어 인식은 13 부터).

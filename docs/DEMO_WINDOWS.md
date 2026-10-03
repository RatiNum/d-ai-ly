# Windows 시연 모드 — 노트북 데모 절차

상태(2026-10-03): 지원 중단(DECISIONS_W6_10.md 12번). 시연은 macOS(DEMO_MACOS.md)로 한다. 아래
표는 1번까지 확인하고 멈춘 기록으로 남긴다.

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

## 실기 확인(담당자, x64 PC)

| # | 조작 | 기대 | 결과 |
|---|------|------|------|
| 1 | 4탭 이동, 입력바 "내일 3시 회의" | 캘린더에 내일 15:00 회의 | 통과 |
| 2 | 캘린더 주 뷰·목록 뷰, 창을 좁혔다 넓히기 | 시간 격자가 깨지지 않고 맨 아래 23시 줄까지 보인다(고해상도 배율 125~150% 에서도) | 부분 확인. 창을 360px 보다 좁게 줄이면 뷰 전환 버튼(view_toggle.dart 의 SegmentedButton)이 오른쪽으로 1.2px 넘친다. 시간 격자 자체와 23시 줄, 125~150% 배율은 확인 전에 중단 |
| 3 | 가계부 > 스캔 > 바탕 화면의 영수증 jpg 셋 | 각각 지출 1건(GS25 5,600 · 스타벅스 18,700 · 온누리약국 12,600). 이미지는 서버로 가지 않는다 | 모바일 전용 전환 결정으로 보류 |
| 4 | 캘린더 > 사진 → 일정 > timetable_grid_sample.jpg | 매주 반복 일정 7건(월 10:00 소프트웨어공학, 월 18:00 AIML응용프로젝트1, 화·수·목 11:00 컴퓨터그래픽스와메타버스, 수 10:00 소프트웨어공학, 금 14:00 정보보안)과 시간 없는 협상의기술 안내 | 모바일 전용 전환 결정으로 보류 |
| 5 | 같은 메뉴 > poster_sample.png | 일정 4건 미리보기(10/15 14:00 개막식, 10/16 10:00 전시, 10/17 13:30 해커톤 결선, 10/20 종일 중간고사). 서버 해석 | 모바일 전용 전환 결정으로 보류 |
| 6 | 입력바 "3분 뒤에 알람 좀 부탁해" | 3분 뒤 토스트 '알람' | 모바일 전용 전환 결정으로 보류 |
| 7 | 입력바 "오늘 HH:MM 에 약 먹기 알람"(지금 + 5분) | 그 시각 토스트 '약 먹기'(날짜 있는 한 번짜리 알람) | 모바일 전용 전환 결정으로 보류 |
| 8 | 입력바 "HH:MM 에 회의 있는 거 까먹지 않게 해줘"(지금 + 37분) | 7분 뒤 토스트 "HH:MM 시작 · 30분 전 알림" | 모바일 전용 전환 결정으로 보류 |
| 9 | 설정 > 앱 잠금 켜기 → 캡처 도구로 앱 창 찍기 → 앱을 최소화하고 1분 넘게 뒤 복귀 | 켤 때 Windows Hello PIN 창. 잠금이 켜진 동안 캡처하면 앱 창이 검게 나온다. 1분 넘게 떠났다 돌아오면 다시 잠금 화면 | 모바일 전용 전환 결정으로 보류 |
| 10 | 앱 잠금 끄기 → 다시 캡처 | 창이 정상으로 찍힌다 | 모바일 전용 전환 결정으로 보류 |
| 11 | 앱을 끄고 `--dart-define=DEMO_STAGE=true` 를 더해 다시 실행 | 창이 4칸 폭으로 넓어지고 화면보다 크면 화면에 맞춰 가운데 | 모바일 전용 전환 결정으로 보류 |
| 12 | 온디바이스 모델(LOCAL_HANDOFF_W6_10.md 의 D-5) | 판정 재료 | 모바일 전용 전환 결정으로 보류 |

2026-10-03 에 1번까지 확인하고 중단했다. D-AI-LY 를 모바일 전용으로 가기로 정해 3번부터 12번은
보류했다. 빌드와 2번의 발견, 테스트 러너 문제는 WINDOWS_TARGET.md 의 '실기 확인(2026-10-03)'
단락에 적었다. `platform_caps.dart` 의 `onDeviceModel` 판정은 재료를 모으지 않아 그대로 두었다.

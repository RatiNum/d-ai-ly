# D-AI-LY Flutter 앱

LLM Function Calling 기반 일상·목표 관리 앱의 클라이언트. 4탭(홈·목표·캘린더·가계부) +
하단 자연어 입력바가 중심이고, 입력은 백엔드 `/parse`(온라인) 또는 온디바이스
FunctionGemma → 규칙 파서 체인(오프라인)으로 처리된다.

## 빌드·실행

```powershell
cd C:\D-AI-LY\app
flutter pub get
flutter analyze                    # No issues
flutter run                        # 연결된 기기/에뮬레이터
```

- **릴리스(서명)**: `android/key.properties` + `upload-keystore.jks` 필요(git 미포함 — 분실 주의).
  `flutter build apk --release --target-platform android-arm64 --split-per-abi`
- **x86_64 에뮬레이터에서 온디바이스 모델 검증**: LiteRT-LM 네이티브가 arm64 전용이라
  arm64 전용 APK 로 빌드해야 한다(fat APK 는 x86_64 로 설치돼 크래시):
  `flutter build apk --debug --target-platform android-arm64 --split-per-abi`
- **백엔드 주소**: 기본값은 Railway 배포 URL. 로컬 개발은 `--dart-define=API_BASE=http://10.0.2.2:8000`
- **API 키**: 백엔드가 `BACKEND_API_KEY` 를 쓰면 `--dart-define=API_KEY=...`

## 테스트

```powershell
flutter test                       # 단위 114종
flutter test integration_test -d windows   # 통합 4종(실제 SQLite)
```

`test/parity_golden_test.dart` 는 **교차 언어 회귀 테스트**다. 앱의 한국어 보정·가드
(korean_datetime.dart · dropGhostAmountCalls · fixDateTime)는 파인튜닝 채점기
`finetune/challenge_eval.py` 에 손으로 옮겨져 있고, 두 벌이 갈라지면 finetune/README.md
의 도전 세트 수치가 앱 실동작과 무관해진다. 골든(`test/fixtures/parity_golden.json`)은
`python finetune/parity_golden.py` 가 파이썬 출력으로 생성한다 — 앱을 고치면 이 테스트가,
채점기를 고치면 `parity_golden.py --check` 가 깨진다. 둘 다 초록이어야 수치가 유효하다.

`test/function_dispatcher_test.dart` 는 LLM 이 고른 함수 호출을 로컬에 반영하는 규칙을
위젯 없이 검증한다 — 특히 **금액 가드**(amount 누락·0·음수·비숫자면 행을 만들지 않는다)와
기본값(date 누락→오늘, label 누락→l10n 문구). 리포지토리는 `ProviderScope.overrides` 로
가짜를 끼우고, 알람 예약·템플릿 매칭은 생성자 주입으로 갈아끼운다(DB·플랫폼 채널 불요).

`test/diagnostics_test.dart` 는 진단 로그와 설치 ID 를 검증한다 — 핵심은 **실패해도
조용하다**는 계약이다(테스트 환경엔 path_provider 가 없어 파일 쓰기가 반드시 실패하는데,
그래도 record 는 예외를 던지지 않아야 한다). FlutterError 훅이 기존 핸들러를 대체하지 않고
이어 부르는지도 고정한다.

`test/offline_fallback_flow_test.dart` 는 **강등 흐름 전체**를 돌린다. 협력자 3종
(`apiServiceProvider`·`connectivityProvider`·`onDeviceLlmProvider`)을 provider 로 뺀 덕에
"503/429/타임아웃 → 온디바이스로 강등해 실제 저장까지 간다", "401 은 강등하지 않는다",
"체인이 빈손이면 입력을 남긴다"를 자동으로 검증한다. 이전에는 분류 함수만 테스트돼
있었고 흐름은 백엔드를 죽여놓고 손으로 보는 수밖에 없었다.

`test/accessibility_test.dart` 는 아이콘 전용 버튼의 접근성 라벨(tooltip → 스크린리더),
장식 아이콘의 `ExcludeSemantics`, 탭 영역 48 이상, 텍스트 200%·320dp 에서의 가로
오버플로를 고정한다. **주의**: 달력 헤더의 `minimumSize: 34` 는 시각적 크기일 뿐이고
탭 영역은 Material 기본 `tapTargetSize(padded)`가 48 을 보장한다(실측 확인). 테스트는
누군가 `shrinkWrap` 을 넣어 탭 영역까지 줄이는 회귀를 잡는다.

`test/korean_holidays_test.dart` 에는 **만료 트립와이어**가 있다. 공휴일 표는 음력·대체
공휴일·선거일 때문에 하드코딩이고, 갱신을 잊으면 그 해가 화면에 '공휴일 없음'으로
조용히 표시된다(검증된 결과와 구분 불가). 마지막 수록 연도에 닿으면 테스트가 실패해
갱신을 강제한다.

Windows 로컬에서 사용자명이 한글이면 `flutter test` 가 전부 "Connection closed" 로 실패
→ `TMP=C:/tmp/ftest TEMP=C:/tmp/ftest` 주입(루트 README 참조).

## 폴더 구조 (lib/)

```
core/
├─ constants/api_constants.dart    백엔드 URL·API 키(dart-define)
├─ database/database_helper.dart   SQLite(FTS5 trigram 검색 포함)
├─ licenses.dart                   Pretendard OFL·Gemma 고지 등록(설정 > 오픈소스 라이선스)
├─ network/dio_factory.dart        공통 Dio(x-api-key + x-install-id 자동)
├─ settings/install_id.dart        설치별 익명 난수 ID(서버 한도 분배용 — 기기 식별자 아님)
└─ services/
   ├─ function_gemma_llm.dart      ⭐ 온디바이스 FunctionGemma(LiteRT-LM q8)
   ├─ korean_datetime.dart         ⭐ 한국어 날짜·시각 결정적 파싱(절 분할 포함)
   ├─ rule_based_offline_llm.dart  규칙 기반 오프라인 파서(체인 2차)
   ├─ fg_eval_cases.dart           FG_EVAL 도전 52케이스(finetune 과 동기)
   ├─ prewarm_service.dart         입력 포커스 시 /health 핑(3분 디바운스)
   ├─ push_service.dart            FCM 토큰 등록·포그라운드 수신
   ├─ notification_service.dart    로컬 알림(set_alarm·넛지)
   ├─ background_worker.dart       workmanager 매일 넛지 점검
   └─ error_log.dart               ⭐ 로컬 진단 로그(설정 > 진단 로그 · 자동 전송 없음)
features/
├─ home/       히어로 카드(무드)·XP 카드·진행 목표
├─ goals/      목표 카드+태스크 연결·상세 시트·재조정·저축 분배(saving_service)
├─ calendar/   타일형 월간 달력·일정 카드
├─ expenses/   잔액 히어로·수입/지출 필터 타일·파이차트·OCR 스캔
├─ input/      하단 자연어 입력바(경로 분기·UI) + data/function_dispatcher(함수 실행 규칙)
├─ settings/   테마·언어·백업/복원·오프라인 모델 다운로드·라이선스·버전
├─ backup/     전체 테이블 JSON 내보내기(공유 시트)/복원(파일 선택)
└─ onboarding/ 4페이지 소개
l10n/          ko/en ARB(210+키) — 신규 문자열은 반드시 ARB 로
```

## 온디바이스 모델 동작

1. 설정 > '오프라인 AI 모델' [다운로드] → GitHub Release(공개, 284MB) → 앱 지원 디렉터리
   `models/functiongemma.litertlm`
2. 오프라인 입력 시: FunctionGemma 파싱 → 절 분할(멀티 의도) → 날짜·시각 코드 보정 →
   실패 시 규칙 파서
3. **언제 이 경로로 가는가**: 링크가 없을 때뿐 아니라 **백엔드에 닿지 못했을 때**도
   강등한다(`BottomInputBar.isBackendUnreachable`) — 연결·타임아웃, 5xx, 인증서(캡티브
   포털), 429. 링크 유무만 보면 Railway 가 죽었을 때 모델을 탑재하고도 못 쓴다.
   401·403·400 은 키·계약 오류라 강등하지 않고 그대로 노출한다(원인이 묻히지 않게).
   `/parse` 는 대화형이라 공용 20초 대신 8초에서 끊는다(`ApiService.parseTimeout`).
4. **선행 초안(설정 · 기본 off)**: 켜면 온라인 제출 때 백엔드와 **동시에** 온디바이스를
   돌려, 먼저 도착한 쪽이 온디바이스면 확정 전 초안을 입력바 위에 띄운다(DB 쓰기 없음).
   늦게 도착하면 아무 일도 없으므로 기본 경로를 늦추지 않고, 강등이 일어나면 그 결과를
   재사용해 추론을 두 번 돌리지 않는다. **기본값이 off 인 이유**: 실기기 추론 지연을
   아직 못 재서, 모델이 백엔드(632ms)보다 느리면 초안은 뜨지도 않고 배터리만 쓴다.
   실기기 실측 후 기본값 재검토.
5. 통합 함정(재현 시 필수): `installModel(fileType: ModelFileType.litertlm)` 명시,
   `createChat(supportsFunctionCalls: true)` 명시, `FlutterGemma.initialize()` 는 runApp 전
   await 금지(gemmaReady Future 주입 패턴 — main.dart 참조)

## 검증 훅 (dart-define)

- `FG_SMOKE=true` — 한국어 대표 6케이스 온디바이스 파싱을 logcat 으로 확인
- `FG_EVAL=true` — 도전 52케이스 일괄 실행(기대 앵커 2026-08-10 고정) →
  `adb logcat -d | grep FG_EVAL# > device_eval.log` →
  `python finetune/score_device_eval.py device_eval.log`
- `FG_MODEL_URL=...` — 모델 다운로드 URL 오버라이드(adb reverse 로컬 서버 등)

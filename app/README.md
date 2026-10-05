# D-AI-LY Flutter 앱

LLM Function Calling 기반 일상·목표 관리 앱의 클라이언트. 4탭(홈·목표·캘린더·가계부) +
하단 자연어 입력바가 중심이고, 입력은 백엔드 `/parse`(온라인) 또는 온디바이스
FunctionGemma → 규칙 파서 체인(오프라인)으로 처리된다.

## 빌드·실행

제품 플랫폼은 Android·iOS 이고, 이번 학기 확인과 시연은 macOS 빌드로 한다(docs/DECISIONS_W6_10.md
12·13번). Windows 는 지원 중단이다(docs/WINDOWS_TARGET.md).

```bash
cd app
flutter pub get
flutter analyze                    # No issues
flutter run -d macos               # 맥 시연 모드(아래 절). 폰이면 기기 ID
```

- **릴리스(서명)**: `android/key.properties` + `upload-keystore.jks` 필요(git 미포함 — 분실 주의).
  `flutter build apk --release --target-platform android-arm64 --split-per-abi`
- **x86_64 에뮬레이터에서 온디바이스 모델 검증**: LiteRT-LM 네이티브가 arm64 전용이라
  arm64 전용 APK 로 빌드해야 한다(fat APK 는 x86_64 로 설치돼 크래시):
  `flutter build apk --debug --target-platform android-arm64 --split-per-abi`
- **백엔드 주소**: 기본값은 Railway 배포 URL. 로컬 개발은 `--dart-define=API_BASE=http://10.0.2.2:8000`
- **API 키**: 백엔드가 `BACKEND_API_KEY` 를 쓰면 `--dart-define=API_KEY=...`

## 테스트

```bash
flutter test                       # 396 통과 + 1 건너뜀(2026-10-05)
flutter test integration_test/<파일> -d macos   # 통합 7파일(실제 SQLite·Vision·모델)
```

건너뛰는 1개는 `test/tool/replay_fg_eval_test.dart` 다. 기기 실행 로그(FG_EVAL)에 앱의 묶기 정책을 다시
적용하는 도구라 `--dart-define=FG_LOG=<로그 경로>` 를 줄 때만 돈다(아래 "검증 훅").

`test/parity_golden_test.dart` 는 **교차 언어 회귀 테스트**다. 앱의 한국어 보정·가드
(korean_datetime.dart · dropGhostAmountCalls · fixDateTime)는 파인튜닝 채점기
`finetune/challenge_eval.py` 에 손으로 옮겨져 있고, 두 벌이 갈라지면 finetune/README.md
의 도전 세트 수치가 앱 실동작과 무관해진다. 골든(`test/fixtures/parity_golden.json`)은
`python finetune/parity_golden.py` 가 파이썬 출력으로 생성한다 — 앱을 고치면 이 테스트가,
채점기를 고치면 `parity_golden.py --check` 가 깨진다. 둘 다 초록이어야 수치가 유효하다.
의도 조각 분할(`intentSegments`)과 규칙 파서는 미러가 없다. 이 둘은 도전 세트 채점기가 아니라
`FunctionGemmaLlm.assemble` 리플레이와 앱 테스트가 고정한다.

`test/ampm_correction_test.dart` 는 시각 모호성 3층(원탭 정정)을 DB 없이 검증한다 —
일정은 같은 행의 time 만 뒤집고, 알람은 같은 id 로 재예약하며, 정정 로그를 시별 다수결로
집계해 `FunctionDispatcher.ampmPreference` 에 넣는 왕복이 한 스키마인지 본다. 1층 규칙은
`korean_datetime_test.dart` 의 `extractKoreanTimeInfo` 그룹과 골든이 함께 고정한다.

`test/function_dispatcher_test.dart` 는 LLM 이 고른 함수 호출을 로컬에 반영하는 규칙을
위젯 없이 검증한다 — 특히 **금액 가드**(amount 누락·0·음수·비숫자면 행을 만들지 않는다)와
기본값(date 누락→오늘, label 누락→l10n 문구). 리포지토리는 `ProviderScope.overrides` 로
가짜를 끼우고, 알람 예약·템플릿 매칭은 생성자 주입으로 갈아끼운다(DB·플랫폼 채널 불요).

`test/diagnostics_test.dart` 는 진단 로그와 설치 ID 를 검증한다 — 핵심은 **실패해도
조용하다**는 계약이다(테스트 환경엔 path_provider 가 없어 파일 쓰기가 반드시 실패하는데,
그래도 record 는 예외를 던지지 않아야 한다). FlutterError 훅이 기존 핸들러를 대체하지 않고
이어 부르는지도 고정한다.

`test/offline_fallback_flow_test.dart` 는 **강등 흐름 전체**를 위젯째 돌린다. 협력자 5종
(`apiServiceProvider`·`connectivityProvider`·`onDeviceLlmProvider`·`ruleBasedOfflineLlmProvider`·
`interactionRepositoryProvider`)을 provider 로 뺀 덕에
"503/429/타임아웃 → 온디바이스로 강등해 실제 저장까지 간다", "401 은 강등하지 않는다",
"체인이 빈손이면 입력을 남긴다"를 자동으로 검증한다. 이전에는 분류 함수만 테스트돼
있었고 흐름은 백엔드를 죽여놓고 손으로 보는 수밖에 없었다.

제출 흐름 자체는 `features/input/data/input_submission_controller.dart` 가 소유한다
(위젯엔 UI 만 남았다). `test/input_submission_controller_test.dart` 는 협력자 5종을
가짜로 두고 **위젯 펌프 없이** 계약을 고정한다 — 초안 Future 재사용("같은 문장 두 번
추론 안 함"), 빈손 시 입력 보존, 401 비강등, 모델이 던져도 규칙 파서는 돈다.

`test/architecture_test.dart` 는 문서로만 선언돼 있던 규칙을 테스트로 못 박는다 —
LLM 삽입 4종·호출 결과 해석은 화면 계층 금지(수동 폼 예외), Dio 생성은 dio_factory
단일 경로, 날짜 키 substring 금지, 강등 판정 단일 정의. 각 규칙에 0건-매칭 전제 단언.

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
├─ network/dio_factory.dart        공통 Dio(x-api-key + x-install-id + Bearer 자동)
├─ network/backend_failure.dart    강등 판정(isBackendUnreachable) — 단일 정의
├─ utils/date_keys.dart            날짜 키(ymd/ym) 단일 경로 · thousands_input_formatter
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
├─ input/      하단 자연어 입력바(UI) + data/input_submission_controller(제출 흐름)
│              + data/function_dispatcher(함수 실행 규칙 — 온라인·오프라인·OCR 공유)
├─ settings/   테마·언어·백업/복원·오프라인 모델 다운로드·라이선스·버전
├─ backup/     전체 테이블 JSON 내보내기(공유 시트)/복원(파일 선택)
└─ onboarding/ 4페이지 소개
l10n/          ko/en ARB(300+키) — 신규 문자열은 반드시 ARB 로
```

## 합성 시드 데이터 (tool/gen_synthetic_log.py)

실사용 데이터가 없는 상태에서 스키마 검증·UI 테스트·프리미엄 기능 프로토타이핑을
하려면 시드가 필요하다. `interaction_log`(DB v9)에 **그대로 적재 가능한** JSON 을
만든다.

```bash
python3 tool/gen_synthetic_log.py --seed 42 --days 30 --out synthetic.json
python3 tool/gen_synthetic_log.py --seed-db <daily.db 경로>   # DB 에 적재
python3 tool/gen_synthetic_log.py --self-test                # 자기 검증(CI 가 실행)
```

- **페르소나 24개** (`tool/personas.json`) — 이 앱이 실제로 다루는 4영역(일정·가계부
  ·목표·무드) 기준. 취준생·직장인·운동 습관·수험생 외에 **이탈**(운동 3주 차 중단,
  자격증 시험 직후 종료), **이탈 후 복귀**, **저활동**, **헤비 유저**를 포함한다.
- **재현 가능** — 같은 `--seed` 는 같은 결과(자기 검증이 고정).
- **현실성으로 넣은 것**: 요일별 사용 편차, 중도 이탈, 세션 길이 편차(1~7건),
  아무것도 안 한 날, 페르소나별 어투, 가끔 섞이는 온디바이스 강등 경로,
  함수 호출이 없는 무드 입력.
- **문장과 인자가 일치한다** — 슬롯을 한 번만 뽑아 텍스트와 `functions_json` 양쪽에
  쓴다. 따로 뽑으면 "토익 900 목표 만들어줘" 인데 `arguments.title` 은 "여행 자금" 인
  로그가 생기고, 메타데이터 추출은 둘 다 읽으므로 **시드가 잘못된 패턴을 가르친다**.
  자기 검증이 이 일치를 단언한다.
- **DDL 을 복사하지 않는다** — 시더는 테이블을 만들지 않고, 없으면 명확히 실패한다.
  DDL 을 여기 옮겨 적으면 `database_helper.dart` 와 갈라지고 그 어긋남은 조용히
  굴러간다. 앱을 한 번 실행해 스키마가 생긴 DB 를 대상으로만 넣는다.

> ⚠️ **이 데이터로 성능·사용성·정확도를 주장하면 안 된다.** 문장은 템플릿 조합이라
> 어휘가 반복되고 감정 분포도 우리가 정한 것이다. 파서 정확도 평가는 `finetune/` 의
> 도전 52케이스가 담당한다.

## 상호작용 로그 (프리미엄 기능 재료 · DB v9)

회고·패턴 분석·변화 추적 같은 기능의 재료는 **축적된 구조화 데이터**다. 스키마는
나중에 소급 적용이 어려워 지금 넣었다. 기능 자체는 아직 없다.

### '대화'가 아니라 '상호작용'인 이유

이 앱은 채팅이 아니다. 사용자가 한 문장을 넣으면 시스템이 **함수 호출**로 답한다.
그래서 user/assistant 턴 대신 `입력 문장 + 실행된 함수`를 남긴다. 나중에 대화형
UI 가 생기면 같은 테이블에 `role` 을 덧붙여 확장할 수 있다.

### 두 테이블로 나눈 이유 — 이게 이 설계의 핵심

| 테이블 | 내용 |
| --- | --- |
| `interaction_log` | 원문 + 실행된 함수 + 세션 ID + 경로(backend/on_device) |
| `interaction_meta` | 감정·점수·주제·목표 언급·세션 요약 + 추출기 이름 |

메타데이터 추출은 LLM 이 하는 비동기 작업이고 **실패할 수 있다**. 한 테이블에 두면
추출 실패가 원문 저장을 되돌리거나 반쯤 채워진 행이 남는다. 분리하면 원문은 언제나
남고 메타데이터는 나중에 채운다. 실패한 건은 `pendingExtraction` 에 그대로 남아
다음 회차에 다시 시도된다.

### 저장 위치 — 로컬 기본, 동의 시 서버

`sync_state` 기본값이 `local_only` 다. 서버 동기화는 설정에서 사용자가 켰을 때만
(`AppPrefs.insightsServerSync`, **기본 off**) `pending` 으로 바뀐다. 전송 경로 자체는
아직 없으므로 지금은 어떤 경우에도 기기 밖으로 나가지 않는다.

### 추출은 배치로

/parse 는 실측 632ms 인데 추출 지연을 얹으면 체감이 무너진다. 원문은 즉시 남기고
메타데이터는 `MetaExtractionPipeline.runOnce()` 가 나중에 채운다. `MetaExtractor` 를
갈아끼우면(규칙 → LLM) 호출부는 그대로다. 현재 기본 구현
`RuleBasedMetaExtractor` 는 **감정 분석이 아니라** 어휘를 세는 초안이며, 스키마와
파이프라인이 실제로 채워지는지를 LLM 비용 없이 확인하기 위한 것이다. 근거가 없으면
점수를 지어내지 않고 null 로 둔다('중립 0점'으로 적으면 판단 불가가 데이터에 섞인다).

`test/interaction_log_test.dart` 가 고정하는 것은 값의 정확도가 아니라 **원문 보존**
이다 — 추출기가 예외를 던져도 원문이 남는지, 실패 건이 재시도 대상에 남는지.

## iOS

**현재 상태**: 소스·설정은 갖췄고 **컴파일 검증은 CI(macOS)** 가 한다. 이 저장소에서
직접 빌드하려면 macOS + Xcode 가 필요하다.

```bash
cd app && flutter pub get
flutter build ios --no-codesign     # 서명 없이 컴파일 검증(CI 가 도는 것과 동일)
open ios/Runner.xcworkspace          # 서명·실행은 Xcode 에서
```

### 설정에서 주의할 점

- **배포 타깃 16.0** — 제약이 두 곳에서 온다. `google_mlkit_text_recognition` 이 `GoogleMLKit/TextRecognition ~> 6.0.0`
  을 요구해 **15.5** 가 필요하고(플러그인 podspec 에는 12.0 이라 적혀 있어 그 값만 믿으면
  `pod install` 이 해석 단계에서 실패한다), 여기에 더해 `flutter_gemma` 가 Swift Package
  Manager 에서 **16.0** 을 요구한다. 둘 중 큰 값인 16.0 이 정답이다.
  처음엔 CocoaPods 제약만 보고 15.5 로 잡았다가 CI 가 잡아냈다 — pod 은 해석되고
  **Xcode 통합 단계에서야** `Target Integrity` 오류로 터지므로 pod 쪽만 봐선 놓친다.
- **한국어 OCR pod 을 반드시 명시** — 플러그인 iOS 구현은
  `#if __has_include(<MLKitTextRecognitionKorean/...>)` 로 조건부 컴파일한다. 즉 pod 이
  없으면 `TextRecognitionScript.korean` 요청이 **크래시 없이 라틴 인식기로 떨어져**
  한글 영수증 인식률만 조용히 무너진다. Android 에선 R8 이 같은 누락을 잡아 줬지만
  iOS 에는 그런 경고가 없어서 Podfile 에 못을 박아 뒀다.
- **권한 문구는 없으면 즉시 크래시** — 카메라·사진(OCR)·Face ID(앱 잠금).
- **BGTaskScheduler 식별자**는 `background_worker.dart` 의 상수와 반드시 일치해야 한다
  (선언 안 된 식별자를 등록하면 예외).

이 항목들은 `test/ios_config_test.dart` 가 **Linux 에서도** 교차 검증한다 — iOS 설정은
코드와 갈라져도 빌드가 통과하고 런타임에야 터지기 때문이다.

### 화면 보호는 두 플랫폼이 같지 않다 (정직 기록)

앱 잠금은 같은 채널(`daily/secure`)을 쓰지만 보호 수준이 다르다.

| | Android | iOS |
| --- | --- | --- |
| 스크린샷 | 차단(FLAG_SECURE) | **차단 불가** — OS 에 해당 API 가 없다 |
| 앱 전환기 미리보기 | 차단 | 차단(블러 오버레이) |
| 화면 녹화·미러링 | 차단 | 차단(`UIScreen.isCaptured` 감지 후 블러) |

보고서에 '캡처 차단'을 적을 때 iOS 를 함께 주장하면 사실과 다르다.

### iOS 에서만 터지는 결함 3종 (수정 완료 — Android 만 돌리면 못 잡는다)

1. **iPad 공유 크래시** — `share_plus` 는 iPad 에서 공유 시트가 팝오버라
   `sharePositionOrigin` 이 없으면 "크래시하거나 UI 가 멈춘다"(문서 명시). 백업
   내보내기·진단 로그 공유 두 곳이 해당됐다.
2. **백업 가져오기 불가** — `file_selector_ios` 는 `uniformTypeIdentifiers` 가 비면
   `ArgumentError` 를 던진다. `extensions`·`mimeTypes` 는 iOS 에서 **무시**되므로
   그것만 두면 파일 선택 자체가 실패한다.
3. **284MB 모델이 iCloud 백업 대상** — Application Support 는 기본 백업 대상이라
   그대로 두면 사용자 iCloud 용량을 말없이 먹고, Apple 의 iOS Data Storage
   Guidelines("다시 받을 수 있는 데이터는 백업 금지") 위반으로 심사 거절 사유가 된다.
   `daily/storage` 채널로 `isExcludedFromBackup` 을 세운다.

`test/ios_config_test.dart` 가 1·2 를 **소스 전체 스캔**으로 고정한다(새 공유 지점이나
타입 그룹을 추가하면서 인자를 빠뜨리면 실패). 3 은 `test/ios_runtime_guards_test.dart`
가 "iOS 가 아니면 채널을 안 부른다 / 네이티브가 실패해도 예외를 밖으로 내보내지
않는다"를 고정한다 — 백업 속성 때문에 다운로드 성공이 실패로 뒤집히면 안 된다.

### 아직 남은 수동 작업 (Xcode·계정 필요)

1. **Firebase(FCM)** — 앱 등록과 `GoogleService-Info.plist` 배치는 **완료**했다.
   plist 를 Xcode 타깃에 추가하는 대신 `Firebase.initializeApp(options:)` 로 값을
   코드에서 넘긴다(`lib/firebase_options.dart`, FlutterFire 공식 경로) — 그래서
   **번들에 plist 가 없어도 초기화된다**. 남은 것은 **APNs 인증키**(유료 Apple
   Developer Program)와 Xcode 에서 Push Notifications capability 켜기뿐이고,
   그전까지는 토큰 발급까지만 되고 실제 발송은 도달하지 않는다.
   설정 파일을 다시 받으면 `python tool/gen_firebase_options.py` 로 재생성한다
   (`--check` 는 어긋남만 검사 — `test/firebase_options_test.dart` 가 같은 것을 고정).
2. **홈 위젯(WidgetKit)** — `home_widget` 은 iOS 를 지원하지만 **별도 확장 타깃 + App
   Group** 이 필요하고, 타깃 생성은 Xcode 에서만 가능하다(`project.pbxproj` 를 손으로
   짜깁기하면 프로젝트가 깨진다). 현재 `WidgetService.update()` 는 iOS 에서 no-op 이다.
3. **서명·TestFlight** — Apple Developer 계정 필요.

### 온디바이스 모델은 iOS 에서도 동작한다

`flutter_gemma_litertlm` 은 `ios_arm64`·`ios_sim_arm64` 프리빌트를 SHA256 검증과 함께
빌드 시점에 내려받는다(기기는 Metal GPU, 시뮬레이터는 CPU). 이전 문서의 "android_arm64
전용" 서술은 **사실과 다르며** 이번에 패키지 빌드 훅을 열어 확인해 정정했다. 다만
**실기기 실측은 아직 없다** — 모델 로드에 실패하면 규칙 파서로 떨어지도록 이미 설계돼
있어 최악의 경우에도 기능이 죽지는 않는다.

## macOS 시연 모드

4주차 데모를 맥북으로 시연하기 위한 네이티브 macOS 빌드(`macos/`). Apple Silicon +
macOS 13 이상. 절차·시연 순서·모바일과 다른 점은 [docs/DEMO_MACOS.md](../docs/DEMO_MACOS.md).

```bash
cd app && flutter pub get
flutter run -d macos --dart-define=API_KEY=<x-api-key>
```

- 기능 가용성 표의 **단일 정의**는 `lib/core/platform/platform_caps.dart` 다 — 서비스는
  `Platform.isX` 를 직접 보지 않는다(architecture_test 규칙). 온디바이스 모델·앱 잠금
  (Touch ID)·Apple 로그인·로컬 알림은 그대로 열리고, 없는 것은 대체 구현을 둔다:
  OCR 은 ML Kit 대신 **Apple Vision**(`macos/Runner/AppDelegate.swift`, `daily/vision_ocr`
  채널, 카메라 대신 파일 선택), 백그라운드 작업은 workmanager 대신 **앱 내 타이머**
  (`DesktopScheduler`, 같은 세 작업을 20초 뒤·6시간 주기로). 푸시(APNs 자격)·홈 위젯은 없다.
- 번들 ID 는 iOS 와 같은 `com.ratinum.daily` — Firebase 는 iOS 앱 설정을 재사용한다
  (`firebase_options.dart` 의 macOS → ios 분기, 생성기 `tool/gen_firebase_options.py`).
- `macos/Podfile` 의 `[flutter_gemma] Setup LiteRT-LM macOS` 단계가 Metal 가속기 dylib
  3종을 앱 번들에 프레임워크로 넣는다 — 빠지면 빌드는 되지만 모델 초기화가 실패해
  규칙 파서로 조용히 떨어진다. `test/macos_config_test.dart` 가 이 설정들을 코드와 대조하고,
  컴파일은 CI `macos` 잡(`flutter build macos --debug`)이 본다.

## 온디바이스 모델 동작

1. 설정 > '오프라인 AI 모델' [다운로드] → GitHub Release(공개, 284MB) → 앱 지원 디렉터리
   `models/functiongemma.litertlm`
2. 오프라인 입력 시: FunctionGemma 통째 파싱 → 의도 조각 분할(`intentSegments`) → 호출이 조각보다
   적으면 조각마다 재질의, 빈 조각은 규칙 파서 → 날짜·시각·제목 코드 보정. 묶는 규칙은 추론 없는
   `FunctionGemmaLlm.assemble` 한 곳에 있다. 모델이 통째로 빈손이면 입력 제출 쪽이 문장 전체를 규칙
   파서에 넘긴다(`_offlineChain`).
3. **언제 이 경로로 가는가**: 링크가 없을 때뿐 아니라 **백엔드에 닿지 못했을 때**도
   강등한다(`core/network/backend_failure.dart` 의 `isBackendUnreachable()` — 위젯이
   아닌 네트워크 계층에 있어 OCR·coach 도 같은 정책을 재사용한다) — 연결·타임아웃, 5xx, 인증서(캡티브
   포털), 429. 링크 유무만 보면 Railway 가 죽었을 때 모델을 탑재하고도 못 쓴다.
   401·403·400 은 키·계약 오류라 강등하지 않고 그대로 노출한다(원인이 묻히지 않게).
   `/parse` 는 대화형이라 공용 20초 대신 8초에서 끊는다(`ApiService.parseTimeout`).
4. **선행 초안(설정 · 기본 off)**: 켜면 온라인 제출 때 백엔드와 **동시에** 온디바이스를
   돌려, 먼저 도착한 쪽이 온디바이스면 확정 전 초안을 입력바 위에 띄운다(DB 쓰기 없음).
   늦게 도착하면 아무 일도 없으므로 기본 경로를 늦추지 않고, 강등이 일어나면 그 결과를
   재사용해 추론을 두 번 돌리지 않는다. 기본값이 off 인 이유: 모델이 백엔드보다 느리면 초안은 뜨지도
   않고 배터리만 쓴다. 10-05 맥 재측정의 도전 세트 지연 중앙은 321ms(온라인 중앙 821ms)였지만 3초 넘는 문장이 5건이고
   폰에서는 재지 않아, 기본값은 꺼짐으로 두기로 했다(docs/DECISIONS_W6_10.md 10-05 결정).
5. 통합 함정(재현 시 필수): `installModel(fileType: ModelFileType.litertlm)` 명시,
   `createChat(supportsFunctionCalls: true)` 명시, `FlutterGemma.initialize()` 는 runApp 전
   await 금지(gemmaReady Future 주입 패턴 — main.dart 참조)

## 검증 훅 (dart-define)

- `FG_SMOKE=true` — 한국어 대표 6케이스 온디바이스 파싱을 logcat 으로 확인
- `FG_EVAL=true` — 도전 52케이스 일괄 실행(기대 앵커 2026-08-10 고정). 줄마다 최종값(calls), 앱 체인 값
  (chain), 지연(ms), 통째·절·의도 조각별 모델 출력과 지연을 JSON 으로 찍는다. 맥은
  `flutter run -d macos --release --dart-define=FG_EVAL=true 2>&1 | tee out` 뒤 `grep FG_EVAL# out > eval.log`,
  Android 는 `adb logcat -d -s flutter | grep FG_EVAL# > eval.log`. 채점은
  `python3 finetune/score_device_eval.py eval.log`, 정책 리플레이는
  `flutter test test/tool/replay_fg_eval_test.dart --dart-define=FG_LOG=<절대 경로>`
- `FG_MODEL_URL=...` — 모델 다운로드 URL 오버라이드(adb reverse 로컬 서버 등)

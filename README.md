# D-AI-LY (정식 버전)

LLM Function Calling 기반 통합 일상·목표 관리 모바일 AI 코치 앱. MVP(`C:\dev`)를 참고해
새로 작성하는 정식 버전. 전체 SOT 는 Notion '클로드 기록 정리'.

## 구조

```
backend/                FastAPI 백엔드
├─ functions.py         ⭐ Function Calling 단일 진실(9개 함수)
├─ main.py              진입점 (/health, /parse, /coach/*, /nudge/*, /ocr/*)
├─ core/security.py     API Key 인증(x-api-key)
├─ routers/
│  ├─ parse.py          자연어 → 마스킹 → LLM → 복원
│  ├─ coach.py          COACH 실행(/coach/decompose, /coach/reschedule)
│  ├─ nudge.py          이탈 감지·넛지(/nudge/check, /nudge/generate)
│  └─ ocr.py            영수증 텍스트 → 지출(/ocr/parse)
├─ services/
│  ├─ llm_service.py    Gemini 2.5 Flash-Lite Function Calling
│  ├─ coach_service.py  목표 분해·재조정 (구조화 JSON 출력)
│  ├─ nudge_service.py  이탈 감지 + 넛지 문구 생성
│  ├─ ocr_service.py    영수증 텍스트 → add_expense/add_income
│  └─ pii_masking.py    PII 정규식 마스킹
├─ schemas/             parse · coach · nudge · ocr
├─ scripts/measure_coach.py  COACH/넛지 라이브 측정(키 필요)
└─ tests/  test_functions · test_coach · test_nudge · test_security · test_ocr (키 불필요)

app/                    Flutter 앱(정식)
└─ lib/
   ├─ core/database/database_helper.dart   SQLite 8테이블
   ├─ core/services/coach_api_service.dart  /coach/* dio 클라이언트
   ├─ features/goals/data/                  coach_models · coach_repository
   ├─ features/goals/widgets/task_confirm_sheet.dart  추천 태스크 확정 UI
   └─ providers/coach_provider.dart         분해→확정 흐름(Riverpod)
```

## COACH 실행 라우터 (LLM 의존 생성)

- `POST /coach/decompose` — 목표(title/type/deadline/target_value/blocked_dates 등)를
  **주차별 태스크로 자동 분해**. 앱은 결과 태스크 중 사용자가 확정한 것만 SQLite 에 INSERT.
- `POST /coach/reschedule` — 남은 미완료 태스크를 `mode`(sprint/extend/redistribute)에 맞춰
  **재배분**(3케이스: 일반·마감임박·기한경과).

`complete_task`·`check_progress` 는 LLM 이 필요 없는 **앱 로컬 SQLite 연산**이라 백엔드에 없다.

## 넛지 라우터 (이탈 감지 + 문구 생성)

- `POST /nudge/check` — 목표별 무활동 일수를 빈도 임계치와 비교(**LLM 없음**, 순수 로직).
  이탈 기준: 매일 2일 / 주3회 4일 / 주1회 7일. 오늘 이미 넛지한 목표는 제외.
- `POST /nudge/generate` — 이탈 목표 1건에 짧은 한국어 격려 문구 생성(LLM, 다양성 위해 temperature 0.8).

## 라이브 측정 (실제 키 필요)

```powershell
cd C:\D-AI-LY\backend
venv\Scripts\activate
python scripts\measure_coach.py     # 분해·재조정·넛지 지연/토큰/비용/품질
python scripts\eval_functions.py    # 함수 선택 정확도(v8 방식 20케이스+allow 채점)
```

최근 실측(2026-07, gemini-2.5-flash-lite, recur_day 포함 정식 스키마):
**함수 선택 20/20 = 100%** (되묻기 포함 100%) · 지연 avg 752ms / p95 805ms.
배포(Railway) 경로는 과부하 시 flash 폴백으로 신뢰성 확보(services/gemini_retry.py).

## 보안 — API Key 인증

`BACKEND_API_KEY` 환경변수를 설정하면 보호 엔드포인트(`/parse`·`/coach/*`·`/nudge/*`)가
`x-api-key` 헤더를 요구한다(`/health` 는 공개). 미설정 시 인증 비활성(로컬 개발).
앱은 `ApiConstants.apiKey` 를 같은 값으로 두면 자동으로 헤더를 보낸다.

## Flutter 앱 (app/)

4탭(홈·목표·캘린더·가계부) + 하단 자연어 입력바 스캐폴드. 입력바가 `/parse` 결과를
로컬 SQLite 로 분배하고, `create_goal` 은 COACH 분해 흐름(추천 → `TaskConfirmSheet` 확정)으로,
`complete_task` 는 로컬 태스크 완료 + 진행률 재계산, 목표 탭의 **재조정** 버튼은
`RescheduleSheet`(재분배/집중/연장 미리보기 → 적용)로 처리한다.

## OCR (영수증 → 지출)

`POST /ocr/parse` — 앱 ML Kit 가 기기에서 추출한 영수증 **텍스트만** 받아(이미지 미전송,
처리 후 즉시 삭제) Gemini Function Calling 으로 `add_expense`/`add_income` 에 매핑.

추가 기능:
- **로컬 알림**(`notification_service.dart`): `set_alarm` → 시각/반복 예약, 넛지 즉시 표시
- **OCR 진입**(`ocr_capture_service.dart`): 카메라/갤러리 → ML Kit 텍스트 추출(이미지 즉시 삭제) → `/ocr/parse` → 지출 자동 기록 (가계부 탭 스캔 버튼)
- **게임화**(`rewards_service.dart`): 태스크/목표 기반 XP·레벨·배지, 홈 XP 카드
- **무드 로깅**(`mood_selector.dart`): 홈 히어로에서 기분 1~5 기록(`mood_log`)
- **가계부 차트**(`category_pie.dart`): fl_chart 카테고리별 지출 파이
- **넛지 러너**(`nudge_runner.dart`): 무활동 일수 계산 → `/nudge/check`·`/nudge/generate` → 알림+nudge_log
- **백그라운드 워커**(`background_worker.dart`): workmanager 매일 넛지 점검 등록(앱 시작 시)
- **오프라인 폴백**(`rule_based_offline_llm.dart`): 미연결 시 규칙 기반 한국어 파서로 BASIC 4함수 실동작(금액·시간·날짜·사용처 추출). FunctionGemma(LiteRT)는 같은 `OnDeviceLlm` 인터페이스로 교체 예정
- **i18n**(`lib/l10n/`): ko/en ARB + gen-l10n — 내비·온보딩·홈·히어로·설정 현지화(기기 언어 따름, 기본 ko)
- **앱 아이콘**: 인디고+볼트 브랜드 아이콘(adaptive, `flutter_launcher_icons`)
- **FCM 스캐폴드**(backend `/push/*`): Firebase 미구성 시 안전 no-op — `FIREBASE_CREDENTIALS_JSON` 설정 시 발송 활성

플랫폼: `flutter create`(android/ios), 권한(카메라·알림·인터넷·워커), applicationId `com.ratinum.daily`, core library desugaring 설정.

```powershell
cd C:\D-AI-LY\app
flutter pub get
flutter analyze   # No issues
flutter test      # 단위 테스트(모델·컨트롤러·보상)
flutter create .  # 안드로이드/iOS 플랫폼 폴더 추가 후 flutter run
```

## 함수 (functions.py = 단일 진실)

도메인 8 + 입력 보조 1 = **9개**. 기본 4(`add_calendar`/`set_alarm`/`add_expense`/
`add_income`) + COACH 4(`create_goal`/`complete_task`/`reschedule_goal`/`check_progress`)
+ 입력 보조 1(`request_clarification`).

함수는 자연어에서 *hint* 만 추출하고, 실제 DB id 는 앱이 해소한다(함수 파라미터 ≠ DB 컬럼).

## 실행

```powershell
cd C:\D-AI-LY\backend
python -m venv venv
venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env   # GEMINI_API_KEY 채우기
uvicorn main:app --reload --port 8000
```

## 테스트 (API 키 불필요)

```powershell
cd C:\D-AI-LY\backend
venv\Scripts\python.exe -m pytest tests/test_functions.py -q
```

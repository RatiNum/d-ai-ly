# D-AI-LY (정식 버전)

LLM Function Calling 기반 통합 일상·목표 관리 모바일 AI 코치 앱. MVP(`C:\dev`)를 참고해
새로 작성한 정식 버전. 전체 SOT 는 Notion '클로드 기록 정리'.

라이선스: [LICENSE](LICENSE)(자체 코드, MIT) · [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)(Gemma·Pretendard 등 고지)

## 구조

```
backend/                FastAPI 백엔드 (Railway 배포: d-ai-ly-production-826a.up.railway.app)
├─ functions.py         ⭐ Function Calling 단일 진실(9개 함수)
├─ main.py              진입점 (/health, /parse, /coach/*, /nudge/*, /ocr/*, /push/*, /account, /ops)
├─ config/model_routing.json  기능→모델 체인·단가(설정 주도 — 코드 수정 없이 교체)
├─ services/llm_call.py 모든 LLM 호출의 단일 관문(계량·라우팅·폴백·BYOK)
├─ core/usage_metering.py 호출 1건=1행 적재 + 사용량/비용 집계
├─ core/sqlite_store.py 세 SQLite(usage/auth/push)의 경로 결정·커넥션 수명 단일화
├─ core/request_context.py 요청 주체(Caller) ContextVar — 계량 귀속의 단일 통로
├─ core/auth.py         소셜 로그인(Firebase ID 토큰 검증 · users · 설치→계정 이전)
├─ core/feature_gate.py 요금제 게이트(check_access 단일 판정 · 상한은 설정 · LLM 라우트 5종에 활성)
├─ core/security.py     API Key 인증(x-api-key, 상수 시간 비교)
├─ core/rate_limit.py   분당 한도 — 분배 키(x-install-id > x-api-key > IP) + IP 병행 버킷(×20, 헤더 로테이션 차단)
├─ routers/
│  ├─ parse.py          자연어 → PII 마스킹 → LLM → 복원
│  ├─ coach.py          COACH 실행(/coach/decompose, /coach/reschedule)
│  ├─ nudge.py          이탈 감지·넛지(/nudge/check, /nudge/generate)
│  ├─ ocr.py            영수증 텍스트 → 지출(/ocr/parse)
│  ├─ push.py           FCM 토큰 등록·발송(push_tokens SQLite 영속화)
│  ├─ account.py        계정 조회·삭제(GET /account/me · DELETE /account)
│  └─ ops.py            운영 확인(/ops/usage — ADMIN_TOKEN 전용, 미설정 시 404)
├─ services/            llm_service · coach · nudge · ocr · pii · llm_common · model_routing
│                       (모델 선택·폴백·thinking 정규화는 llm_call + config 가 담당)
├─ schemas/             parse · coach · nudge · ocr
├─ scripts/
│  ├─ eval_100.py       ⭐ 함수 선택 100케이스 실측(+ eval_cases_100.json)
│  ├─ audit_eval100.py  채점기 감사(천장·재현성·엄격도 비용) — 키 불필요
│  ├─ eval_functions.py 함수 선택 20케이스(v8 방식)
│  ├─ measure_coach.py  COACH/넛지 지연·토큰·비용 측정(단가는 config 에서)
│  ├─ live_smoke.py     전체 엔드포인트 라이브 스모크(BASE_URL 로 배포본 대상 가능)
│  └─ check_volume.py   Railway 볼륨 지속성 검증(사용자 머신 실행용, stdlib 만)
└─ tests/               pytest 126종(위 라우터·서비스 + usage_metering·auth·feature_gate 배선·ops·llm_call·BYOK)

app/                    Flutter 앱 — 상세는 app/README.md
├─ lib/core/services/   function_gemma_llm(온디바이스) · korean_datetime(결정적 날짜 산술)
│                       rule_based_offline_llm · prewarm · push · notification ...
├─ lib/features/        home · goals · calendar · expenses · input · settings · backup · onboarding
│                       insights/ 상호작용 로그+메타데이터(프리미엄 재료 · 로컬 기본)
├─ android/             Android 앱(주 검증 대상 — 릴리스 서명·위젯·FLAG_SECURE)
├─ ios/                 iOS 앱 — Podfile·Info.plist·AppDelegate 갖춤, 컴파일 검증은 CI(macOS)
│                       ⚠️ 남은 수동 작업: GoogleService-Info.plist · WidgetKit 확장 타깃 · 서명
└─ test/                단위 테스트 186종(architecture_test 규칙 8종 포함) + integration_test/ 통합 5파일
                        (ios_config_test 는 iOS 설정↔코드 정합을 Linux 에서도 검증)

finetune/               FunctionGemma 270M 한국어 파인튜닝 파이프라인 — 상세는 finetune/README.md
├─ gen_dataset.py       한국어 슬롯 템플릿 합성(BASIC 4함수·무호출·월말 롤오버)
├─ paraphrase.py        Gemini 6페르소나 패러프레이즈 증강(토큰 보존 검증)
├─ train_lora.py        TRL SFT + LoRA r16, completion-only loss
├─ eval_model.py / challenge_eval.py   홀드아웃·도전 52케이스 평가
├─ convert_litertlm.py  litert-torch 로 .litertlm 변환(WSL)
└─ score_device_eval.py 온디바이스(FG_EVAL) 실행 결과 채점

models/                 온디바이스 모델 로컬 산출물(git 미포함) — 배포는 GitHub Release
                        RatiNum/d-ai-ly-models · functiongemma-ko-v1 (q8, 284MB)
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
python scripts\eval_100.py          # ⭐ 함수 선택 100케이스(BASIC·COACH·경계)
python scripts\audit_eval100.py     # 채점기 감사(키 불필요 — 커밋된 결과 재채점)
python scripts\eval_functions.py    # 함수 선택 20케이스(v8 방식)
python scripts\measure_coach.py     # 분해·재조정·넛지 지연/토큰/비용/품질
python scripts\live_smoke.py        # 전체 엔드포인트 스모크(서버 기동 필요)
```

실측 기록 (coach 모드):

- **모델 마이그레이션(2026-08-12)**: 2.5 세대 단종 수순(2.5-flash 2026-10-16 셧다운 게시)에
  따라 기본 모델을 **gemini-3.5-flash-lite**(폴백 gemini-3.5-flash)로 교체.
  100케이스 실측 비교(동일 하네스): 2.5-flash-lite 89.0%/801ms → **3.5-flash-lite
  97.0%/632ms** (3.1-flash-lite 96.0%/751ms · 3.5-flash 97.0%/953ms · 3.6-flash
  96.0%/1665ms). 호출당 비용 $0.000055→$0.00023(350/50tok 기준 — 절대액 무시 가능).
  3.5+ 세대는 thinking_budget=0 을 거부하므로 llm_call.normalize_thinking() 이
  세대별로 정규화(2.5/3.1: budget=0, 3.5+: thinking_level minimal).
- 함수 선택 100케이스(2026-08-11, 구 2.5-flash-lite): 89.0% · 되묻기 포함 91.0% ·
  avg 801ms (20케이스 v8 방식은 100% — 100케이스는 난도 상승분 포함한 정직 수치)
- **COACH/넛지**(2026-08-11, measure_coach): 분해 2.5~3.0초(출력 ~730tok, $0.00033/호출) ·
  재조정 1.1초 · 넛지 1.0초 — 호출당 비용 최대 $0.0003 수준
- **live_smoke**(2026-08-11): 로컬·Railway 배포본 양쪽에서 /parse×5·/coach/decompose·
  /nudge/generate·/ocr/parse 전부 200 통과
- 배포(Railway) 경로는 과부하 시 flash 폴백으로 신뢰성 확보(llm_call 의 라우팅 체인)

## 보안 — API Key 인증

`BACKEND_API_KEY` 환경변수를 설정하면 보호 엔드포인트(`/parse`·`/coach/*`·`/nudge/*`)가
`x-api-key` 헤더를 요구한다(`/health` 는 공개). 미설정 시 인증 비활성(로컬 개발).
앱은 `--dart-define=API_KEY=...` 로 같은 값을 주면 자동으로 헤더를 보낸다.
CORS 는 모바일 전용 클라이언트(브라우저 origin 없음)라 제한하지 않는다 — main.py 주석 참조.

## Flutter 앱 (app/)

4탭(홈·목표·캘린더·가계부) + 하단 자연어 입력바. 입력바가 `/parse` 결과를 로컬 SQLite 로
분배하고, `create_goal` 은 COACH 분해 흐름(추천 → 확정 시트)으로 이어진다.
빌드·실행·기능 상세는 [app/README.md](app/README.md).

핵심 축:

- **온디바이스 오프라인 폴백**: 미연결 시 FunctionGemma 270M **한국어 파인튜닝 모델**
  (`function_gemma_llm.dart`, LiteRT-LM q8) → 실패 시 규칙 파서(`rule_based_offline_llm.dart`)
  체이닝. 날짜·시각 산술은 LLM 에 맡기지 않고 `korean_datetime.dart` 가 결정적으로 보정.
  모델은 APK 미번들 — 설정 > '오프라인 AI 모델'에서 GitHub Release 로 다운로드(284MB).
- **시각 모호성 3계층**("8시 약속" — 오전? 오후?): ① 규칙이 기본값을 고른다(1~6시 오후,
  12시 낮, 7~11시는 약속·회식/출근·수업 같은 단어 단서, 없으면 일정 오후·알람 오전) ②
  클라우드 프롬프트는 알람·당일 일정만 되묻고 나머지는 `ampm_inferred=1` 로 표시 ③ 저장
  직후 스낵바 원탭으로 뒤집고, 정정 이력을 시(時)별 다수결로 배워 다음 기본값에 덮는다
  (`ampm_correction.dart`). 사용자가 명시한 시각은 어느 층도 건드리지 않는다.
- **FCM 푸시**(활성): 앱 시작 시 토큰 발급 → `/push/register`, 백엔드 firebase-admin 발송,
  토큰은 서버 SQLite 영속화. 포그라운드/백그라운드 수신 실증 완료.
- **입력 프리웜**: 입력창 포커스 시 `/health` 핑(3분 디바운스)으로 서버 콜드스타트 선지불.
- **OCR 영수증**: ML Kit 한국어 온디바이스 인식(이미지 미전송·즉시 삭제) → `/ocr/parse`.
  macOS 는 Apple Vision 으로 같은 계약을 채운다.
- **macOS 시연 모드**(`app/macos/`): 4주차 맥북 데모용 네이티브 빌드 — 온디바이스 모델·OCR·
  앱 잠금·알림 전부 동작, 플랫폼 가용성은 `platform_caps.dart` 단일 정의. [docs/DEMO_MACOS.md](docs/DEMO_MACOS.md).
  데모 대본·실패 대비는 [docs/DEMO_SCRIPT.md](docs/DEMO_SCRIPT.md), 발표 대사·조작 순서는 [docs/DEMO_TALK.md](docs/DEMO_TALK.md), 시드 데이터는 설정 > 시연용 데이터.
  리허설을 맥북 로컬 세션이 이어받을 때의 범위·상태·조작법은 [docs/DEMO_HANDOFF.md](docs/DEMO_HANDOFF.md),
  타 앱 비교 50문장을 로컬 세션이 자동 실행할 때의 지시·절차는 [docs/COMPARE_HANDOFF.md](docs/COMPARE_HANDOFF.md).
  사진 → 일정(시간표 격자·포스터)을 실제 OCR·서버로 확인할 때는 [docs/PHOTO_HANDOFF.md](docs/PHOTO_HANDOFF.md).
  5주차 기능(130케이스 정확도·사진 → 일정·하루 한 줄 일기)을 로컬 세션이 실측할 때의 지시는 [docs/WEEK5_HANDOFF.md](docs/WEEK5_HANDOFF.md).
  Windows 는 [docs/WINDOWS_TARGET.md](docs/WINDOWS_TARGET.md)(8주차, CI soft-fail 잡으로 컴파일 점검).
- **i18n**: ko/en ARB(300+키), 설정 > 언어(한국어/English/시스템, 기본 한국어).
- **백업/복원**: 전체 테이블 JSON 내보내기 → 공유 시트로 기기 밖 보관, 복원은 파일 선택.
  **백업 비밀번호**(PBKDF2+AES-GCM 암호화, 비밀번호는 미저장 — 단방향 검증값만) ·
  **자동 백업**(매일, 기기 내 최근 7개 로테이션).
- **보안**: 앱 잠금(생체/기기 잠금, 시작+60초 재잠금) 활성 시 **FLAG_SECURE** 로
  스크린샷·최근앱 미리보기 차단. 인증 예외는 잠금 수단 부재 시에만 통과(fail-safe).
- **홈스크린 위젯**(4x2): 오늘 할 일 요약 + 이번 달 지출/예산 — 태스크·일정 변경 시 갱신.
- 게임화(XP·배지) · 무드 로깅(홈 히어로 카드) · 넛지 러너 + workmanager · 정기 일정/수입/지출
  (recurrence_log 원장) · 저축 계층 분배 · FTS5 한국어 부분검색 · 다크/라이트/시간자동 테마 ·
  브랜드 스플래시(flutter_native_splash) · 인앱 오픈소스 라이선스 화면(설정).

## 함수 (functions.py = 단일 진실)

도메인 8 + 입력 보조 1 = **9개**. 기본 4(`add_calendar`/`set_alarm`/`add_expense`/
`add_income`) + COACH 4(`create_goal`/`complete_task`/`reschedule_goal`/`check_progress`)
+ 입력 보조 1(`request_clarification`).

함수는 자연어에서 *hint* 만 추출하고, 실제 DB id 는 앱이 해소한다(함수 파라미터 ≠ DB 컬럼).

## 온디바이스 모델 (finetune/ → models/)

Kaggle `google/functiongemma`(270M) 베이스를 로컬 RTX 5070 Ti 로 한국어 파인튜닝.
합성 1,280 + 페르소나 증강 663 + 압축 금액 균형 증강 100(v2), completion-only LoRA.
fp16 표준 홀드아웃 90.9% · 도전 name 80.8%/full 65.4%. **실배포 q8(v2) 온디바이스
실측**(FG_EVAL, 2026-08-11): 도전 name 69.2% / full 57.7% · 범위밖(무호출) 100% —
압축 금액('만 2천원')은 `korean_datetime.dart` 결정적 금액 보정 + 표적 증강으로 해소
(v1 대비 full +9.6pt·방해 +28pt). 재현 절차는 [finetune/README.md](finetune/README.md).
배포: 공개 저장소 [RatiNum/d-ai-ly-models](https://github.com/RatiNum/d-ai-ly-models) 릴리스
(Built with Gemma — Gemma Terms of Use 고지 포함).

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
venv\Scripts\python.exe -m pytest tests/ -q          # 126 passed
cd C:\D-AI-LY\app
flutter test                                          # 186 passed
```

주의(로컬 Windows): 사용자명이 한글이면 `flutter test` 가 전부
"Connection closed before test suite loaded" 로 실패한다 — ASCII 임시 경로를 주입해 실행:
`TMP=C:/tmp/ftest TEMP=C:/tmp/ftest flutter test` (PUB_CACHE=C:\pub_cache 와 같은 뿌리).

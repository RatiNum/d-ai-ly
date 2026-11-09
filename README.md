# D-AI-LY (정식 버전)

LLM Function Calling 기반 통합 일상·목표 관리 모바일 AI 코치 앱. 한국어 한 문장을 일정·알람·지출·수입·
목표·기분 기록으로 바꾸고, 목표를 주차별 태스크로 나눠 이탈하면 넛지를 보낸다. MVP(`C:\dev`)를 참고해 새로
작성한 정식 버전이다. 전체 SOT 는 Notion '클로드 기록 정리'.

라이선스: [LICENSE](LICENSE)(자체 코드, MIT) · [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)(Gemma·Pretendard 등 고지)

## 현재 상태 (2026-10-06)

| 항목 | 상태 |
|------|------|
| 지원 플랫폼 | 제품은 Android·iOS. macOS 빌드는 시연·개발 도구. Windows 는 코드만 두고 지원 중단(10-03) |
| 이번 학기 확인 방식 | 실기기 검증은 하지 않고 맥북으로 마무리와 전시 시연(10-05 결정). 실기 확인은 1학기와 8월 Android 실측까지 |
| 함수 선택(서버) | 130케이스 두 번 다 실패한 문장 없음(각 실행 129/130, 흔들린 문장이 서로 다름), 평균 933ms · p95 1,230ms (2026-10-06 프리즈 커밋 924c6c9, gemini-3.5-flash-lite). 10-03 은 130/130 |
| 타 앱 비교 50문장 | D-AI-LY 온라인 50/50, 오프라인 50/50 (2026-10-06 프리즈 회귀, 6차 10-03 과 같음) |
| 온디바이스 도전 세트 52문장 | 8월 Android q8 함수명 71.2% · 무호출 100%(fp16 90.4%). 10-05 맥 재측정(최종, 고친 코드) 모델 단독 57.7% · 앱 체인(모델 → 규칙 파서) 73.1% · 무호출 100% · 지연 중앙 321ms. 80% 목표 미달은 한계로 보고(결정 13) |
| 테스트 | 서버 pytest 174 · 앱 flutter test 408 통과 + 1 건너뜀(로그가 있을 때만 도는 리플레이 도구) · 맥 통합 테스트 6파일 모두 통과(2026-10-06, search_fts 는 재실행에서 통과) |
| 배포 | Railway(d-ai-ly-production-826a.up.railway.app), 볼륨에 usage·auth·push·insights SQLite |
| 일정 | 프리즈 커밋 924c6c9(2026-10-06), 코드 프리즈 기한 11/13, 전시 11/19~20(확정 전), 최종 발표 12월 |

남은 일과 순서는 [docs/WEEK6_10_HANDOFF.md](docs/WEEK6_10_HANDOFF.md) 0절, 담당자 결정은
[docs/DECISIONS_W6_10.md](docs/DECISIONS_W6_10.md), 맥북 로컬 세션 지시는
[docs/LOCAL_HANDOFF_W6_10.md](docs/LOCAL_HANDOFF_W6_10.md).

## 구조

```
backend/                FastAPI 백엔드 — 상세는 backend/README.md
├─ functions.py         Function Calling 단일 진실(12개 함수)
├─ main.py              진입점(/health, /parse, /coach/*, /nudge/*, /ocr/*, /insights/*, /push/*, /account, /ops)
├─ config/              model_routing.json(기능 → 모델 체인·단가) · feature_gates.json(요금제 상한)
├─ services/llm_call.py 모든 LLM 호출의 단일 관문(계량·라우팅·폴백·BYOK)
├─ core/                usage_metering · insights_store · auth · feature_gate · rate_limit · security · sqlite_store
├─ routers/
│  ├─ parse.py          자연어 → PII 마스킹 → LLM → 복원(입력바·일기 모드, 기기 날짜·시각 전달)
│  ├─ coach.py          목표 분해(바쁜 요일·완료 패턴 반영)·재조정
│  ├─ nudge.py          이탈 감지·넛지 문구
│  ├─ ocr.py            영수증 → 지출(/ocr/parse), 포스터 사진 → 일정 여러 개(/ocr/parse_schedule)
│  ├─ insights.py       주간 회고 문장(/insights/report), 동의 기반 메타데이터 동기화(/insights/sync)
│  ├─ push.py · account.py · ops.py
├─ scripts/             eval_100.py(130케이스 = 100 + ext30) · deploy_check.py · load_test.py · live_smoke.py ...
└─ tests/               pytest 172

app/                    Flutter 앱 — 상세는 app/README.md
├─ lib/core/services/   function_gemma_llm(온디바이스) · korean_datetime(결정적 날짜·금액 산술)
│                       rule_based_offline_llm · relative_time · notification · prewarm ...
├─ lib/features/        home · goals · calendar · expenses · input · diary · mood · insights · nudge
│                       recurrence · rewards · search · backup · settings · onboarding
├─ android/ · ios/      제품 플랫폼
├─ macos/               시연 모드(Vision OCR · 온디바이스 모델 · 알림 · 잠금)
├─ windows/             지원 중단(10-03 로컬 빌드는 통과, 실기 1항목만 확인)
├─ test/                단위·위젯 테스트(architecture_test 규칙, parity_golden 대조 포함)
└─ integration_test/    통합 7파일(compare_50 · timetable_ocr · 백업·반복·저축·검색·오프라인)

finetune/               FunctionGemma 270M 한국어 파인튜닝 — 상세는 finetune/README.md
├─ gen_dataset.py · paraphrase.py · train_lora.py · convert_litertlm.py
├─ challenge_eval.py    도전 52케이스 채점(앱 보정 규칙의 파이썬 미러)
├─ parity_golden.py     앱 ↔ 미러 교차 대조 골든
└─ score_device_eval.py · replay_device_policy.py   기기 실행 로그(FG_EVAL) 채점·정책 재적용

docs/                   인계·결정·실험 기록(아래 "문서")
models/                 온디바이스 모델 로컬 산출물(git 미포함). 배포는 공개 릴리스
                        RatiNum/d-ai-ly-models · functiongemma-ko-v3 (q8, 284MB)
```

## 함수 (functions.py = 단일 진실)

기본 4(`add_calendar`·`set_alarm`·`add_expense`·`add_income`) + 고치기·지우기 2(`edit_record`·
`delete_record`) + COACH 4(`create_goal`·`complete_task`·`reschedule_goal`·`check_progress`) + 기분 1
(`record_mood`) + 입력 보조 1(`request_clarification`) = 12개.

함수는 자연어에서 hint 만 뽑고, 실제 DB id 는 앱이 해소한다(함수 파라미터 ≠ DB 컬럼). `add_calendar` 는
반복(`repeat`)과 알림(`alarm_yn`)을, `set_alarm` 은 한 번 울릴 날짜(`date`)를 받는다. `complete_task`·
`check_progress` 는 앱 로컬 SQLite 연산이라 서버 라우트가 없다.

## 앱 기능

4탭(홈·목표·캘린더·가계부) + 하단 자연어 입력바. 입력바가 `/parse` 결과를 로컬 SQLite 로 나누고,
`create_goal` 은 COACH 분해(추천 → 확정 시트)로 이어진다.

- 입력 해석: 서버 결과는 앱이 결정적으로 다시 맞춘다(`backend_harmonizer.dart`). 날짜·시각·금액 산술은
  `korean_datetime.dart`, '30분 뒤' 같은 상대 시각은 기기 시계(`relative_time.dart`). 금액이 문장에 없는
  지출, 대상 없는 완료 처리는 막거나 되묻는다.
- 오프라인: 서버에 닿지 못하면 FunctionGemma 270M 한국어 파인튜닝 모델(LiteRT-LM q8) → 의도 조각별
  재질의 → 규칙 파서 순으로 받는다. 모델은 앱에 번들하지 않고 설정 > 오프라인 AI 모델에서 내려받는다.
- 시각 모호성 3계층("8시 약속"): 규칙 기본값 → 서버 표식(`ampm_inferred`) → 저장 직후 원탭 정정과 시(時)별
  학습(`ampm_correction.dart`).
- 사진 → 일정: 시간표 격자는 기기에서 해석(칸 색으로 끝 시각 추정), 포스터는 인식한 글자만 서버로 보내 일정
  여러 개를 미리보기로. 이미지는 서버로 보내지 않는다. 영수증 OCR 은 ML Kit(Android·iOS)·Vision(macOS).
- 하루 한 줄 일기: 한 줄에서 지출·수입·끝낸 할 일·일정·기분 후보를 뽑아 고른 것만 기록한다. 서버의 일기
  모드를 쓰고, 닿지 못하면 기기의 규칙 파서와 기분 어휘로 같은 모양을 만든다. 원문은 서버에 남지 않는다.
- 뷰 선택: 캘린더 월·주·3일·목록, 가계부 내역·지출 달력·카테고리·주간 요약. 탭별로 저장.
- 주간 회고 리포트: 기기가 한 주를 집계하고 서버는 문장만 쓴다(숫자 가드). free 일 3회·월 20회.
- 알림: 알람(반복·한 번), 알림 켠 일정은 30분 전(종일은 전날 21시), 넛지. 푸시는 FCM.
- 상호작용 기록: 기기에 저장하고, 설정에서 동의한 경우에만 메타데이터(감정·주제·기능 이름, 문장 없음)를
  서버로 동기화. 서버 사본은 1년 보관, 동의를 끄면 삭제. 처리방침은 설정에서도 볼 수 있고, 설정 > 기기 기록
  모두 지우기로 기기 기록을 한 번에 지운다([docs/PRIVACY.md](docs/PRIVACY.md) 초안).
- 그 밖: 백업(비밀번호 암호화)·자동 백업, 앱 잠금과 화면 보호, 홈 위젯(Android), 게임화, 정기 일정·수입·지출,
  저축 분배, FTS5 검색, ko/en, 테마, 시연용 시드 데이터(설정).

## 실행 (맥)

```bash
cd backend
python3 -m venv venv && source venv/bin/activate
pip install -r requirements.txt
cp .env.example .env          # GEMINI_API_KEY 채우기
uvicorn main:app --reload --port 8000

cd ../app && flutter pub get
flutter run -d macos --dart-define=API_BASE=http://127.0.0.1:8000
```

배포본에 붙일 때는 `API_BASE` 를 빼고 `--dart-define=API_KEY=<BACKEND_API_KEY 와 같은 값>` 을 준다.
`BACKEND_API_KEY` 가 설정된 서버는 보호 엔드포인트에 `x-api-key` 를 요구한다(`/health` 는 공개). Gemini 키는
서버에만 둔다. 시연 절차는 [docs/DEMO_MACOS.md](docs/DEMO_MACOS.md).

## 테스트 (API 키 불필요)

```bash
cd backend && source venv/bin/activate && python -m pytest -q     # 172 passed
cd ../app && flutter analyze && flutter test                      # 408 passed, 1 skipped
cd ../finetune && python3 parity_golden.py --check                # 앱 ↔ 미러 골든 최신 여부
```

라이브 측정(키 필요): `backend/scripts/eval_100.py`(130케이스), `measure_coach.py`, `live_smoke.py`,
`deploy_check.py`(배포 기능 확인), `load_test.py`. 절차는 [docs/LOCAL_HANDOFF_W6_10.md](docs/LOCAL_HANDOFF_W6_10.md).

Windows 에서 `flutter test` 가 전부 "Connection closed before test suite loaded" 로 끝나면 사용자명(홈 경로)에
한글이 있는 경우다. ASCII 임시 경로를 주고 실행한다: `TMP=C:/tmp/ftest TEMP=C:/tmp/ftest flutter test`.

## 온디바이스 모델 (finetune/ → models/)

Kaggle `google/functiongemma`(270M) 베이스를 로컬 GPU 로 한국어 LoRA 파인튜닝했다(합성 + 페르소나 증강 +
압축 금액·방향 균형 증강). 배포본은 q8 양자화
`.litertlm`(functiongemma-ko-v3)이다. 도전 세트 52문장 기준으로 fp16(앱 보정 포함, 채점기 미러)은 함수명
90.4% · 전부 맞음 75.0%, 8월 Android q8 실측은 71.2% · 57.7%, 그 로그에 8월 수정을 다시 적용한 값은
78.8%(하한)다. 기록 전체는 finetune/README.md 의 결과 표에 있다. 기기 실측 수치는 위 "현재 상태" 표에 있다. 재현 절차는
[finetune/README.md](finetune/README.md), 배포는 공개 저장소
[RatiNum/d-ai-ly-models](https://github.com/RatiNum/d-ai-ly-models) 릴리스(Built with Gemma — Gemma Terms of Use 고지 포함).

## 문서

| 문서 | 내용 |
|------|------|
| [docs/WEEK6_10_HANDOFF.md](docs/WEEK6_10_HANDOFF.md) | 6~10주차 결과, 계획 변경과 남은 일, 로컬 실행 결과 기록 |
| [docs/DECISIONS_W6_10.md](docs/DECISIONS_W6_10.md) | 담당자 결정 1~13 의 배경·선택지·결과 |
| [docs/LOCAL_HANDOFF_W6_10.md](docs/LOCAL_HANDOFF_W6_10.md) | 맥북 로컬 세션 범위별 지시와 시작 문장 |
| [docs/experiments/](docs/experiments/) | 타 앱 비교 50문장, 온디바이스 실측, 운영 사용량 스냅샷 |
| [docs/PRIVACY.md](docs/PRIVACY.md) · [docs/SECURITY_REVIEW_W10.md](docs/SECURITY_REVIEW_W10.md) | 개인정보 처리방침 초안, 10주차 보안 점검 |
| [docs/EXHIBIT_SCRIPT.md](docs/EXHIBIT_SCRIPT.md) | 전시 시연 대본(기본 3분 + 관심별 추가 코스, 준비·정리·실패 대비) |
| [docs/DEMO_MACOS.md](docs/DEMO_MACOS.md) · [docs/DEMO_SCRIPT.md](docs/DEMO_SCRIPT.md) · [docs/DEMO_TALK.md](docs/DEMO_TALK.md) | 맥 시연 절차, 4주차 데모 대본·발표 대사 |
| [docs/WINDOWS_TARGET.md](docs/WINDOWS_TARGET.md) · [docs/DEMO_WINDOWS.md](docs/DEMO_WINDOWS.md) | Windows 기록(지원 중단) |
| [docs/reports/](docs/reports/) | 주간보고서·제안서 |

# D-AI-LY

[![CI](https://github.com/RatiNum/d-ai-ly/actions/workflows/ci.yml/badge.svg)](https://github.com/RatiNum/d-ai-ly/actions/workflows/ci.yml)

한국어 문장 하나를 일정·지출·할 일·알람·목표로 나눠 기록하는 AI 일상 비서입니다. LLM 함수 호출로 문장의 의도를
고르고, 저장되는 값은 서버와 앱의 코드가 다시 검증합니다. 1인 개발 프로젝트이며, 이 저장소에 FastAPI 백엔드,
Flutter 앱, 온디바이스 모델 학습 코드가 함께 있습니다.

## 한눈에 보기

| 항목 | 내용 |
|------|------|
| 역할 | 1인 개발 — 서버 설계·배포·운영, 앱, 모델 학습 |
| 기간 | 2026년 3월 ~ 12월 (설계·MVP 3~6월, 정식 버전 7월부터) |
| 서버 | Python, FastAPI, Pydantic, SQLite, Railway |
| AI | Gemini 함수 호출(함수 12개), FunctionGemma 270M 한국어 LoRA 파인튜닝(오프라인 보조 경로) |
| 앱 | Flutter, Riverpod, SQLite (Android·iOS, macOS 시연 빌드) |
| 검증 | 백엔드 pytest 344개, 앱 flutter test 2,300개 이상, GitHub Actions CI |

## 핵심 아이디어 — LLM은 고르고, 코드는 검증한다

LLM은 문장에서 어떤 함수를 부를지와 값의 후보만 고릅니다. 날짜·시각·금액 계산과 저장 여부는 결정적인 코드가
정합니다. 모델이 틀리거나 속더라도 잘못된 값이 그대로 저장되지 않게 하려는 구조입니다.

- 서버: 대상 없이 "그거 지워줘"처럼 들어온 고치기·지우기 호출은 되묻기로 바꿉니다. 주간 회고 문장에 실제 기록에
  없는 숫자가 섞이면 그 문장을 버립니다.
- 앱: 날짜·시각·금액을 기기 시계와 규칙으로 다시 계산합니다. 문장에 적힌 금액과 모델이 준 금액이 다르면 문장
  값으로 되돌립니다.
- 바로잡은 값은 '근거 보기'에서 출처와 함께 보여 줍니다.

## 백엔드부터 보신다면

| 파일 | 볼 점 |
|------|------|
| [backend/main.py](backend/main.py) | 라우터 구성, 인증·한도 의존성 |
| [backend/services/llm_call.py](backend/services/llm_call.py) | 모든 LLM 호출이 지나는 단일 관문. 모델 라우팅·폴백·사용량 계량·BYOK |
| [backend/functions.py](backend/functions.py) | 함수 12개 스키마의 단일 진실과 모드별 허용 목록 |
| [backend/services/llm_service.py](backend/services/llm_service.py) | 자연어 → 함수 호출, 대상 없는 호출 가드(`guard_referent`) |
| [backend/services/pii_masking.py](backend/services/pii_masking.py) | 개인정보를 이름표로 바꿔 보내고 응답에서 되돌림. 기능을 깨지 않게 좁힌 패턴 |
| [backend/services/insights_service.py](backend/services/insights_service.py) | 회고 문장의 숫자 가드 |
| [backend/core/rate_limit.py](backend/core/rate_limit.py) · [feature_gate.py](backend/core/feature_gate.py) | 분당 한도(설치 ID > API 키 > IP), 요금제별 사용량 상한 |
| [backend/routers/ops.py](backend/routers/ops.py) · [push.py](backend/routers/push.py) | 운영 조회·전체 알림은 앱 키와 분리된 관리자 키로만 열림 |
| [backend/tests/](backend/tests/) | pytest 344개. API 키와 네트워크 없이 돎 |

설계 이유와 한계는 [backend/README.md](backend/README.md)에 자세히 적었습니다.

## 요청이 지나는 길

1. 앱이 `x-api-key`, 설치 난수 `x-install-id`, 로그인했다면 Firebase ID 토큰을 함께 보냅니다.
2. 분당 한도와 요금제 게이트를 통과해야 핸들러에 닿습니다. 상한을 넘으면 앱이 그대로 그릴 수 있는 402 응답을 줍니다.
3. 이름·전화번호·카드번호 같은 개인정보를 `NAME_1` 같은 이름표로 바꿉니다.
4. `call_llm()`이 기능별 모델 체인을 따라 호출하고, 과부하면 다음 모델로 넘깁니다. 호출 한 건마다 토큰·비용·지연·
   실패 여부를 기록합니다.
5. 서버 가드가 결과를 검사하고, 이름표를 원래 값으로 되돌려 응답합니다.
6. 앱의 검증 층이 날짜·시각·금액을 다시 계산한 뒤 기기 SQLite에 저장합니다.

## API (22개)

| 묶음 | 엔드포인트 |
|------|-----------|
| 문장 해석 | `POST /parse` · `/chat/parse` · `/ocr/parse` · `/ocr/parse_schedule` |
| 코칭 | `POST /coach/decompose` · `/coach/reschedule` · `/nudge/check` · `/nudge/generate` |
| 회고 | `POST /insights/report` · `POST`·`DELETE /insights/sync` |
| 계정·알림 | `GET /account/me` · `DELETE /account` · `POST /push/register` · `/push/send` |
| 운영·기타 | `GET /health` · `/ops/usage` · `/try` · 사용자 테스트 4개(`/usertest/*`) |

## 보안과 운영

- 앱에 들어가는 API 키는 누구나 꺼낼 수 있다고 보고, 운영 데이터 조회(`/ops/usage`)와 전체 알림 발송
  (`/push/send`)은 별도 관리자 키로만 엽니다. 키가 설정되지 않으면 닫히고(fail-closed), 키 비교는 상수 시간으로 합니다.
- 사진은 기기에서 글자만 읽어 보내고, 이미지는 서버로 보내지 않습니다.
- 사용 기록은 동의한 경우에만 문장 없는 메타데이터로 동기화하고, 동의를 끄면 서버 사본을 지웁니다.
- 입력 문장·대화·사진 글자에 지시를 숨긴 프롬프트 인젝션 10가지를 실제 모델에 3회씩 보내 점검했습니다. 찾은 구멍
  (알려 준 말로 금액을 10배로 바꾸던 것)은 고쳤습니다. → [docs/experiments/injection](docs/experiments/injection/README.md)
- 의존성 취약점은 CI에서 `pip-audit`으로 확인합니다.
- 알고 있는 한계: 분당 한도는 메모리에 있어 서버 한 대 기준이고, 설치 ID는 위조할 수 있습니다. 서버를 여러 대로
  늘리면 한도 저장소를 Redis로 옮겨야 합니다.

## 평가 요약

| 항목 | 결과 |
|------|------|
| 함수 선택 130케이스 | 130/130, 평균 832ms · p95 1,109ms |
| 타 앱 비교 50문장 | 할루시네이션 0건 ([docs/experiments/compare_50.md](docs/experiments/compare_50.md)) |
| 서버 부하 | 배포본에 300건을 동시 30으로: 오류 0건, p95 475ms |
| 자동 테스트 | 백엔드 344개, 앱 2,300개 이상 (push마다 CI에서 실행) |

## 로컬 실행

```bash
cd backend
python3 -m venv venv && source venv/bin/activate
pip install -r requirements.txt
python -m pytest -q            # API 키 없이 344개
cp .env.example .env           # 실제 모델 호출에는 GEMINI_API_KEY 필요
uvicorn main:app --reload --port 8000

cd ../app && flutter pub get
flutter run -d macos --dart-define=API_BASE=http://127.0.0.1:8000
```

Gemini 키는 서버에만 둡니다. 환경변수 전체 목록은 [backend/.env.example](backend/.env.example)에 있습니다.

## 저장소 구조

```
backend/    FastAPI 서버 — routers · services · core · config · tests · scripts(평가·부하·인젝션 점검)
app/        Flutter 앱 — 입력 해석 검증 층, 오프라인 모델·규칙 파서, 화면
finetune/   FunctionGemma 270M 한국어 LoRA 파인튜닝과 평가
docs/       실험 기록, 보안 점검, 개인정보 처리방침 초안, 수업 보고서
```

| 문서 | 내용 |
|------|------|
| [backend/README.md](backend/README.md) | 접근 통제, 기능 게이트, 계정, 계량·라우팅, 개인정보 마스킹의 설계 이유와 한계 |
| [app/README.md](app/README.md) | 앱 구조와 기능 |
| [finetune/README.md](finetune/README.md) | 온디바이스 모델 학습·평가 기록. 모델 배포는 [RatiNum/d-ai-ly-models](https://github.com/RatiNum/d-ai-ly-models) |
| [docs/experiments/](docs/experiments/) | 타 앱 비교, 대화 읽기 평가, 인젝션 점검 |
| [docs/PRIVACY.md](docs/PRIVACY.md) · [docs/SECURITY_REVIEW_W10.md](docs/SECURITY_REVIEW_W10.md) | 개인정보 처리방침 초안, 보안 점검 |
| [docs/reports/](docs/reports/) | 수업 제출 보고서 |

## AI 도구 사용

코드와 테스트 작성에 AI 코딩 도구(Claude Code)를 사용했습니다. 기획, 설계 방향, 검증 기준은 직접 정했고, 결과물은
자동 테스트와 직접 실행으로 확인했습니다.

## 라이선스

자체 코드는 [MIT](LICENSE)입니다. Gemma·Pretendard 등 제3자 고지는 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)에 있습니다.

# D-AI-LY

[![CI](https://github.com/RatiNum/d-ai-ly/actions/workflows/ci.yml/badge.svg)](https://github.com/RatiNum/d-ai-ly/actions/workflows/ci.yml)

말하듯 적은 한 문장을 일정·가계부·할 일·목표로 정리해 주는 AI 일상 비서입니다.

"내일 오후 3시 치과 예약하고 점심값 9천원 썼어" 한 줄이면 캘린더에 일정이, 가계부에 지출이 함께 들어갑니다. LLM이
문장의 의도를 고르고, 저장되는 날짜·시각·금액은 앱이 다시 계산해 책임집니다. Flutter 앱, FastAPI 서버, 온디바이스
모델을 혼자 만든 프로젝트입니다.

<p align="center">
  <img src="docs/readme/home.png" width="200" alt="홈">
  <img src="docs/readme/goals.png" width="200" alt="목표">
  <img src="docs/readme/calendar.png" width="200" alt="캘린더">
  <img src="docs/readme/budget.png" width="200" alt="가계부">
</p>
<p align="center"><sub>홈 · 목표 · 캘린더 · 가계부 (시연용 데이터)</sub></p>

## 주요 기능

- 한 문장으로 기록: 일정, 지출·수입, 할 일, 알람, 목표, 기분, 고치기·지우기까지 함수 12개를 부릅니다. 여러 기록이
  섞인 문장은 나눠 저장하고, 저장한 뒤 뜨는 [되돌리기]로 바로 취소합니다. 음성과 다른 앱에서 공유한 글도 같은 길로 들어옵니다.
- 근거 보기: 저장한 값마다 어디서 왔는지(문장 그대로, 기기 시계로 계산, 기본 시각 등)와 문장에 맞춰 바로잡은 것을
  보여 줍니다. 잘못 이해했다면 말로 알려 주면 다음 입력부터 반영합니다.
- 사진·대화에서 기록: 시간표 사진은 기기에서 격자를 읽어 매주 반복 일정으로, 포스터와 영수증은 글자만 읽어 일정과
  지출로 만듭니다. 카카오톡·인스타그램 대화 캡처에서는 최종으로 합의된 약속과 내가 낸 돈만 골라냅니다. 이미지는
  서버로 보내지 않습니다.
- 누르기만으로 기록: 자주 쓰는 지출은 타일 한 번, 처음 적는 지출도 간편 입력으로 네 번이면 끝납니다. Android에서는
  홈 위젯과 결제 알림 자동 기록도 씁니다.
- 목표 코칭: "3개월 안에 토익 900점"을 적으면 기간·하루에 쓸 시간·요일을 묻고 주 단위 할 일로 나눕니다. 밀리면
  알려 주고 다시 짜 줍니다.
- 하루 한 줄 일기와 주간 회고: 한 줄 일기에서 지출·한 일·기분을 함께 뽑고, 한 주를 기기에서 집계해 회고 문장을 받습니다.
- 캘린더·가계부 뷰 8종: 월·주·3일·목록, 내역·지출 달력·카테고리·주간 요약. 일정은 분류마다 고른 색으로 보입니다.
- 오프라인: 서버에 닿지 못하면 기기의 한국어 파인튜닝 모델(FunctionGemma 270M), 그다음 규칙 파서가 받습니다.

## 믿고 맡길 수 있게

<img src="docs/readme/evidence.png" width="240" align="right" alt="근거 보기">

AI 일정 앱은 "이번주 금욜 저녁 회식 있음"처럼 저녁만 말해도 모델이 18시나 19시를 골라 조용히 저장합니다. D-AI-LY는
LLM에게 문장을 정해진 함수로 해석하는 일만 맡기고, 저장되는 값은 앱의 규칙이 다시 확인합니다.

- "내일", "다음 주 금요일"은 기기 시계로 다시 계산합니다.
- 문장에 없는 시각은 지웁니다. "저녁"처럼 때 말만 있으면 앱이 정한 기본 시각을 넣고, 기본값이라고 밝힙니다.
- 문장에 적힌 금액과 모델 금액이 다르면 문장 값으로 되돌립니다.
- 고치기·지우기 대상은 모델이 아니라 앱이 실제 기록에서 찾습니다.
- 사진·대화에서 찾은 기록과 목표 계획은 미리보기에서 고른 것만 저장합니다.

같은 50문장을 여러 앱에 넣어 실제 저장된 값으로 비교했을 때, D-AI-LY는 50/50에 지어낸 값 0건이었습니다. 같은
모델에서 앱 규칙만 뺀 대조군은 44/50이었습니다.
([비교 실험](docs/experiments/compare_50.md))

<br clear="right">

## 서버 (FastAPI)

문장을 LLM에 보내 해석하는 곳은 FastAPI 서버입니다. Railway에 배포했고 API는 22개입니다.

- 모든 LLM 호출은 관문 하나(`services/llm_call.py`)를 지납니다. 기능별 모델 체인과 과부하 시 폴백, 호출마다 토큰·
  비용·지연 기록이 여기 모여 있습니다.
- 이름·전화번호·카드번호는 `NAME_1` 같은 이름표로 바꿔 보내고 응답에서 되돌립니다.
- 대상 없는 지우기 호출("그거 지워줘")은 되묻기로 바꾸고, 회고 문장에 기록에 없는 숫자가 섞이면 버립니다.
- 분당 한도(설치 ID > API 키 > IP)와 요금제별 사용량 상한을 두고, 운영 조회와 전체 알림은 앱 키와 분리한 관리자
  키로만 엽니다(설정이 없으면 닫힘).
- 입력 문장·대화·사진 글자에 지시를 숨긴 프롬프트 인젝션 10가지를 실제 모델로 점검하고, 찾은 구멍을 고쳤습니다.
  ([점검 기록](docs/experiments/injection/README.md))

설계 이유와 한계는 [backend/README.md](backend/README.md)에 있습니다.

## 구조

<p align="center"><img src="docs/reports/2026-2-w11/fig/arch_ko.png" width="640" alt="시스템 구성"></p>

```
app/        Flutter 앱 — 화면, 입력 정규화, 검증 층, 오프라인 모델·규칙 파서, 기기 SQLite
backend/    FastAPI 서버 — routers · services · core · config · tests
finetune/   FunctionGemma 270M 한국어 LoRA 파인튜닝과 평가
docs/       실험 기록, 보안 점검, 개인정보 처리방침 초안, 수업 보고서
```

## 기술 스택

| 영역 | 사용 기술 |
|------|----------|
| 앱 | Flutter, Riverpod, SQLite(FTS5), ML Kit·Vision OCR, LiteRT-LM |
| 서버 | Python, FastAPI, Pydantic, SQLite, Railway, Firebase Auth·FCM |
| AI | Gemini 함수 호출, FunctionGemma 270M LoRA 파인튜닝(q8) |
| 검증 | pytest 344개, flutter test 2,300개 이상, GitHub Actions(테스트·pip-audit·iOS·macOS 빌드) |

## 평가

| 항목 | 결과 |
|------|------|
| 함수 선택 130케이스 | 130/130, 평균 832ms · p95 1,109ms |
| 타 앱 비교 50문장 | 50/50, 지어낸 값 0건 (같은 모델 대조군 44/50) |
| 흐트러진 문장 224문장 | 정규화 전 59.4% → 정규화 후 100% |
| 서버 부하 | 배포본에 300건을 동시 30으로: 오류 0건, p95 475ms |
| 사용자 평가 | 전시·웹 사용자 테스트 12명, 피드백 22건 반영 |

자세한 수치와 한계는 [최종보고서](docs/reports/2026-2-w13/final.md)에 있습니다.

## 실행

```bash
# 서버
cd backend
python3 -m venv venv && source venv/bin/activate
pip install -r requirements.txt
python -m pytest -q            # API 키 없이 돎
cp .env.example .env           # 실제 모델 호출에는 GEMINI_API_KEY 필요
uvicorn main:app --reload --port 8000

# 앱
cd ../app && flutter pub get
flutter run -d macos --dart-define=API_BASE=http://127.0.0.1:8000
```

Gemini 키는 서버에만 둡니다. 서버 없이 앱만 띄워도 기기의 규칙 파서로 기록할 수 있습니다.

## 문서

| 문서 | 내용 |
|------|------|
| [app/README.md](app/README.md) | 앱 구조와 기능 |
| [backend/README.md](backend/README.md) | 접근 통제, 요금제 게이트, 계정, 사용량 계량, 개인정보 가리기의 설계 이유 |
| [finetune/README.md](finetune/README.md) | 온디바이스 모델 학습·평가. 모델 배포는 [RatiNum/d-ai-ly-models](https://github.com/RatiNum/d-ai-ly-models) |
| [docs/experiments/](docs/experiments/) | 타 앱 비교, 대화 읽기, 인젝션 점검 등 실험 기록 |
| [docs/PRIVACY.md](docs/PRIVACY.md) | 개인정보 처리방침 초안 |

## AI 도구 사용

코드와 테스트 작성에 AI 코딩 도구(Claude Code)를 사용했습니다. 기획, 설계 방향, 검증 기준은 직접 정했고, 결과물은
자동 테스트와 직접 실행으로 확인했습니다.

## 라이선스

자체 코드는 [MIT](LICENSE)입니다. Gemma·Pretendard 등 제3자 고지는 [THIRD_PARTY_NOTICES.md](THIRD_PARTY_NOTICES.md)에 있습니다.

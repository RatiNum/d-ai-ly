# D-AI-LY 백엔드 (FastAPI)

자연어 → Gemini Function Calling(9함수) 파이프라인과 COACH(목표 분해·재조정)·넛지·
OCR·FCM 푸시 라우터. 전체 개요·구조·실측 수치는 [루트 README](../README.md) 참조.

## 실행

```powershell
cd C:\D-AI-LY\backend
python -m venv venv && venv\Scripts\activate
pip install -r requirements.txt
copy .env.example .env        # GEMINI_API_KEY 채우기
uvicorn main:app --reload --port 8000
```

배포: Railway(Root Directory=backend) — `d-ai-ly-production-826a.up.railway.app`.
환경변수: `GEMINI_API_KEY`(필수) · `BACKEND_API_KEY`(선택, x-api-key 인증 활성) ·
`RATE_LIMIT_RPM`(분당 한도) · `FIREBASE_CREDENTIALS_JSON`(FCM 발송) ·
`PUSH_DB_PATH`(푸시 토큰 SQLite 위치, 미설정 시 Railway 볼륨 자동 감지).

## 테스트·측정

```powershell
python -m pytest tests/ -q               # 37종, API 키·네트워크 불필요
python scripts/eval_100.py               # 함수 선택 100케이스(키 필요)
python scripts/measure_coach.py          # COACH/넛지 지연·토큰·비용(키 필요)
python scripts/live_smoke.py             # 전체 엔드포인트 스모크(서버 기동 필요)
# 배포본 대상: BASE_URL=https://... python scripts/live_smoke.py
```

## 설계 메모

- `functions.py` 가 9개 함수 스키마의 단일 진실 — 앱·파인튜닝 Tool 정의가 이를 따른다.
- Gemini 변환 함정: strict/additionalProperties 미사용, 정수 enum 금지(0/1 은 description),
  array 는 items 지정.
- flash-lite 과부하(503) 대비 `services/gemini_retry.py` 가 flash 즉시 폴백(전 LLM 경로 공용).
- PII(이름·전화)는 서버에서 정규식 마스킹 후 LLM 호출, 함수 인자·메시지 복원(요청 단위 격리).
- 정기 수입/지출은 앱의 recurrence_log 원장이 담당(백엔드는 hint 만 추출).

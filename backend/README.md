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

## 접근 통제 — 공유 API 키의 한계와 한도 분배

`BACKEND_API_KEY`(x-api-key)는 앱에 `--dart-define` 으로 박히므로 **APK 에서 추출
가능**하고, 전 사용자가 같은 값을 쓴다. 즉 이 키는 '우연한 접근'을 막을 뿐 신원 증명이
아니다. 이 사실이 만드는 실제 문제는 한도다 — 키를 기준으로 분당 한도를 세면 한 명이
전체 한도를 소진해 나머지 사용자가 429 를 맞는다.

그래서 `core/rate_limit.py` 는 **x-install-id > x-api-key > IP** 순으로 클라이언트를
식별한다. install-id 는 앱이 최초 실행 때 만들어 보관하는 난수 16바이트로(기기
식별자·광고 ID 가 아니다), 서버는 한도 계산에만 쓰고 저장하지 않는다.

**한계(정직 기록)**: install-id 는 클라이언트가 보내는 값이라 위조 가능하다. 정상
클라이언트 사이의 공정 분배와 우발적 독점을 막는 장치이지, 작정한 공격자를 막는 인증이
아니다. 그 방어에는 서버 발급 토큰이나 Play Integrity 계층이 필요하다 — 학기 범위 밖으로
두되, 보고서 NFR 에는 이 한계를 그대로 적는다.

부수 정리: `_hits` 는 만료 항목을 주기적으로 걷어내고 상한(1만 키)을 지킨다(장기 구동
메모리 누수 차단). API 키 비교는 `secrets.compare_digest` 로 상수 시간 처리.

## 채점기 감사 (audit_eval100.py)

파인튜닝 쪽에서 '90.9%' 가 모델 성능이 아니라 **채점기 천장**이었던 사건을 겪어, 같은
점검을 백엔드 대표 수치에도 돌렸다. 커밋된 결과 로그를 재채점하므로 API 키가 필요 없다.

- **구조적 천장 0건** — 이 채점기는 required 를 그대로 내면 항상 통과한다(파인튜닝 채점기는
  정답을 내도 탈락하는 행이 15개 있었다).
- **재현성 5/5** — 커밋된 5개 모델 로그 전부, 지금 규칙으로 재채점하면 인쇄된 요약과 일치.
- **엄격도 비용 0건** — '여분 호출을 눈감아 주면' 점수가 오르는 케이스가 **어느 로그에도
  없다**. 즉 채택 모델(3.5-flash-lite)의 실패 3건은 전부 기대 함수 자체를 못 맞힌
  진짜 오답이다. 08-11 기록의 "실패 9건 중 5건이 부가 함수 감점"은 결과가 보존되지 않은
  구 2.5-flash-lite 실행분이며, **현행 수치에는 해당하지 않는다.**

결과: `scripts/results/audit_eval100.txt`.

## 테스트·측정

```powershell
python -m pytest tests/ -q               # 54종, API 키·네트워크 불필요
python scripts/audit_eval100.py          # 채점기 감사(키 불필요)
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

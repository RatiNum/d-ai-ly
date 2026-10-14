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
환경변수(전체 목록·설명은 `.env.example`): `GEMINI_API_KEY`(필수) ·
`BACKEND_API_KEY`(x-api-key 인증) · `ADMIN_TOKEN`(/ops) · `RATE_LIMIT_RPM` ·
`FIREBASE_CREDENTIALS_JSON`(FCM) · `PUSH_ADMIN_KEY`(/push/send, 미설정이면 발송 꺼짐) · `GEMINI_MODEL`/`GEMINI_FALLBACK_MODEL`(라우팅 오버라이드) · `LLM_ATTEMPT_TIMEOUT_SECONDS`(시도별 상한, 기본 15초) ·
`FEATURE_GATES_DISABLED`(게이트 킬스위치) · SQLite 3종 `USAGE_DB_PATH`/`AUTH_DB_PATH`/
`PUSH_DB_PATH`(미설정 시 Railway 볼륨 자동 감지 — auth.db 도 볼륨 대상).

## 접근 통제 — 공유 API 키의 한계와 한도 분배

`BACKEND_API_KEY`(x-api-key)는 앱에 `--dart-define` 으로 박히므로 **APK 에서 추출
가능**하고, 전 사용자가 같은 값을 쓴다. 즉 이 키는 '우연한 접근'을 막을 뿐 신원 증명이
아니다. 이 사실이 만드는 실제 문제는 한도다 — 키를 기준으로 분당 한도를 세면 한 명이
전체 한도를 소진해 나머지 사용자가 429 를 맞는다.

그래서 `core/rate_limit.py` 는 **x-install-id > x-api-key > IP** 순으로 분배 키를
고르고, **그와 별개로 IP 버킷(한도 ×20)을 항상 병행 집계**한다 — 분배 키는
클라이언트가 보내는 값이라 헤더를 매번 바꾸면 새 버킷을 얻는데, IP 버킷이 그
우회를 막는다. install-id 는 앱이 최초 실행 때 만들어 보관하는 난수 16바이트로(기기
식별자·광고 ID 가 아니다), 서버는 한도 계산에만 쓰고 저장하지 않는다.

**한계(정직 기록)**: install-id 는 클라이언트가 보내는 값이라 위조 가능하다. 정상
클라이언트 사이의 공정 분배와 우발적 독점을 막는 장치이지, 작정한 공격자를 막는 인증이
아니다. 그 방어에는 서버 발급 토큰이나 Play Integrity 계층이 필요하다 — 학기 범위 밖으로
두되, 보고서 NFR 에는 이 한계를 그대로 적는다.

부수 정리: `_hits` 는 만료 항목을 주기적으로 걷어내고 상한(1만 키)을 지킨다(장기 구동
메모리 누수 차단). API 키 비교는 `secrets.compare_digest` 로 상수 시간 처리.

IP 는 직접 접속한 상대 주소다. `X-Forwarded-For` 는 클라이언트도 쓸 수 있으므로, 상대가
`TRUSTED_PROXY_IPS`(IP·CIDR 목록)에 든 프록시일 때만 읽고 오른쪽부터 믿을 프록시를
건너뛴 첫 주소를 쓴다. uvicorn 의 헤더 해석은 Procfile 에서 끈다(`--no-proxy-headers`).
Railway 에서 실 클라이언트 IP 버킷이 필요하면 에지 프록시 주소 대역을 이 변수에 넣는다 —
미설정이면 IP 버킷은 전 사용자 공용(분당 한도 ×20)이 된다.

## 기능 게이트 (요금제별 접근 제어)

`core/feature_gate.py` + `config/feature_gates.json`. `if premium` 이 코드 곳곳에
흩어지면 요금제 변경이 전면 수정이 되므로 판정을 `check_access()` 하나로 모았다.

- **게이트 두 종류** — 기능 게이트(`enabled`: 플랜에서 기능 자체가 잠김)와
  사용량 게이트(`per_day`/`per_month`: 상한 초과). 카운터는 usage_metering 을
  읽는다 — 계량 feature 키와 게이트 feature 키가 같은 이름 공간인 이유다.
- **상한 값은 설정에** 있다. 2026-09-05 초기값(free): parse 100/일·1500/월,
  decompose·reschedule 10/일·60/월, ocr 20/일·200/월, nudge 무제한 — 근거는 설정
  파일 주석(운영 실측 단가 기준 free 1인 최악 월 약 \$1.2). 운영 데이터가 쌓이면
  **JSON 숫자만** 바꾼다(테스트도 설정을 읽는다).
- **fail-open**: 설정에 없는 기능·깨진 plan 값은 허용한다. 게이트 설정 누락으로
  정상 기능이 잠기는 사고가, 미등록 기능이 잠깐 무제한인 것보다 나쁘다(계량은
  어차피 남아 누락을 나중에 발견한다).
- **활성 상태(2026-09-05)** — LLM 을 부르는 5개 엔드포인트(`/parse` ·
  `/coach/decompose` · `/coach/reschedule` · `/nudge/generate` · `/ocr/parse`)에
  `dependencies=[Depends(enforce_gate("<feature>"))]` 로 걸려 있다. **엔드포인트**
  dependencies 인 이유: FastAPI 는 라우터 의존성을 먼저 실행하므로 그래야
  `caller_dependency`·`optional_user` 가 주체·플랜을 확정한 뒤 판정된다.
  `tests/test_feature_gate.py` 의 배선 테스트가 (a) 게이트 feature 집합 =
  model_routing feature 집합 (b) 순서 (c) 실제 앱에서 402·미계량·premium 통과를 고정한다.
- **BYOK**: `x-llm-api-key` 가 실린 요청은 `byok_bypasses_usage_limits: true`(기본)일 때
  사용량 게이트를 건너뛴다 — 비용이 우리 것이 아니다. 기능 게이트(`enabled=false`)는
  BYOK 여도 적용된다(상품 구분이지 원가가 아님).
- **거부는 계량되지 않는다** — 의존성에서 402 가 나면 핸들러(→ `call_llm`)에 닿지
  않으므로 카운터는 성공한 호출만 센다. `x-install-id` 없는 요청은 'anonymous'
  한 버킷을 공유한다(정상 앱은 항상 보낸다).

### 거부 응답 (앱 계약)

Deny 는 HTTP **402** 로 나가고 본문은 앱이 그대로 렌더링할 수 있는 구조다:

```json
{ "detail": { "error_code": "GATE_DENIED", "reason": "limit_daily",
              "remaining": 0, "resets_at": "2026-08-16T00:00:00+00:00" } }
```

reason 별 앱 처리(Flutter 가이드):
- `feature_locked` — 업그레이드 유도 지점. resets_at 이 null 이다(기다려도 안 풀림).
- `limit_daily` / `limit_monthly` — "오늘 사용량을 다 썼어요 · {시각} 초기화" 스낵.
  DioException 의 `response.statusCode == 402` 분기에서 detail 을 파싱한다.
  Allow 경로에도 `remaining_today` 가 있으므로 잔여 횟수 UI 를 미리 그릴 수 있다.
- 비로그인 사용량은 install 기준이라 **재설치로 초기화된다** — 위조 가능한 식별자의
  한계. 엄격한 상한이 필요하면 로그인을 요구하는 것이 정공법이다.

## 계정 (소셜 로그인 — Google·Apple)

`core/auth.py` + `routers/account.py`. **로그인은 선택이다** — 이 앱은 로컬 우선이라
로그인 없이 전 기능이 돌고, 로그인이 여는 것은 서버 측 부가 기능(프리미엄 게이트·
동의 기반 동기화)뿐이다.

### 왜 Firebase Auth 인가

이 프로젝트는 이미 Firebase 에 묶여 있다(FCM — firebase-admin 설치·자격증명 배포
완료). 앱이 Firebase SDK 로 로그인해 **ID 토큰**을 `Authorization: Bearer` 로 보내면
서버는 firebase-admin 으로 서명을 검증한다 — 비밀번호·세션 저장이 서버에 없다.
Apple 심사 지침 4.8(타사 로그인을 넣으면 Apple 로그인 필수)도 같은 경로로 해결된다.

### 신원의 두 층위

| 헤더 | 정체 | 용도 |
| --- | --- | --- |
| `x-install-id` | 설치 난수 · 익명 · **위조 가능** | 한도 분배 · 기본 계량 |
| `Authorization: Bearer <ID토큰>` | 서명 검증된 계정 | 과금 · 프리미엄 게이트 |

로그인하면 `optional_user` 의존성이 계량 주체를 `subject_type='user'` 로 승격하고,
그 기기의 install_id 를 계정에 연결해 **과거 익명 사용량을 계정으로 이전**한다
(usage_metering 모듈 주석에 예고돼 있던 마이그레이션). 같은 설치는 먼저 연결한
계정이 소유한다.

### 계약 (테스트가 고정)

- plan 은 재로그인해도 리셋되지 않는다 — 덮어쓰면 결제가 무의미하다.
- Apple 재로그인의 숨긴 이메일(NULL)이 저장된 이메일을 지우지 않는다.
- 잘못된 토큰은 optional 경로에서 '익명'이지 에러가 아니다 / require 경로에선 401.
- 계정 삭제(DELETE /account)는 users·연결만 지운다. **사용량 원장은 남긴다** —
  비용 회계 기록이고, uid 외의 개인 정보는 그 테이블에 애초에 없다.
- users/auth.db 도 Railway 볼륨 대상이다(없으면 재배포 때 요금제 정보가 날아간다).

### 남은 수동 작업 (Firebase 콘솔·Xcode)

1. **콘솔에서 provider 켜기** — Authentication > Sign-in method 에서 Google·Apple.
2. **Android: SHA-1 등록** — Google 로그인은 서명 지문 없이 동작하지 않는다.
   `cd android && ./gradlew signingReport` 로 얻은 SHA-1 을 콘솔 앱 설정에 추가하고
   google-services.json 재다운로드.
3. **iOS: plist 재다운로드** — 현재 GoogleService-Info.plist 에 CLIENT_ID /
   REVERSED_CLIENT_ID 가 **없다**(Google provider 를 켜기 전에 받은 파일).
   재다운로드 후 `python tool/gen_firebase_options.py` 재실행 + Info.plist 의
   CFBundleURLTypes 에 REVERSED_CLIENT_ID 추가.
4. **iOS: Sign in with Apple capability** — Xcode > Signing & Capabilities 에서 추가
   (유료 Developer Program 필요).

## 사용량 계량 · 모델 라우팅 (수익 구조 대비)

가격도 무료 상한도 **어떤 기능이 얼마를 먹는지** 모르면 정할 수 없다. 나중에 붙이기
가장 번거로운 부분이라 먼저 넣었다. 가격 책정·결제 연동은 이번 범위가 아니다.

### 단 하나의 관문 — `services/llm_call.py`

모든 LLM 호출이 `call_llm()` 을 지난다. 계량·라우팅·폴백·BYOK 가 전부 여기 모여 있고,
**호출부는 계량을 직접 부르지 않는다** — 새 기능을 만들면서 기록을 빠뜨리면 그 기능만
비용 집계에서 증발하고 그 사실은 아무도 모른다. 과거의 위임 모듈 `gemini_retry`
(`generate_with_retry`)는 제거됐고, 4개 서비스가 `call_llm(feature=...)` 을 직접 부른다.

### 계량 (`core/usage_metering.py`)

호출 1건 = 1행. 실패도 남긴다(재시도는 토큰을 쓰고, '어떤 기능이 얼마나 깨지는지'는
가격만큼 중요하다). 반대로 **계량 실패는 절대 호출을 실패시키지 않는다.**

- **`user_id` 가 아니라 `subject_type`+`subject_id` 인 이유**: 이 백엔드에는 아직
  유저 개념이 없다(인증·계정 테이블 없음). 클라이언트를 구분하는 값은 `x-install-id`
  뿐이고 그건 **위조 가능**하다. 컬럼만 `user_id` 로 두면 실제로는 설치별 집계인데
  유저별로 보이고, 가격 정책을 얹는 순간 잘못된 근거가 된다. 계정 도입 시
  `subject_type='user'` 로 바꾸면 스키마·집계 쿼리는 그대로 쓴다(마이그레이션 SQL 은
  모듈 주석에).
- **단가 미등록은 0 이 아니라 NULL**. 0 은 '공짜로 썼다'는 거짓 집계가 되고 단가를
  빠뜨린 사실이 묻힌다. 집계 쿼리는 `unpriced_calls` 로 그 혼입을 함께 보여 준다.
- **BYOK 호출은 비용 NULL** — 사용량은 세되 우리 원가가 아니다.

```python
from core import usage_metering
usage_metering.usage_by_subject("day")     # 주체별 일 사용량
usage_metering.usage_by_subject("month", subject_id="설치ID")
usage_metering.cost_by_feature("month")    # 기능별 비용 — '무엇이 돈을 먹는가'
usage_metering.count_in_period(            # 사용량 게이트가 쓸 카운터(성공만)
    subject_type="install", subject_id="...", feature="parse", period="day")
```

> ⚠️ **볼륨을 붙이지 않으면 재배포마다 초기화된다.** push_tokens 와 같은 SQLite 파일
> (`RAILWAY_VOLUME_MOUNT_PATH`)이다. 사용량은 누적이 곧 가치라 가격 산정 근거로 쓰려면
> 볼륨 부착이 **선행**돼야 한다.
>
> **부착 후 검증**: Railway Variables 에 `ADMIN_TOKEN` 설정 →
> `BASE_URL=... ADMIN_TOKEN=... BACKEND_API_KEY=... python scripts/check_volume.py`
> (마운트 확인 + /parse 1회로 계량 마커 적재) → 대시보드에서 수동 Redeploy →
> `--after-redeploy` 로 재실행(기존 행이 살아남았는지 `survived_restart` 판정).
> 원격 확인 표면은 `GET /ops/usage` — 앱 API 키와 분리된 `ADMIN_TOKEN` 으로 보호되고
> **미설정이면 404**(운영 데이터 표면은 fail-closed), subject_id 는 뒤 4자만 노출한다.

### 라우팅 (`config/model_routing.json` · `services/model_routing.py`)

기능 → 모델 체인과 모델별 단가를 설정으로 뺐다. 코드 수정 없이 갈아탄다.

- `chain` 은 **시도 순서 그 자체**다. 같은 모델이 두 번 나오면 한 번 더 시도한다는
  뜻(503 과부하는 잠깐 뒤 회복되는 경우가 많다). 시도 사이 0.4초씩 늘어나는 백오프.
- 우선순위: **환경변수 > features[기능].chain > default.chain**. 환경변수를 위에 둔
  이유는 장애 때 **재배포 없이** 되돌릴 수단이 필요해서다.
- `estimated_cost` 는 이 설정의 단가로 계산된다 — 단가를 고치면 이후 집계에 반영된다
  (과거 행은 그대로다. 기록 시점의 원가가 사실이므로 소급하지 않는다).

### BYOK 대비

앱이 요청 헤더 `x-llm-api-key` 로 유저 키를 보내면(앱 API 키 `x-api-key` 와 이름을
확실히 구분) `byok_dependency` 가 ContextVar 에 싣고, `call_llm` 이 그 키로 클라이언트를
만든다 — 우선순위 **유저 키 > 주입된 client > 서버 키**. 서버는 키를 저장하지 않는다
(저장 주체는 기기 Keychain/Keystore). 계량은 남되 비용은 NULL. 클라이언트는 키별로
캐시(상한 256). 앱 UI 는 아직 없다. 사용량 게이트는 BYOK 요청을 건너뛴다(기능 게이트
섹션 참조 — 설정 `byok_bypasses_usage_limits`).
(구조 재검토 이전엔 `client` 인자가 최우선이라 이 경로가 도달 불가능했다.)

## PII 마스킹 — 커버리지와 **과마스킹**의 균형

`services/pii_masking.py` 는 이메일·주민번호·카드번호·전화(하이픈/압축)·이름
(호칭형 `민수님`, 인칭 조사형 `민수한테`)을 가린다. 조사형은 lookahead 로 조사를
남겨 `[NAME_1]한테` 처럼 문장 구조를 보존한다.

**넓히지 않은 이유가 더 중요하다.** 이 앱 입력에는 가맹점·카테고리·날짜·금액이 섞여
있고 그것들은 LLM 이 함수 인자를 채우는 데 필요하다.
- `에서`·`이/가` 같은 일반 조사를 이름 패턴에 넣으면 `스타벅스에서` 의 가맹점이 지워져
  분류가 무너진다 → 인칭 조사(`한테`·`에게`·`께서`·`께`)만 본다.
- 일반 계좌번호는 은행마다 형식이 달라 포괄 패턴(`\d{2,6}-\d{2,6}-\d{2,8}`)을 쓰게
  되는데, 이 패턴은 **`2026-08-15` 같은 날짜를 그대로 삼킨다**. 일정 앱에서 날짜가
  마스킹되면 기능이 죽으므로 제외했다(NFR 한계로 기록).

`tests/test_pii.py` 는 미탐(개인정보 누출)과 **과마스킹(기능 파괴)** 을 같은 무게로
검증한다 — 가맹점·카테고리·날짜가 살아남는지 확인하는 테스트가 함께 있다.
복원은 긴 키부터 치환한다(`[NAME_1]` 을 먼저 넣으면 `[NAME_10]` 이 깨진다 — 이름 10개
이상일 때 발생하던 잠재 버그).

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

채택 모델의 실패 3건은 전부 라벨 판정이 갈릴 수 있는 케이스라 `eval_cases_100.json`
해당 항목에 `note` 로 근거를 적어 두었다(발표 질의응답 대비). 가장 논쟁적인 것은
"모레 오후 2시에 팀 회의 있는 거 까먹지 않게 해줘" — `allow` 에 `add_calendar` 를
넣으면 통과하지만 '알림을 안 걸어도 통과'가 되어 지표가 느슨해지므로 엄격 라벨을
유지했다. **수치를 올리려 라벨을 고치지 않는다**는 것이 원칙이다.

## 테스트·측정

```powershell
python -m pytest tests/ -q               # 172 passed(2026-10-05), API 키·네트워크 불필요
python scripts/audit_eval100.py          # 채점기 감사(키 불필요)
python scripts/eval_100.py               # 함수 선택 130케이스: 기존 100 + 사진·일기 30(키 필요, --only 100 · --only ext)
python scripts/measure_coach.py          # COACH/넛지 지연·토큰·비용(키 필요)
python scripts/live_smoke.py             # 전체 엔드포인트 스모크(서버 기동 필요)
# 배포본 대상: BASE_URL=https://... python scripts/live_smoke.py
```

## 설계 메모

- `functions.py` 가 9개 함수 스키마의 단일 진실 — 앱·파인튜닝 Tool 정의가 이를 따른다.
- Gemini 변환 함정: strict/additionalProperties 미사용, 정수 enum 금지(0/1 은 description),
  array 는 items 지정.
- flash-lite 과부하(503) 대비 `services/llm_call.py` 가 config 라우팅 체인을 따라 flash 즉시 폴백(전 LLM 경로 공용).
- PII(이름·전화)는 서버에서 정규식 마스킹 후 LLM 호출, 함수 인자·메시지 복원(요청 단위 격리).
- 정기 수입/지출은 앱의 recurrence_log 원장이 담당(백엔드는 hint 만 추출).

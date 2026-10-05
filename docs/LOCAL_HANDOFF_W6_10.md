# 로컬 세션 인계 지시 — 6~10주차 마무리

클라우드 세션이 할 수 없는 일(키·실기·화면 조작이 필요한 일)을 로컬 Claude Code 세션에 맡기기
위한 지시 문서다. 범위를 A~F 로 나눴다. 세션 하나에 범위 하나만 준다. 범위마다 사람이 미리
해 둘 일, 세션이 실행할 절차, 통과 기준, 실패했을 때 고칠 곳, 결과를 적을 곳, 커밋을 적었다.
맨 끝에 범위별로 세션에 붙여 넣을 시작 문장이 있다.

| 범위 | 내용 | 필요한 것 | 사람 손 | 순서 |
|------|------|-----------|---------|------|
| A | 회귀 + 130케이스(결정 2·3 반영본) + 50문장 D-AI-LY 열 재비교 | 맥북, GEMINI_API_KEY, 오프라인 모델 설치 | 없음 | 먼저 |
| B | 배포 기능 확인 + 재배포 지속성 + 부하 + 사용량 스냅샷 | Railway 접근, BACKEND_API_KEY, ADMIN_TOKEN | 배포 확인·Redeploy 1회 | A 뒤 |
| C | 새 화면·알림 실기 확인(알림·입력 규칙·뷰·회고·동기화, 로컬 백엔드) | 맥북, backend/.env 의 GEMINI_API_KEY | 화면 조작 약 40분 | 아무 때나 |
| D | Windows 빌드·실기 확인(OCR·토스트·Hello·캡처 방지·창 크기, 모델 판정 재료) | x64 Windows 노트북, VS 2022, BACKEND_API_KEY | 세팅 1~2시간 + 확인 약 40분 | 끝남(10-03, 빌드 통과·1항목 확인 뒤 모바일 전용 결정으로 중단) |
| E | 온디바이스 실측·q8 확정(Android 기준). 10-05 맥 참고 열은 끝남 | Android 실기, USB 데이터 케이블, Android SDK(Android Studio). 키 불필요 | SDK 첫 설치 30~60분 + 폰 연결·화면 켜 두기 약 40분 | 아무 때나 |
| F | (A 에 합침) 결정 반영 재평가 | — | — | — |

CI 는 범위에 없다. GitHub 결제 문제로 멈춰 있어 담당자가 계정 설정에서 풀어야 한다
(DECISIONS_W6_10.md 1번).

## 모든 범위 공통 규칙

- 이 문서의 해당 범위만 한다. 보고서·Notion·새 기능·다른 범위는 건드리지 않는다.
- 평가 기대값(eval_cases_*.json, compare_50.json)은 고치지 않는다. 기대값이 틀렸다고 보이면
  멈추고 담당자에게 묻는다.
- `dart format` 은 바꾼 파일에만 건다. 저장소 전체에 걸면 무관한 파일 수십 개가 바뀐다.
- 커밋 전 `git checkout app/pubspec.lock` 으로 잠금 파일의 로컬 변경을 되돌린다. 단, 이번에
  의존성을 일부러 바꿨다면 예외다.
- 커밋 제목·본문·코드·문서에 AI 어시스턴트의 모델명을 쓰지 않는다. 하네스가 붙이는 트레일러는
  그대로 둔다.
- 결과 파일과 고친 코드는 `main-7mgmo9` 에 커밋·푸시한다. 결과를 적는 문서는 서술형으로,
  굵은 글씨 없이 쓴다.
- 실험으로 만든 일정·지출·기분 기록은 확인 뒤 지운다.

## 0. 준비 (모든 범위 첫 단계)

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
cd backend && source venv/bin/activate && pip install -r requirements.txt
cd ../app && flutter pub get
```

이번 주에 pytest 가 9.0.3 으로, 알림 플러그인(flutter_local_notifications)이 19.5 로 올라갔다.
위 두 설치를 건너뛰면 테스트나 빌드가 옛 버전으로 돈다. 맥 빌드는 첫 실행 때 `pod install` 이
알림 플러그인을 새로 받으므로 평소보다 오래 걸린다.

`backend/.env` 에 `FEATURE_GATES_DISABLED=1` 이 남아 있으면 지운다. 5주차 실험 때 넣은 값이다.
켜 둔 채로는 게이트 테스트가 실패하고 로컬 서버가 상한 없이 돈다. 평가를 하루에 여러 번 돌려
parse 일 상한(100)에 걸릴 때만 그 명령 앞에 `FEATURE_GATES_DISABLED=1` 을 붙여 일회성으로 쓴다.

---

## 범위 A. 회귀 + 130케이스 기준선 + 50문장 재비교

목표. 6~10주차 변경(스레드풀, 회고·동기화 라우트, 의존성 갱신, Windows 채널)과 10-02 결정
반영(일정 알림, 프롬프트 규칙 두 줄, #97 정답 변경)이 기존 동작을 깨지 않았는지 확인한다.

사람이 미리 할 일. `backend/.env` 에 GEMINI_API_KEY. 맥 앱에 오프라인 모델 설치(설정 > 오프라인
AI 모델, 289MB).

A-1. 테스트

```bash
cd ~/d-ai-ly/app && flutter analyze && flutter test
cd ../backend && source venv/bin/activate && python -m pytest -q
cd .. && python3 finetune/parity_golden.py --check
```

통과 기준. analyze 문제 0, flutter test 361 이상 전부 통과, pytest 164 이상 전부 통과, parity
"OK: 골든 최신". 실패하면 실패한 테스트 파일을 열어 원인을 고친다. 6~10주차 파일(view_*, weekly_report*,
insights_uploader, windows_config, platform_caps, test_insights, test_threadpool)이 실패하면
그 기능 코드를 의심한다. 그 밖의 테스트가 실패하면 의존성 갱신(알림 플러그인 19.5, pytest 9)을
먼저 의심한다.

A-2. 130케이스

```bash
cd ~/d-ai-ly/backend && source venv/bin/activate
D=$(date +%F)
python scripts/eval_100.py | tee scripts/results/eval130_$D.txt
```

429 가 나면 `EVAL_DELAY_MS=4000` 을 앞에 붙인다. 목표는 130/130 이고, 통과 기준은 127/130
이상이면서 아래 두 가지를 모두 지키는 것이다.

- 10-02 결정으로 바뀐 두 문장이 통과하는지 본다. #97 "까먹지 않게"는 정답이 add_calendar +
  alarm_yn=1 로 바뀌었고, #93 "목표 + 오늘 분 완료"는 프롬프트에 규칙이 생겼다. 둘 중 실패한
  것이 있으면 출력의 '실패' 목록에 나온 실제 호출을 그대로 보고한다. 프롬프트는 고치지 않는다.
- 규칙 때문에 다른 문장이 무너지지 않았는지 본다. set_alarm 이 정답인 12문장(#4·5·31~38 등),
  "일정 + 알람" 문장(#19·28~30·89·92), create_goal 문장(#12~14·51~60·99)을 특히 본다.

이 세 묶음에서 새 실패가 나오면 같은 명령을 한 번 더 돌린다. 그래도 실패하면 프롬프트 규칙의
부작용이다. 멈추고 보고한다. 그 밖의 문장이 새로 실패하면 출력 끝 '실패' 목록을
보고, 같은 명령을 한 번 더 돌려 재현되는지 본다(모델 응답이 가끔 흔들린다). 두 번 다 실패하면
원인을 찾는다. 일기 문장이면 `backend/services/llm_service.py` 의 DIARY_RULES, 사진 문장이면
`backend/services/ocr_service.py` 의 SCHEDULE_SYSTEM 이 고칠 곳이다.

A-3. 50문장 D-AI-LY 두 열

COMPARE_HANDOFF.md 의 '실행 절차' 2·3·5·6단계만 한다(로컬 백엔드 → 통합 테스트 → 채점 → 결과
보존). Gemini 단독 열(4단계)과 상대 앱 열은 다시 돌리지 않는다. 결과 파일 이름에 날짜가 붙으므로
기존 결과를 덮지 않는다.

통과 기준. 온라인 50/50, 오프라인 50/50(4·5차 결과). 떨어진 문장이 있으면 compare_50.md 에는
쓰지 말고 차이를 보고한다. 앱 해석 규칙은 고치지 않는다.

A-4. 기록과 커밋

- `docs/WEEK6_10_HANDOFF.md` 1절 표 아래에 "로컬 회귀(날짜)" 한 단락: 테스트 수, 130케이스 점수,
  50문장 두 열 점수, 새로 실패한 문장.
- 커밋 제목 예: "6~10주차 로컬 회귀: 130케이스 127/130, 50문장 온라인·오프라인 50/50".

## 범위 B. 배포 확인 + 부하 측정 + 사용량 스냅샷

목표. Railway 배포본이 6~10주차와 10-03 결정까지 반영한 코드인지 기능으로 확인하고, 새 저장소
(insights.db)와 사용량 원장(usage.db)이 볼륨에 있어 재배포를 살아남는지, 스레드풀 변경 뒤 동시
요청을 견디는지 본다. 이 확인은 사용자 머신에서 한다. 클라우드 세션은 railway.app 으로 나가는
요청이 막혀 있다.

전체 비용은 약 0.004달러다(/parse 4회, 회고 3회). 순서는 B-1 → B-2 → B-3(재배포 1회) → B-4 →
B-5 → B-6 이다. 한 단계가 실패하면 다음으로 넘어가지 말고 아래 '실패 대응'을 본다.

### 사람이 미리 할 일

1. Railway 대시보드에서 백엔드 서비스의 Settings > Source 를 보고, 배포 브랜치가 `main-7mgmo9`
   이고 루트 디렉터리가 `backend` 인지 확인한다. Deployments 탭의 최근 배포 커밋이
   `git log -1 --format=%h origin/main-7mgmo9` 와 같은지 본다. 다르면 Deploy 를 눌러 최신으로
   올린다.
2. 같은 서비스의 Variables 를 확인한다.
   - 있어야 하는 것: GEMINI_API_KEY, BACKEND_API_KEY, ADMIN_TOKEN
   - 없어야 하는 것: FEATURE_GATES_DISABLED(있으면 지우거나 0). 켜져 있으면 B-1 의 회고 상한
     확인이 실패하고 운영 서버가 상한 없이 돈다.
   - INSIGHTS_DB_PATH 는 없어도 된다. 없으면 볼륨 경로의 insights.db 를 쓴다.
3. 서비스에 볼륨이 붙어 있는지 Settings > Volumes 에서 본다.
4. 터미널에서 값을 화면에 남기지 않고 환경변수로 넣는다. 채팅에 값을 붙여 넣지 않는다.

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
cd backend && source venv/bin/activate && pip install -r requirements.txt
export BASE_URL=https://d-ai-ly-production-826a.up.railway.app   # 다른 주소면 그 값
read -rs BACKEND_API_KEY && export BACKEND_API_KEY   # 붙여 넣고 Enter(화면에 안 보임)
read -rs ADMIN_TOKEN && export ADMIN_TOKEN
```

`claude` 는 값을 넣은 이 터미널에서 실행한다. 그래야 세션이 환경변수를 물려받는다. 세션은 이
값을 출력하거나 파일·커밋에 쓰지 않는다. `env`·`set -x`·`echo $BACKEND_API_KEY` 를 쓰지 않는다.

### B-1. 새 기능이 배포됐는지

```bash
cd ~/d-ai-ly/backend
python scripts/deploy_check.py | tee /tmp/deploy_check_1.txt
```

스크립트가 배포본에 실제 요청을 보내 아래를 판정한다. 마지막 줄이 PASS 여야 한다.

| 줄 | 무엇을 보나 | 실패면 |
|----|-------------|--------|
| /health 200 | 서비스가 떠 있다 | 주소 오타, 서비스 중지 |
| 상대 시각 알람 | /parse 에 기기 시각(now)을 주면 "30분 뒤 알람"이 set_alarm 으로 나온다. 시각이 1분 어긋나면 ⚠️ 경고만 낸다 | 되묻기만 오면 옛 프롬프트(10-03 이전) 배포 |
| 반복 일정 | "매주 월요일 아침 9시 팀 회의"가 add_calendar repeat=weekly | repeat 칸이 없는 옛 functions.py |
| 날짜 있는 알람 | "면접 넣고 하루 전 저녁 8시에 알림"이 일정 + set_alarm(date 있음) | set_alarm.date 칸이 없는 옛 배포 |
| 회고 리포트 | 같은 설치 ID 로 네 번 보내 200·200·200·402 | 404 면 라우트 없음, 첫 호출 402 면 feature_gates.json 이 옛것(free 잠김) |
| 동기화 저장 | /insights/sync 1건 저장(B-3 재배포 확인용으로 남긴다) | 404 면 라우트 없음 |
| 설치 ID 없는 동기화 거부 | 헤더 없는 동기화는 저장하지 않는다 | 보안 점검 항목 회귀 |

설치 ID 는 `deploy-check-YYYYMMDD` 로 고정이다. 같은 날 다시 돌리면 회고 상한이 이미 차 있어
첫 호출부터 402 가 난다. 그때는 `--install-suffix -2` 를 붙인다.

모델 응답 값(알람 날짜·시각)은 앱의 보정 전 값이다. 그래서 날짜가 틀려도 실패로 보지 않고, 칸이
나오는지만 본다. 날짜 보정은 앱 테스트가 고정하고 있다.

### B-2. 볼륨과 사용량 계량

```bash
python scripts/check_volume.py | tee /tmp/check_volume_1.txt
```

`/ops/usage 200 · volume_mounted=True` 와 `계량 적재: N → N+1행` 이 나와야 한다. /parse 를 한 번 더
부른다(설치 ID volume-check).

### B-3. 재배포 뒤 지속성

Railway 대시보드에서 서비스를 수동 Redeploy 하고 배포가 끝날 때까지 기다린다(Deployments 탭이
Active). 그다음 두 스크립트를 2단계로 돌린다.

```bash
python scripts/check_volume.py --after-redeploy | tee /tmp/check_volume_2.txt
python scripts/deploy_check.py --after-redeploy | tee /tmp/deploy_check_2.txt
```

- check_volume: `survived_restart` 로 usage.db(사용량 원장)가 살아남았는지 본다.
- deploy_check: B-1 에서 남긴 동기화 1건을 지우면서 `deleted` 가 1 인지 본다. 1 이면
  insights.db 도 볼륨에 있고, 0 이면 컨테이너 디스크에 있어 재배포 때마다 사라진다.
- B-1 과 B-3 사이에 자정이 지났으면 B-1 출력 첫 줄의 설치 ID 를 `--install-id deploy-check-YYYYMMDD`
  로 넘긴다.

### B-4. 부하

```bash
python scripts/load_test.py --base $BASE_URL -n 300 -c 30 | tee /tmp/load_test.txt
```

LLM 을 부르지 않는 보호 경로(/health, /nudge/check)만 친다. 통과 기준은 오류 0, p95 1초 이내다.
요청마다 설치 ID 를 바꾸므로 설치당 분당 한도(120)에는 걸리지 않는다. IP 버킷(분당 2,400)이 남아
있어 300건이면 걸리지 않는다. 429 가 섞이면 한도이고 결함이 아니다(스크립트가 따로 센다). 첫
몇 건만 느리면 콜드 스타트다. 한 번 더 돌린다. 로컬 기준은 1200건·동시 100 에서 오류 0, p95 213ms
였다.

### B-5. 사용량 스냅샷(결정 8 사용량 상한 재조정의 재료)

B-4 가 끝나고 1분 기다린 뒤 시작한다. 아래 curl 은 설치 ID 헤더가 없어 IP 가 곧 분당 한도(120)의 키가
되는데, 직전 부하 300건이 같은 IP 버킷에 쌓여 있어 바로 부르면 429 가 난다(10-03 실측, 서버 결함
아님).

```bash
D=$(date +%F); mkdir -p ~/d-ai-ly/docs/experiments/ops
curl -s "$BASE_URL/ops/usage?period=day" -H "x-admin-token: $ADMIN_TOKEN" \
  > ~/d-ai-ly/docs/experiments/ops/usage_${D}_day.json
curl -s "$BASE_URL/ops/usage?period=month" -H "x-admin-token: $ADMIN_TOKEN" \
  > ~/d-ai-ly/docs/experiments/ops/usage_${D}_month.json
```

응답에는 키·토큰이 없다. 기능·모델별 횟수와 비용, 주체별 횟수만 있고, subject_id 는 서버가 뒤
4자만 남기고 가린다. 파일이 `{"detail"` 로 시작하면 ADMIN_TOKEN 이 틀린 것이다(B-2 가 통과했다면
생기지 않는다).

### B-6. 기록과 커밋

- `docs/SECURITY_REVIEW_W10.md` 1절 표의 부하 행 아래에 "부하(배포 서버, 날짜)" 행을 더한다
  (건수·동시·오류·p95). CI 행은 그대로 둔다.
- 같은 문서 1절 표에 "배포 기능 확인(deploy_check)" 행을 더한다. B-1·B-3 결과를 한 줄로 쓴다.
- `docs/WEEK6_10_HANDOFF.md` 2-3절 아래에 결과 한 단락(배포 커밋, 볼륨·지속성, 부하, 경고가
  있었으면 그 내용).
- `/tmp` 의 출력 파일은 커밋하지 않는다. 스냅샷 두 파일만 `docs/experiments/ops/` 에 커밋한다.
- 커밋 제목 예: "배포 확인: 새 기능 PASS, 재배포 지속성 OK, 부하 300건 오류 0 p95 ○○ms".

### 실패 대응

| 증상 | 원인 | 할 일 |
|------|------|-------|
| 연결 실패, /health 가 200 이 아님 | 주소 오타, 서비스 중지·빌드 실패 | Railway Deployments 의 빌드 로그를 담당자에게 보여 주고 멈춘다 |
| 401 | BACKEND_API_KEY 값이 서버와 다름 | 값을 다시 넣는다. 세 번 틀리면 멈춘다 |
| 회고 404·동기화 404·반복 일정·날짜 알람 실패 | 옛 커밋이 배포됨 | 사람이 미리 할 일 1 로 돌아가 배포 커밋을 확인 |
| 회고 첫 호출 402 | 같은 날 재실행이거나 feature_gates.json 이 옛것 | `--install-suffix` 로 다시. 그래도 402 면 옛 배포 |
| 회고 4회째가 200 | FEATURE_GATES_DISABLED 가 서버에 켜져 있음 | Variables 에서 지우고 재배포. 운영 상한이 꺼져 있던 것이라 담당자에게 알린다 |
| /parse 가 PARSE_FAILED | GEMINI_API_KEY 문제(만료·한도) | 담당자에게 알리고 멈춘다. 키를 바꾸는 일은 세션이 하지 않는다 |
| volume_mounted=False, survived_restart=false, deleted=0 | 볼륨이 없거나 경로가 볼륨 밖 | 멈추고 보고한다. 재배포 때마다 사용량 원장·동기화 사본이 사라지는 상태다 |
| 부하 p95 > 1초 | 콜드 스타트, 무료 플랜 자원 부족 | 한 번 더 돌린다. 두 번 다 넘으면 수치를 그대로 기록하고 보고한다 |

`deploy_check.py` 를 고칠 일이 생기면 고치고, 고친 이유를 커밋 본문에 적는다. 서버 코드
(routers·services·config)는 이 범위에서 고치지 않는다.

## 범위 C. 새 화면·알림 실기 확인 (사람이 조작, 세션이 기록)

목표. 6~10주차와 10-03 결정으로 바뀐 것이 실제 앱에서 보이고 울리는지 확인한다. 테스트는 계산과
배선을 고정했지만, 알림이 실제로 뜨는지·화면이 끊기지 않는지·서버에 무엇이 쌓이는지는 실기로만
볼 수 있다. 세션은 백엔드·앱 실행, 로그·DB 확인, 기록을 맡고, 화면 조작과 판정은 사람이 한다.

맥북 하나로 한다. 백엔드는 로컬로 띄운다. 로컬은 인증이 꺼져 있어 키를 넘길 필요가 없고(범위 B 의
환경변수 문제가 없다), 동기화 사본(insights.db)을 직접 열어 볼 수 있고, 사용량 상한이 새 usage.db 로
시작한다. 서버 코드는 범위 B 에서 확인한 배포본과 같다.

시간은 약 40분이다. 알림 확인은 몇 분씩 기다려야 하므로 C-2 에서 알림을 먼저 걸어 두고, 기다리는
동안 C-3·C-4 를 한다.

### 사람이 미리 할 일

1. `backend/.env` 에 GEMINI_API_KEY 가 있고 FEATURE_GATES_DISABLED 가 없는지(또는 0) 확인한다.
   켜져 있으면 C-5 의 회고 상한 확인이 안 된다.
2. 맥 시스템 설정 > 알림 에서 D-AI-LY(처음이면 앱 첫 실행 때 권한 창이 뜬다)를 허용하고, 집중
   모드를 끈다. 꺼져 있으면 C-2 의 알림 확인이 전부 실패로 보인다.
3. 이 맥의 앱 데이터가 시연용이라면, 시작 전에 설정 > 백업 으로 백업 파일을 하나 만들어 둔다.
   C 에서 만든 기록은 C-7 에서 지우지만, 실수로 다른 기록을 지웠을 때 되돌릴 수 있게 한다.

### C-1. 백엔드와 앱 띄우기 (세션)

```bash
cd ~/d-ai-ly/backend && source venv/bin/activate && \
  nohup uvicorn main:app --port 8000 > /tmp/backend_c.log 2>&1 &
curl -s --retry 10 --retry-connrefused --retry-delay 1 http://127.0.0.1:8000/health
cd ~/d-ai-ly/app && flutter run -d macos --dart-define=API_BASE=http://127.0.0.1:8000
```

`{"status":"ok"}` 뒤 앱 창이 뜨면 시작한다. 세션은 `flutter run` 의 로그(`/tmp/backend_c.log` 포함)를
보고 있다가 사람이 결과를 말하면 원인 확인에 쓴다. 표의 시각 HH:MM 은 세션이 지금 시각으로 계산해
사람에게 그대로 칠 문장을 알려 준다.

### C-2. 알림이 실제로 울리는지 (먼저 걸어 두기)

| # | 입력·조작 | 기대 | 결과 |
|---|-----------|------|------|
| 1 | 입력바: "3분 뒤에 알람 좀 부탁해" | 결과 카드에 알람 HH:MM(지금 + 3분). 3분 뒤 맥 알림 | |
| 2 | 입력바: "오늘 HH:MM 에 약 먹기 알람"(지금 + 5분, 세션이 시각을 알려 준다) | 날짜가 있는 한 번짜리 알람. 5분 뒤 알림 '약 먹기' | |
| 3 | 입력바: "HH:MM 에 회의 있는 거 까먹지 않게 해줘"(지금 + 37분) | 캘린더에 회의 일정 + 종 아이콘(별도 알람 없음). 7분 뒤 알림 "HH:MM 시작 · 30분 전 알림" | |
| 4 | 캘린더 + 버튼으로 일정 하나를 지금 + 38분에 만들고 알람 켜기 → 저장 직후 그 일정을 삭제 | 8분 뒤에도 이 일정의 알림이 오지 않음(삭제가 예약을 취소) | |

4 번은 3 번과 시각이 1분 차이라 두 알림을 구분할 수 있다. 3 번 알림이 오고 4 번 알림이 오지
않으면 둘 다 통과다.

### C-3. 입력 해석의 새 규칙 (C-2 를 기다리는 동안)

| # | 입력 | 기대 | 결과 |
|---|------|------|------|
| 5 | "매주 (오늘 요일) 저녁 9시 스터디 캘린더에 넣어줘" | 저장 직후 캘린더 주·목록 뷰에 오늘과 다음 주·다다음 주 같은 요일 21:00 스터디가 보인다(앱을 다시 켜지 않아도) | |
| 6 | "다음 주 화요일 저녁 7시 동창회 넣고 6시 반 알람도" | 동창회 일정 + 알람 18:30. 결과 카드나 로그에서 알람 날짜가 동창회 날(일주일 뒤가 아님) | |
| 7 | "방금 끝냈어! 완료 처리 부탁해" | "어떤 일을 끝내셨는지 알려주세요" 되묻기. 목표 탭의 완료 표시가 늘지 않음 | |
| 8 | "금요일 밤 열한시 반 야근 끝" | 가계부에 0원 지출이 생기지 않고, 금요일 23:30 '야근 끝' 일정 | |

6 번의 알람 날짜는 화면에 안 보일 수 있다. 세션이 `flutter run` 로그의 함수 호출(set_alarm 의
date)로 확인한다.

### C-4. 뷰 선택 (7주차)

| # | 확인 | 기대 | 결과 |
|---|------|------|------|
| 9 | 캘린더 상단 토글 → 주 | 월~일 시간 격자, 겹친 일정 나란히, 종일 줄, 좌우 스와이프로 한 주씩 | |
| 10 | 3일 → 목록 | 선택일부터 3일 격자 / 오늘부터 30일 날짜별 목록 | |
| 11 | 가계부 → 달력 → 지출 있는 날 탭 → 다시 탭 | 그날 내역이 열리고 닫힘 | |
| 12 | 카테고리 → 항목 탭 / 주간 | 그 카테고리 내역 / 주별 지출·건수·최다 카테고리 | |
| 13 | 앱을 끄고 다시 켜기(`flutter run` 에서 q 후 다시 실행) | 두 탭 모두 마지막에 고른 뷰로 열림 | |
| 14 | 뷰를 여러 번 오가기 | 끊김 없음. 세션이 DevTools 주소를 알려 주면 Performance 탭에서 전환 순간 프레임이 16ms 안쪽인지 한 번 본다(디버그 빌드라 참고값) | |

### C-5. 주간 회고 (9주차)

| # | 확인 | 기대 | 결과 |
|---|------|------|------|
| 15 | 홈 상단 회고 아이콘 → 이번 주 지금까지 보기(네 번) | 세 번까지는 모델 문장(숫자 칩 + 해석 + 다음 주 제안), 네 번째는 "기기에서 만든 기본 회고예요."(free 일 3회) | |
| 16 | 회고 문장의 숫자 | 화면 위 숫자 칩(지출·완료·기분·일정)에 없는 숫자가 문장에 없다 | |

### C-6. 동의 기반 동기화 (9주차)

| # | 확인 | 기대 | 결과 |
|---|------|------|------|
| 17 | 설정 > 상호작용 기록 서버 동기화 켜기 → 입력바에 아무 문장 3개 → 앱 다시 켜고 1분 대기 | 세션이 `sqlite3 ~/d-ai-ly/backend/insights.db "select client_id, occurred_hour, functions, topics, emotion from insight_events"` 로 행을 보여 준다. 동의 이후 문장만, 원문·금액·제목이 없다 | |
| 18 | 같은 토글 끄기 | 같은 쿼리가 0행 | |

데스크톱은 앱 실행 20초 뒤 첫 주기 작업이 돌고(메타 추출 → 업로드), 이후 6시간마다다. 그래서 앱을
다시 켜고 1분 기다린다. 동의 전에 친 문장(C-2·C-3)은 올라가지 않아야 한다.

### C-7. 정리와 기록 (세션)

- C 에서 만든 기록을 지운다. 회의(C-2 3), 스터디(C-3 5, 오늘 것과 펼쳐진 다음 회차 모두. 목록 뷰에서
  지운다), 동창회(6), 야근 끝(8). 알람은 울린 뒤 없어지는 한 번짜리라 남지 않는다. 동기화 토글은 C-6
  에서 껐는지 확인한다.
- 백엔드를 내린다: `pkill -f "uvicorn main:app --port 8000"`.
- 위 표 1~18 을 결과와 함께 `docs/WEEK6_10_HANDOFF.md` 2-4절 표 자리에 옮긴다. 실패가 있으면 증상,
  로그 한 줄, 스크린샷 경로를 적는다.
- 커밋 전 `git checkout app/pubspec.lock`. Xcode·CocoaPods 가 바꾼 macos/ios 설정 파일
  (xcconfig, project.pbxproj, Podfile.lock, swiftpm)은 커밋하지 않는다.
- 커밋 제목 예: "새 화면·알림 실기 확인: 18항목 중 ○개 통과".

### 실패 대응

| 증상 | 먼저 볼 곳 | 고칠 곳(원인이 분명할 때만, 고치기 전에 사람에게 묻는다) |
|------|------------|------|
| 알림이 하나도 안 옴 | 맥 알림 권한·집중 모드, 로그의 `scheduleOnce skipped`·`scheduleAlarmOnce skipped` | 권한 문제면 코드 수정 없음 |
| 1·2 번 알람 시각이 틀림 | 로그의 /parse 요청 body 에 now 가 있는지, 서버 응답의 time·date | `app/lib/core/services/api_service.dart`, `backend/services/llm_service.py` 규칙 |
| 3 번 알림 없음(일정은 생김) | 일정 알람 칸(alarm_yn), 로그 | `app/lib/features/calendar/data/calendar_reminders.dart`, `calendar_repository.dart` |
| 4 번 알림이 옴 | 삭제 경로가 취소를 부르는지 | `calendar_repository.dart` 의 deleteEvent |
| 5 번 다음 회차가 안 보임 | 서버 응답에 repeat=weekly 가 있는지 | 있으면 `function_dispatcher.dart` 의 반복 펼침, 없으면 프롬프트 |
| 6 번 알람 날짜가 일주일 뒤 | 앱 보정 뒤 값(로그의 최종 호출) | `backend_harmonizer.dart` |
| 7 번이 완료 처리됨, 8 번이 지출로 저장됨 | 서버 응답 원문 | `llm_service.py` 의 guard_task_hint, `backend_harmonizer.dart` 의 금액 없는 지출 |
| 뷰가 깨지거나 넘침 | 창 폭, 스크린샷 | `time_grid.dart`, `money_view_widgets.dart` |
| 회고 4회째도 모델 문장 | `/tmp/backend_c.log`, .env 의 FEATURE_GATES_DISABLED | 설정 문제면 코드 수정 없음 |
| 동기화 행이 안 생김 | 토글 켠 시각보다 뒤에 친 문장인지, 앱을 다시 켰는지, 백엔드 로그의 /insights/sync | `app/lib/features/insights/data/insights_uploader.dart` |

고쳤으면 `flutter analyze`, `flutter test`, `pytest -q` 를 통과시키고 같은 커밋에 넣는다.

## 범위 D. Windows 실기 확인

상태(2026-10-03): 끝남. 빌드는 통과했고 실기는 1번만 확인한 뒤 모바일 전용 결정으로 멈췄다
(DECISIONS_W6_10.md 12번, 결과는 WINDOWS_TARGET.md 끝). 다시 돌리지 않는다. 아래는 기록으로 남긴다.

목표. 8주차 Windows 대체 구현이 실제로 컴파일되고 돌아가는지 처음으로 확인한다. 대상은
러너 C++(`windows/runner/daily_channels.cpp`: Windows.Media.Ocr OCR, 캡처 방지, 창 크기),
토스트 알림(flutter_local_notifications 19.5), Windows Hello 잠금이다. 이 코드는 아직 어디서도
컴파일된 적이 없다. CI 의 windows 잡은 결제 문제로 멈춰 있었고, 지금은 main 푸시나 수동 실행에서만
돈다. 그래서 첫 빌드에서 오류가 나오는 것이 정상일 수 있다. 세션은 빌드 오류를 고치는 일까지 맡는다.

x64 Windows 10(2004 이상) 또는 11 노트북 한 대가 필요하다. 처음 세팅하면 설치까지 1~2시간, 확인은
약 40분 걸린다. 백엔드는 Railway 배포본(범위 B 에서 확인)을 쓴다.

### D-0. (선택) 노트북 없이 컴파일부터 보기

GitHub 결제가 풀렸다면, 노트북을 세팅하기 전에 CI 로 컴파일만 먼저 볼 수 있다. Actions 탭 > CI >
Run workflow > 브랜치 `main-7mgmo9`. windows 잡이 약 6분(과금 12분)이다. 빨간불이면 로그의 첫 오류를
D-2 대로 고쳐 두고 노트북으로 넘어간다. 결제가 아직이면 건너뛴다.

### 사람이 미리 할 일(노트북 세팅)

| # | 할 일 | 이유 |
|---|-------|------|
| 1 | Git for Windows, Flutter stable(3.44 이상) 설치, `flutter doctor` 에서 Windows 항목 ✓ | 빌드 도구 |
| 2 | Visual Studio 2022(Community 가능) "C++를 사용한 데스크톱 개발" 워크로드. 오른쪽 선택 항목의 Windows 11 SDK(또는 10 SDK 19041 이상)가 체크돼 있는지 확인 | 러너 C++ 와 C++/WinRT 헤더(SDK 안의 cppwinrt) |
| 3 | 설정 > 개인 정보 및 보안 > 개발자용 > 개발자 모드 켜기 | Flutter 플러그인이 심볼릭 링크를 만든다. 꺼져 있으면 `flutter pub get` 이 실패한다 |
| 4 | 설정 > 시간 및 언어 > 언어 및 지역 > 한국어 추가, 언어 옵션에서 "광학 문자 인식" 포함 | Windows.Media.Ocr 한국어. 없으면 OCR 이 OCR_LANGUAGE_MISSING |
| 5 | 설정 > 계정 > 로그인 옵션 > PIN(Windows Hello) 설정 | 앱 잠금 |
| 6 | 설정 > 시스템 > 알림 켜기, 방해 금지(집중 지원) 끄기 | 토스트 확인 |
| 7 | Claude Code 설치. 저장소를 받아 `main-7mgmo9` 로 체크아웃 | 세션을 이 노트북에서 연다 |
| 8 | 시험 사진을 바탕 화면에 복사: `docs\experiments\fixtures\receipts\*.jpg`, `timetable_grid_sample.jpg`, `poster_sample.png` | 파일 선택 대화상자로 넣는다 |

BACKEND_API_KEY 를 화면에 남기지 않고 넣은 뒤, 같은 PowerShell 창에서 `claude` 를 연다(범위 B 와 같은
이유로 세션은 다른 창의 환경변수를 못 본다).

```powershell
cd ~\d-ai-ly
git pull origin main-7mgmo9
$s = Read-Host -AsSecureString "BACKEND_API_KEY"
$env:BACKEND_API_KEY = [Runtime.InteropServices.Marshal]::PtrToStringAuto(
  [Runtime.InteropServices.Marshal]::SecureStringToBSTR($s))
claude
```

### D-1. 빌드

```powershell
cd ~\d-ai-ly\app
flutter pub get
flutter build windows --debug 2>&1 | Tee-Object $env:TEMP\win_build.txt
```

첫 빌드는 Firebase C++ SDK 와 알림 플러그인의 NuGet 패키지를 내려받아 10분 넘게 걸릴 수 있다.
`build\windows\x64\runner\Debug\daily_app.exe` 를 만들었다는 줄이 나오면 D-3 으로 간다.

### D-2. 빌드 오류 고치기(세션)

러너는 경고를 오류로 다룬다(/W4 /WX). 처음 나오는 오류 하나만 고치고 다시 빌드한다. 한 번에 여러 개를
고치면 어느 수정이 무엇을 풀었는지 모른다.

| 오류 | 원인 | 고칠 곳 |
|------|------|---------|
| C4244·C4267·C4245(형 변환) | `daily_channels.cpp` 의 double·int·uint32_t 변환 | 그 줄에 `static_cast<...>` |
| C4100(안 쓰는 인자)·C4189(안 쓰는 지역 변수) | 같은 파일 | 인자 이름을 지우거나 변수를 지운다 |
| `winrt/...h` 를 찾을 수 없음, C3861·C2039 로 winrt 이름 없음 | SDK 가 오래됐거나 빠짐 | VS Installer 에서 Windows 11 SDK 추가. 코드 수정 아님 |
| 특정 WinRT 멤버가 없음(예: `OrientedPixelWidth`) | SDK 버전 차이 | `PixelWidth()`·`PixelHeight()` 처럼 오래된 멤버로 바꾼다 |
| `windowsapp.lib` LNK 오류 | 링크 줄 | `windows/runner/CMakeLists.txt` 의 `target_link_libraries(... "windowsapp.lib")` |
| C4819(코드 페이지) | `/utf-8` 누락 | 같은 CMakeLists 의 `target_compile_options(... /utf-8)` |
| C2440 등 `std::get_if`·`EncodableValue` 관련 | Flutter 래퍼 API 차이 | 오류 문구대로 형을 맞춘다 |
| `<experimental/coroutine>` 정적 단언 | local_auth_windows 1.x | 루트 `windows/CMakeLists.txt` 의 `_SILENCE_EXPERIMENTAL_COROUTINE_DEPRECATION_WARNINGS` 정의가 있는지 |
| CMake 가 Firebase SDK 의 `cmake_minimum_required` 를 거부 | CMake 4 | 루트 CMakeLists 의 `CMAKE_POLICY_VERSION_MINIMUM 3.5` 가 있는지 |
| NuGet 을 찾을 수 없음 | 알림 플러그인 빌드가 NuGet 을 부른다 | nuget.org 에서 nuget.exe 를 받아 PATH 에 둔다. 코드 수정 아님 |
| 심볼릭 링크 권한 오류 | 개발자 모드 꺼짐 | 사람이 미리 할 일 3 |

고친 뒤 `flutter test test/windows_config_test.dart` 로 채널 이름 교차 검증이 통과하는지 본다. C++ 을 고쳤어도
Dart 쪽 채널 이름·메서드·상자 키(text·x·y·w·h)는 바꾸지 않는다(macOS 와 같은 계약).

### D-3. 실행

```powershell
flutter run -d windows --dart-define=API_KEY=$env:BACKEND_API_KEY
```

### D-4. 실기 확인 (사람이 조작, 세션이 기록)

세션이 지금 시각으로 HH:MM 을 계산해 칠 문장을 알려 준다.

| # | 조작 | 기대 | 결과 |
|---|------|------|------|
| 1 | 4탭 이동, 입력바 "내일 3시 회의" | 캘린더에 내일 15:00 회의 | |
| 2 | 캘린더 주 뷰·목록 뷰, 창을 좁혔다 넓히기 | 시간 격자가 깨지지 않고 맨 아래 23시 줄까지 보인다(고해상도 배율 125~150% 에서도) | |
| 3 | 가계부 > 스캔 > 바탕 화면의 영수증 jpg 셋 | 각각 지출 1건(GS25 5,600 · 스타벅스 18,700 · 온누리약국 12,600). 이미지는 서버로 가지 않는다 | |
| 4 | 캘린더 > 사진 → 일정 > timetable_grid_sample.jpg | 매주 반복 일정 7건(월 10:00 소프트웨어공학, 월 18:00 AIML응용프로젝트1, 화·수·목 11:00 컴퓨터그래픽스와메타버스, 수 10:00 소프트웨어공학, 금 14:00 정보보안)과 시간 없는 협상의기술 안내. fixtures/README.md 의 기대값 | |
| 5 | 같은 메뉴 > poster_sample.png | 일정 4건 미리보기(10/15 14:00 개막식, 10/16 10:00 전시, 10/17 13:30 해커톤 결선, 10/20 종일 중간고사). 서버 해석 | |
| 6 | 입력바 "3분 뒤에 알람 좀 부탁해" | 3분 뒤 토스트 '알람' | |
| 7 | 입력바 "오늘 HH:MM 에 약 먹기 알람"(지금 + 5분) | 그 시각 토스트 '약 먹기'(날짜 있는 한 번짜리 알람) | |
| 8 | 입력바 "HH:MM 에 회의 있는 거 까먹지 않게 해줘"(지금 + 37분) | 7분 뒤 토스트 "HH:MM 시작 · 30분 전 알림" | |
| 9 | 설정 > 앱 잠금 켜기 → 캡처 도구(Win+Shift+S)로 앱 창 찍기 → 앱을 최소화하고 1분 넘게 뒤 복귀 | 켤 때 Windows Hello PIN 창(본인 확인). 잠금이 켜진 동안 캡처하면 앱 창이 검게 나온다. 1분 넘게 떠났다 돌아오면 다시 잠금 화면 | |
| 10 | 앱 잠금 끄기 → 다시 캡처 | 창이 정상으로 찍힌다 | |
| 11 | 앱을 끄고 `--dart-define=DEMO_STAGE=true` 를 더해 다시 실행 | 창이 4칸 폭으로 넓어지고 화면보다 크면 화면에 맞춰 가운데 | |
| 12 | 온디바이스 모델(아래 D-5) | 판정 재료 | |

4번에서 상자가 7개보다 적거나 시각이 틀리면 Windows OCR 이 Vision 과 다르게 줄을 나누는 것이다. 세션이
`flutter run` 로그에서 OCR 상자 목록(text·x·y·w·h)을 뽑아 `docs/experiments/photo/windows_ocr_<날짜>.json`
으로 남긴다. 격자 해석기(`timetable_grid.dart`)는 이 범위에서 고치지 않는다. 결과를 보고 따로 정한다.

### D-5. 온디바이스 모델 판정 재료

지금 Windows 는 온디바이스 모델이 꺼져 있다(`platform_caps.dart` 의 `onDeviceModel`). 판정을 바꿀지는 담당자가
정하므로, 세션은 임시로 켜서 재료만 모으고 되돌린다.

1. `app/lib/core/platform/platform_caps.dart` 의 `onDeviceModel: mobile || macos` 를
   `mobile || macos || windows` 로 바꾸고 다시 실행한다.
2. 설정 > 오프라인 AI 모델 > 다운로드(289MB). 설치되면 Wi-Fi 를 끄고 입력바에 "내일 오후 3시 치과",
   "3분 뒤에 알람 좀 부탁해" 두 문장.
3. 기록: 모델 초기화가 됐는지(로그의 오류), 문장별 응답 시간(로그), 결과 호출. CPU 이름과 RAM 도 적는다.
4. `git checkout app/lib/core/platform/platform_caps.dart` 로 되돌린다. 이 변경은 커밋하지 않는다.

### D-6. 기록과 커밋

- DEMO_WINDOWS.md 의 '실기 확인' 표를 위 1~12 로 바꾸고 결과 칸을 채운다.
- WINDOWS_TARGET.md 끝에 "실기 확인(날짜)" 단락: Windows 버전·빌드 번호, 고친 빌드 오류와 그 수정, 실패한 항목과
  증상, D-5 의 모델 재료(초기화 여부·응답 시간·기기 사양).
- 고친 C++·CMake 가 있으면 같은 커밋에 넣는다. `windows/flutter/ephemeral/`, `build/` 는 커밋하지 않는다.
  `flutter pub get` 이 바꾼 `windows/flutter/generated_*` 가 있으면 무엇이 바뀌었는지 커밋 본문에 적는다.
- 커밋 전 `flutter analyze`, `flutter test` 통과, `git checkout app/pubspec.lock`.
- 커밋 제목 예: "Windows 실기 확인: 12항목 중 ○개 통과, 빌드 오류 ○건 수정".

### 실패 대응(실행 뒤)

| 증상 | 먼저 볼 곳 | 할 일 |
|------|------------|-------|
| 스캔·사진에서 "한국어 OCR 언어팩이 없습니다" | 사람이 미리 할 일 4 | 언어팩 설치 뒤 앱 재시작. 코드 수정 아님 |
| 스캔·사진이 MissingPluginException | `flutter_window.cpp` 에서 `DailyChannels` 를 만드는지 | 채널 등록 확인, 고치기 전에 사람에게 묻는다 |
| OCR 결과가 비거나 앱이 멈춤 | 로그의 OCR_FAILED 메시지 | 메시지와 사진 파일명을 기록하고 보고 |
| 토스트가 안 뜸 | 알림 설정·방해 금지, 로그의 `scheduleAlarm skipped`·`scheduleAlarmOnce skipped`·`NotificationService unavailable` | 설정 문제가 아니면 오류 문구를 기록하고 보고. 패키징하지 않은 실행 파일이라 앱 이름이 시작 메뉴에 없으면 토스트가 막힐 수 있다 |
| Hello 창이 안 뜨고 바로 열림 | PIN 미설정이면 설계상 통과로 둔다 | PIN 을 설정하고 다시 |
| 캡처가 검게 안 나옴 | `winver` 가 2004(19041) 미만인지 | 그 버전이면 설계상 한계로 기록 |
| 창 크기가 안 바뀜 | 로그의 `window resize skipped` | 오류 문구 기록, 보고 |
| 401 | BACKEND_API_KEY 값 | 값을 다시 넣고 재실행 |

세션은 서버 코드와 Dart 쪽 계약(채널 이름·메서드·상자 키)을 바꾸지 않는다. 그런 수정이 필요해 보이면 멈추고 보고한다.

## 범위 E. 온디바이스 실측·q8 확정 (Android 실기)

상태(2026-10-05). 10-05 로컬 세션은 그 맥에 Android SDK 와 폰이 없어 판정용 Android 실측을 못 했다.
대신 맥 참고 열을 돌렸고, 결과는 모델 단독 함수명 57.7%, 범위 밖 7/7 이었다
(`docs/experiments/ondevice_2026-10-05.md`). 같은 날 클라우드 세션이 그 로그로 찾은 오프라인 체인 결함
세 가지를 고쳤다. 고친 코드로 다시 계산하면 앱 체인(모델 → 규칙 파서)은 73.1% 다. 이번에 남은 일은
Android 실측과 판정이다. 맥 참고 열은 다시 돌리지 않는다.

목표. 제안서 9주차 "온디바이스 실측·q8 확정"이다. 배포 중인 모델 파일
(`functiongemma-ko_q8_ekv1024.litertlm`, functiongemma-ko-v3 릴리스, 284MB)을 Android 실기에서 앱
파이프라인 그대로 돌려 네 가지를 얻는다.

- 판정: 도전 세트 52문장의 모델 단독 함수명 정확도와 범위 밖 7문장의 무호출
- 함께 적을 값: 앱 체인 점수(모델이 빈손이면 규칙 파서)
- 담당자 결정 재료 1: 문장당 지연. 초안 미리보기 기본값을 정하는 데 쓴다.
- 담당자 결정 재료 2: 조각마다 다시 묻는 정책의 효과와 지연. 10-05 #0("병원 예약 잡고 약값 기록"이 지출
  두 개가 됨)을 고칠지 정하는 데 쓴다.

판정은 Android 결과로 한다(DECISIONS_W6_10.md 12번, 모바일 전용). 지난 값은 8월 Android q8 실측의
함수명 71.2%, 전부 맞음 57.7%, 무호출 100% 다(`finetune/challenge_q8_device_v3.txt`). 그 뒤 두 가지가
바뀌었다. 10-01 에 오프라인 처리 흐름이 의도 조각 분할 + 조각별 재질의 + 규칙 폴백으로 바뀌었고, 후처리가
늘었다. 맥 참고 열이 8월보다 13.5%p 낮았던 것이 맥 실행 경로 탓인지 이 변화 탓인지도 이번 결과로 갈린다.

이 범위는 키가 필요 없다. 도전 세트 훅(FG_EVAL)은 서버를 부르지 않는다. 그래서 API_KEY 를 넘기지 않는다.

시간. Android SDK 를 처음 깔면 설치와 첫 Gradle 빌드에 30~60분이 든다. 실측 자체는 약 40분이다. 첫 실행의
모델 다운로드가 몇 분이고, 52문장이 20~30분이다. 훅은 문장마다 앱 경로(parse) 한 번, 진단용 절 질의, 의도
조각별 질의를 모두 돌린다. 기다리는 동안 사람이 할 일은 없다.

훅이 문장마다 남기는 것(로그 한 줄의 JSON).

| 키 | 뜻 |
|----|----|
| calls | 앱 parse 의 최종값. 판정 점수(모델 단독) |
| chain | calls 가 비면 규칙 파서 값. 앱 오프라인 체인 점수 |
| ms | 앱 parse 한 번의 지연. 모델 로드는 워밍업으로 뺐다 |
| whole, whole_ms | 통째 질의의 모델 출력과 지연 |
| segments | 의도 조각마다의 모델 출력과 지연(text·calls·ms). 조각이 하나면 비어 있다 |
| clauses | 옛 절 분할의 모델 출력(replay_device_policy.py 용) |

segments 는 이번에 새로 남긴다. 덕분에 정책을 바꿨을 때의 결과와 지연을 기기 없이 계산할 수 있다(E-3).

### 사람이 미리 할 일

어느 컴퓨터에서 할지 먼저 정한다. 아래 명령은 맥 기준이고, Windows PC(8월 실측에 쓴 PC 등)라면 끝의
"Windows 에서 할 때"를 같이 본다.

1. Android SDK 를 깐다. 맥이면 `brew install --cask android-studio` 로 Android Studio 를 깔고 한 번 연다.
   첫 실행 마법사(Standard)가 SDK, Platform-Tools(adb), 에뮬레이터를 받는다. 다음으로 Settings > Languages &
   Frameworks > Android SDK > SDK Tools 탭에서 "Android SDK Command-line Tools (latest)"를 체크해 받는다.
   이게 없으면 다음 단계의 라이선스 동의가 안 된다.
2. 터미널에서 `flutter doctor --android-licenses` 를 실행하고 모두 y 로 동의한다. `flutter doctor` 의
   "Android toolchain" 이 ✓ 인지 본다.
3. Android 폰에서 개발자 옵션과 USB 디버깅을 켠다(설정 > 휴대전화 정보 > 빌드 번호 7번 누르기). 데이터
   케이블로 컴퓨터에 연결하고, 폰에 "USB 디버깅 허용" 창이 뜨면 "이 컴퓨터에서 항상 허용"으로 허용한다.
4. 개발자 옵션의 "충전 중 화면 켜짐 유지"를 켠다. 실측 동안 앱을 화면에 띄워 두고 다른 앱으로 가지 않는다.
   화면이 꺼지거나 앱이 뒤로 가면 추론이 느려져 지연 값이 틀어진다.
5. 폰에 Wi-Fi 와 여유 공간 500MB 이상이 있는지 본다. 첫 실행 때 모델을 GitHub 릴리스에서 내려받는다.
6. 이 폰에 D-AI-LY 가 이미 깔려 있다면 같은 컴퓨터에서 `flutter run` 으로 깐 것인지 확인한다. 다른 서명으로
   깐 앱이면 설치가 실패하고, 지우면 그 앱의 기록이 사라진다. 그때 세션은 멈추고 묻는다.

Android 폰이 없으면 이 범위는 판정할 수 없다. 에뮬레이터 결과는 실행 경로와 속도가 실기와 달라서, 맥
참고 열처럼 참고로만 쓸 수 있다. 그 경우에는 돌리지 말고 담당자에게 알린다.

### E-0. 환경 확인 (세션)

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
cd app && flutter pub get
flutter doctor            # Android toolchain ✓
adb devices               # 폰 일련번호 옆이 device 인지(unauthorized·빈 목록이면 실패 대응 표)
flutter devices           # Android 기기 ID 확인. 이하 <ID>
```

커밋 fa77624 이후의 코드여야 한다. 훅이 chain·segments 를 남기고, 10-05 오프라인 체인 수정이 들어간
코드다. `git log --oneline -1` 로 확인한다.

### E-1. 도전 세트 52문장 (세션)

```bash
cd ~/d-ai-ly/app
adb -s <ID> logcat -G 16M             # 긴 JSON 줄이 밀려나지 않게 버퍼를 키운다
adb -s <ID> logcat -c
flutter run -d <ID> --release --dart-define=FG_EVAL=true
```

첫 릴리스 빌드는 Gradle 이 의존성을 받느라 10분 넘게 걸릴 수 있다. 앱이 뜨면 훅이 바로 시작한다. 진행은
다른 창에서 본다.

```bash
adb -s <ID> logcat -d -s flutter | grep -c 'FG_EVAL#'        # 52 가 될 때까지
adb -s <ID> logcat -d -s flutter | grep 'FG_EVAL done'        # 'FG_EVAL done 52' 가 나오면 끝
```

끝나면 `flutter run` 을 q 로 끄고, 로그를 저장소에 남겨 채점한다. 날짜는 실행한 날(YYYY-MM-DD)이다.

```bash
adb -s <ID> logcat -d -s flutter | grep 'FG_EVAL#' > ~/d-ai-ly/docs/experiments/ondevice/fg_eval_android_<날짜>.log
cd ~/d-ai-ly/finetune
python3 score_device_eval.py ../docs/experiments/ondevice/fg_eval_android_<날짜>.log \
  | tee ../docs/experiments/ondevice/score_android_<날짜>.txt
```

채점 출력에는 다음이 나온다. torch 는 필요 없다.

- 모델 단독 name·full 점수(판정 기준)와 유형별(colloquial·distractor·multi·out_of_scope) 점수
- "앱 체인" 한 줄
- 지연(중앙·최대·3초 초과 건수)
- full 실패 목록

로그 줄 수가 52가 아니거나 채점기가 "출력 누락 케이스"를 찍으면 실패 대응 표를 본다.

지연 값의 뜻. 앱이 실제로 부르는 parse 한 번의 시간이다. 조각별 재질의는 넣고, 진단용 질의는 뺐다. 도전
세트는 일부러 길고 복합적인 문장이라 평소 입력보다 느리게 나오는 쪽이다.

기기 정보도 적는다.

```bash
adb -s <ID> shell getprop ro.product.model
adb -s <ID> shell getprop ro.build.version.release
adb -s <ID> shell getprop ro.soc.model
adb -s <ID> shell cat /proc/meminfo | head -1
```

### E-2. 재현 확인 (점수가 경계에 걸릴 때만)

모델 단독 함수명이 40~43/52(76.9~82.7%)면 판정이 한두 문장에 달려 있다. 이때는 `logcat -c` 부터 E-1 을 한
번 더 돌린다. 릴리스 빌드라 핫 리스타트가 없으니 `flutter run` 을 다시 실행한다. 로그는
`fg_eval_android_<날짜>_2.log` 로 남긴다. 두 점수가 다르면 둘 다 적고, 문장별로 갈린 것을 표시한다. 판정은
낮은 쪽으로 한다.

### E-3. 정책 리플레이 (세션, 기기 불필요)

같은 로그에 앱의 묶기 정책을 다시 적용해 두 정책을 비교한다. 하나는 지금 정책이고, 다른 하나는 후보인
"조각마다 다시 묻기"다. 후보 정책은 통째 결과의 호출 수가 조각 수와 같아도 조각을 묻고, 함수 구성이 다르면
조각 결과를 쓴다.

```bash
cd ~/d-ai-ly/app
L=$HOME/d-ai-ly/docs/experiments/ondevice/fg_eval_android_<날짜>.log
flutter test test/tool/replay_fg_eval_test.dart --dart-define=FG_LOG=$L
cd ../finetune
python3 score_device_eval.py $L.current.log | tee ../docs/experiments/ondevice/replay_android_<날짜>_current.txt
python3 score_device_eval.py $L.reask.log   | tee ../docs/experiments/ondevice/replay_android_<날짜>_reask.txt
```

첫 명령이 "REPLAY 다시 계산한 N문장 중 로그와 같은 값 M"을 찍는다. M 이 N 과 같거나 한두 문장 차이면
리플레이를 믿을 수 있다. 차이가 크면 세 가지 가운데 하나다. 코드가 E-1 때와 다르거나, 로그가 fa77624 이전
코드의 것이거나, 모델 출력이 같은 입력에 매번 다르다. 이때는 그 사실만 적는다.

reask 의 지연은 기기에서 잰 조각별 지연을 더한 추정값이다. 두 정책의 모델 단독 점수, 앱 체인 점수, 지연
중앙·최대·3초 초과를 표 하나로 적는다. 어느 정책을 쓸지는 담당자가 정한다. 세션은 앱 정책을 바꾸지 않는다.

`flutter test` 가 그 컴퓨터에서 돌지 않으면(범위 D 의 Windows PC 처럼) E-3 은 건너뛴다. 로그만 푸시하면
클라우드 세션이 계산한다.

### E-4. (선택) 50문장 오프라인 열을 Android 에서

맥에서는 6차(10-03)에 오프라인 50/50 이었다. 같은 코드와 모델이지만 기기의 실행 경로가 달라 출력이 다를
수 있다. 담당자가 하자고 하면 오프라인 열만 돌린다. 통합 테스트는 디버그 빌드라 앱 폴더에 파일을 넣을 수
있다.

```bash
cd ~/d-ai-ly/app
flutter run -d <ID>                 # 디버그 빌드를 한 번 깔고 q 로 끈다(모델 파일은 E-1 에서 받은 것이 남는다)
adb -s <ID> push ../docs/experiments/compare_50.json /data/local/tmp/
adb -s <ID> shell "run-as com.ratinum.daily sh -c 'mkdir -p files && cp /data/local/tmp/compare_50.json files/'"
flutter test integration_test/compare_50_test.dart -d <ID> \
  --dart-define=COMPARE_CASES=/data/data/com.ratinum.daily/files/compare_50.json \
  --dart-define=COMPARE_OUT=/data/data/com.ratinum.daily/files/compare_daily.json \
  --dart-define=COMPARE_MODES=offline
adb -s <ID> exec-out run-as com.ratinum.daily cat files/compare_daily.json \
  > ~/d-ai-ly/docs/experiments/ondevice/compare_offline_android_<날짜>.json
cd ~/d-ai-ly/finetune && python3 compare_score.py ../docs/experiments/ondevice/compare_offline_android_<날짜>.json --md
```

통과 기준은 50/50 이다. 떨어진 문장은 맥 6차 결과(compare_50.md)와 나란히 적는다. 이 열의 ms 는 디버그 빌드
값이라 지연 판정에 쓰지 않는다.

iPhone 참고 열은 iPhone 이 있고 담당자가 하자고 할 때만 한다(`flutter run -d <아이폰 ID> --release
--dart-define=FG_EVAL=true 2>&1 | tee /tmp/fg_ios.out`, Xcode 서명 팀 필요). iOS 실기 확인은 아직 한 번도 없다.

### 판정

| 결과(모델 단독) | 기록 |
|------|------|
| 함수명 42/52(80.8%) 이상, out_of_scope 7/7 | "q8 확정" |
| 함수명 42 미만, 또는 out_of_scope 7 미만 | "q8 미달". 아래 진단까지 하고 멈춘다 |

미달이면 두 가지를 적는다.

- 채점 출력의 full 실패 목록을 유형으로 묶는다. 묶음은 아래 가운데에서 고른다.
  - 모델 빈 출력
  - 멀티 의도 누락
  - 방해 숫자·시각을 금액·시각으로 오인
  - 수입·지출 방향
  - 날짜 표현
  - 범위 밖에서 호출
- 맥 참고 열(10-05)과 문장별로 대조한다. 두 기기에서 모두 틀린 문장은 모델·정책 쪽이고, Android 에서만
  맞은 문장은 맥 실행 경로 쪽이다.

모델 재학습, 앱 보정 규칙 추가, 미달인 채로 오프라인 폴백으로 내보내기 가운데 무엇을 할지는 담당자가
정한다. 앱 보정 규칙(`korean_datetime.dart`, `function_gemma_llm.dart` 의 후처리, `rule_based_offline_llm.dart`)은
이 범위에서 고치지 않는다.

담당자 결정 재료로 세 가지를 보고한다. 기본값과 정책은 바꾸지 않는다.

- 초안 미리보기(설정 > 초안 미리보기, 지금 기본 꺼짐). E-1 의 지연 중앙값을 10-03 6차 온라인 응답
  중앙 821ms 와 비교한다.
- 조각마다 다시 묻기(E-3). 점수 변화와 지연 증가를 보고한다.
- 앱 체인 점수. 보고서의 "오프라인 정확도"를 모델 단독으로 쓸지, 앱 체인으로 쓸지 정하는 재료다.

### 기록과 커밋

- `docs/experiments/ondevice_<날짜>.md` 새 파일. 서술형으로 쓰고 다음을 담는다.
  - 기기 정보(모델명, Android 버전, SoC, RAM)와 모델 파일명, 실행한 커밋
  - 모델 단독 점수(name·full, 유형별)
  - 비교: 8월 Android(71.2/57.7), 10-05 맥 참고 열(57.7/42.3)
  - 앱 체인 점수
  - 바뀐 문장: 8월에 틀리고 이번에 맞은 것, 반대인 것
  - 지연(중앙·최대·3초 초과)
  - 판정
  - 미달이면 진단 두 가지
  - E-2·E-3·E-4 를 했다면 그 결과
- 로그·채점 출력·리플레이 파일은 `docs/experiments/ondevice/` 에 둔다. E-3 의 `.current.log`·`.reask.log` 도
  커밋한다.
- `docs/WEEK6_10_HANDOFF.md` 2-6 아래에 "로컬 범위 E Android(날짜)" 한 단락을 쓴다.
- 커밋 제목 예: "온디바이스 실측(Android): q8 도전 세트 함수명 ○○%, 무호출 100%, 앱 체인 ○○%".

### 실패 대응

| 증상 | 원인 | 할 일 |
|------|------|-------|
| `flutter doctor` 가 "Unable to locate Android SDK" | SDK 경로를 모른다 | `flutter config --android-sdk ~/Library/Android/sdk` (Android Studio 기본 경로) 뒤 다시 확인 |
| "Android license status unknown", cmdline-tools 없음 | 사람이 미리 할 일 1·2 의 Command-line Tools 나 라이선스 동의가 빠짐 | 사람에게 알리고 멈춘다(GUI 작업) |
| Gradle 이 Java 버전 오류를 낸다 | Flutter 가 다른 JDK 를 집었다 | `flutter config --jdk-dir "/Applications/Android Studio.app/Contents/jbr/Contents/Home"` 뒤 다시 빌드 |
| `flutter devices` 에 폰이 없다, `adb devices` 가 unauthorized | USB 디버깅 허용 안 됨, 충전 전용 케이블 | 폰에서 허용 창을 누르고, 데이터 케이블로 바꾼다 |
| `INSTALL_FAILED_UPDATE_INCOMPATIBLE` | 폰의 기존 앱 서명이 다르다 | 앱을 지우지 말고 멈춘다. 기록을 백업하고 지울지는 사람이 정한다 |
| logcat 에 `FunctionGemma init failed` 가 있고 52문장 calls 가 전부 빈 배열 | 다운로드 실패나 모델 로드 실패(메모리 등) | 오류 줄을 그대로 보고하고 멈춘다. 다운로드 문제면 아래 줄 |
| 폰에서 모델 다운로드만 실패 | 폰 네트워크 | PC 로 받아 넘긴다: `mkdir -p /tmp/fg && curl -L -o /tmp/fg/functiongemma-ko_q8_ekv1024.litertlm <릴리스 URL>`, `cd /tmp/fg && python3 -m http.server 8765 &`, `adb -s <ID> reverse tcp:8765 tcp:8765`, E-1 의 `flutter run` 에 `--dart-define=FG_MODEL_URL=http://127.0.0.1:8765/functiongemma-ko_q8_ekv1024.litertlm` 을 붙인다. 릴리스 URL 은 `function_gemma_llm.dart` 의 `_releaseUrl` |
| 로그가 52줄이 아니다, 채점기가 "출력 누락 케이스" | logcat 버퍼에서 밀려났거나 앱이 도중에 꺼졌다 | `logcat -G 16M` 을 했는지 확인하고 E-1 을 다시 돈다. 앱이 꺼졌으면 logcat 의 마지막 오류와 마지막 케이스 번호를 보고하고 멈춘다 |
| 로그 줄에 chain·segments 키가 없다 | fa77624 이전 코드로 빌드했다 | `git pull` 뒤 E-1 을 다시 돈다 |
| 지연이 뒤로 갈수록 느려진다 | 화면 꺼짐, 발열 | 화면 켜짐 유지를 확인하고 폰을 식힌 뒤 다시 돈다. 두 번 다 그러면 그대로 적는다 |
| E-4 의 `run-as` 가 "package not debuggable" | E-1 의 릴리스 빌드가 깔려 있다 | `flutter run -d <ID>`(디버그)로 한 번 깐 뒤 다시 한다 |

### Windows 에서 할 때

명령은 같고 셸 문법만 다르다(PowerShell). Android Studio 는 공식 설치 파일로 깔고, SDK 기본 경로는
`$env:LOCALAPPDATA\Android\Sdk` 다. 로그 저장과 채점은 아래처럼 한다.

```powershell
cd $HOME\d-ai-ly\app
adb -s <ID> logcat -G 16M; adb -s <ID> logcat -c
flutter run -d <ID> --release --dart-define=FG_EVAL=true
# 다른 창에서 진행 확인
(adb -s <ID> logcat -d -s flutter | Select-String 'FG_EVAL#').Count
# 끝나면 저장(UTF-8) · 채점
adb -s <ID> logcat -d -s flutter | Select-String 'FG_EVAL#' | ForEach-Object { $_.Line } |
  Out-File -Encoding utf8 ..\docs\experiments\ondevice\fg_eval_android_<날짜>.log
cd ..\finetune
python score_device_eval.py ..\docs\experiments\ondevice\fg_eval_android_<날짜>.log |
  Tee-Object ..\docs\experiments\ondevice\score_android_<날짜>.txt
```

범위 D 의 Windows 데스크톱은 `flutter test` 가 돌지 않으므로 E-3 은 건너뛰고 로그를 푸시한다.

## 범위 F. 결정 2·3 반영 뒤 재평가

10-02 에 결정 2·3 의 코드 변경이 커밋돼 범위 A-2 가 곧 이 재평가다. A 를 이미 돌렸으면 이 범위는
건너뛴다. 프롬프트를 다시 바꾼 뒤 재확인할 때만 아래를 돌린다.

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
cd backend && source venv/bin/activate
D=$(date +%F)
python scripts/eval_100.py | tee scripts/results/eval130_${D}_decisions.txt
```

통과 기준. 결정한 문장이 통과하고, 다른 문장이 새로 실패하지 않는다. 특히 set_alarm 이 정답인
12문장과 create_goal 이 들어간 문장을 본다. 새 실패가 나오면 같은 명령을 한 번 더 돌려 재현을
확인한 뒤, 재현되면 프롬프트 변경을 의심하고 멈춰서 보고한다(프롬프트를 이 세션이 다시 고치지
않는다). 범위 A-3 의 50문장 D-AI-LY 두 열도 한 번 더 돌려 50/50 유지를 확인한다.

기록과 커밋. 결과 파일, WEEK6_10_HANDOFF.md 에 한 단락. 커밋 제목 예: "결정 반영 재평가:
130케이스 ○○○/130".

---

## 클로드 코드 터미널에서 시작하는 법

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
claude
```

세션이 열리면 범위에 맞는 문장 하나를 그대로 붙여 넣는다. 범위 제한이 첫 문장에 있어야 세션이 다른
일로 번지지 않는다.

범위 A

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '0. 준비', '범위 A' 만 맡는다. 다른 범위·보고서·
Notion·배포·새 기능은 건드리지 않는다. 문서를 먼저 읽고 0 → A-1 → A-2 → A-3 → A-4 순서로 진행해줘.
평가 기대값과 앱 해석 규칙은 고치지 말고, 문서에 적힌 실패 대응 밖의 문제는 멈추고 나에게 물어봐.
끝나면 테스트 수, 130케이스 점수와 실패 문장, 50문장 두 열 점수를 보고해줘.
```

범위 B

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '0. 준비', '범위 B' 만 맡는다. BASE_URL,
BACKEND_API_KEY, ADMIN_TOKEN 은 내가 셸에 넣어 뒀다. 값을 출력하거나 파일·커밋에 쓰지 말고 env·set -x 도
쓰지 마. '사람이 미리 할 일' 1~3 은 내가 끝냈다. B-1 부터 B-6 까지 순서대로 하되, B-3 의 Redeploy 는
내가 누르니 그 앞에서 멈추고 알려줘. 실패하면 '실패 대응' 표대로 하고, 표에 없는 문제나 서버 코드를
고쳐야 할 것 같으면 멈추고 보고해줘. 끝나면 B-1·B-3 판정, 볼륨 상태, 부하 p95 를 보고해줘.
```

범위 C

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '0. 준비', '범위 C' 만 맡는다. '사람이 미리 할 일'
1~3 은 내가 끝냈다. C-1 로 로컬 백엔드와 앱을 띄우고, C-2 부터 표의 번호 순서대로 내가 칠 문장(시각은
지금 기준으로 계산해서)과 할 조작을 하나씩 알려줘. 내가 결과를 말하면 결과 칸을 채우고, 필요하면 로그나
insights.db 로 확인해서 다음으로 넘어가. C-2 의 알림을 기다리는 동안에는 C-3·C-4 를 먼저 진행해.
기대와 다르면 '실패 대응' 표대로 원인을 찾아 보고하고, 코드를 고치기 전에는 나에게 물어봐. 끝나면 C-7 대로
정리하고 커밋·푸시해줘.
```

범위 D(Windows 노트북에서)

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '범위 D' 만 맡는다('0. 준비'의 맥 전용 명령은
건너뛴다). '사람이 미리 할 일' 1~8 은 내가 끝냈고, BACKEND_API_KEY 는 이 창에 넣어 뒀다. 값을 출력하거나
파일·커밋에 쓰지 마. D-1 빌드를 돌리고, 실패하면 D-2 표대로 첫 오류부터 하나씩 고쳐 빌드가 통과할 때까지
반복해줘. 빌드가 되면 D-3 으로 띄우고 D-4 표의 1번부터 내가 할 조작과 칠 문장(시각은 지금 기준으로
계산해서)을 하나씩 알려줘. 내가 결과를 말하면 결과 칸을 채워. D-5 의 platform_caps 변경은 재료를 모은 뒤
반드시 되돌리고, 서버 코드나 Dart 채널 계약을 고쳐야 할 것 같으면 멈추고 물어봐. 끝나면 D-6 대로 기록하고
커밋·푸시해줘.
```

범위 E

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '범위 E' 만 맡는다('0. 준비'의 백엔드 설치는
건너뛴다). '사람이 미리 할 일' 1~6 은 내가 끝냈고 Android 폰이 USB 로 연결돼 있다. 키는 필요 없으니
API_KEY 를 넘기지 마. E-0 으로 환경과 커밋을 확인하고, E-1 을 돌린 뒤 점수가 경계(40~43/52)면 E-2 도 해줘.
그다음 E-3 리플레이를 해줘. E-4 는 내가 하자고 할 때만 해. 설치가 서명 문제로 실패하면 앱을 지우지 말고
멈추고, SDK 설정에서 GUI 작업이 필요하면 알려줘. 앱 정책·보정 규칙·기본값은 고치지 말고, 미달이면 판정
절의 진단까지 하고 멈춰. 끝나면 '기록과 커밋'대로 결과 문서를 만들고 커밋·푸시한 뒤 모델 단독 점수,
앱 체인 점수, 지연 중앙값, 두 정책 비교를 보고해줘.
```

범위 F

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '0. 준비', '범위 F' 만 맡는다. 프롬프트와
채점기는 고치지 마. 재평가를 돌리고, 새로 실패한 문장이 재현되면 멈추고 보고해줘.
```

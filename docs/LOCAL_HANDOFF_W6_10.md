# 로컬 세션 인계 지시 — 6~10주차 마무리

클라우드 세션이 할 수 없는 일(키·실기·화면 조작이 필요한 일)을 로컬 Claude Code 세션에 맡기기
위한 지시 문서다. 범위를 A~H 로 나눴다. 10-05 계획 변경(맥북 하나로 마무리와 시연, WEEK6_10_HANDOFF.md 0절)으로 남은 범위는 H2 다(E 는 10-05, G·G2·H(보류) 는 10-06). 세션 하나에 범위 하나만 준다. 범위마다 사람이 미리
해 둘 일, 세션이 실행할 절차, 통과 기준, 실패했을 때 고칠 곳, 결과를 적을 곳, 커밋을 적었다.
맨 끝에 범위별로 세션에 붙여 넣을 시작 문장이 있다.

| 범위 | 내용 | 필요한 것 | 사람 손 | 순서 |
|------|------|-----------|---------|------|
| A | 회귀 + 130케이스(결정 2·3 반영본) + 50문장 D-AI-LY 열 재비교 | 맥북, GEMINI_API_KEY, 오프라인 모델 설치 | 없음 | 끝남(10-03, 130/130 · 50문장 두 열 50/50) |
| B | 배포 기능 확인 + 재배포 지속성 + 부하 + 사용량 스냅샷 | Railway 접근, BACKEND_API_KEY, ADMIN_TOKEN | 배포 확인·Redeploy 1회 | 끝남(10-03, 7/7 · 볼륨 지속 · p95 475ms) |
| C | 새 화면·알림 실기 확인(알림·입력 규칙·뷰·회고·동기화, 로컬 백엔드) | 맥북, backend/.env 의 GEMINI_API_KEY | 화면 조작 약 40분 | 끝남(10-03, 18/18) |
| D | Windows 빌드·실기 확인(OCR·토스트·Hello·캡처 방지·창 크기, 모델 판정 재료) | x64 Windows 노트북, VS 2022, BACKEND_API_KEY | 세팅 1~2시간 + 확인 약 40분 | 끝남(10-03, 빌드 통과·1항목 확인 뒤 모바일 전용 결정으로 중단) |
| E | 온디바이스 맥 재측정 + 정책 리플레이 + 새 설정 화면(처리방침·모두 지우기) 확인 | 맥북, 설치된 오프라인 모델. 키 불필요 | 측정은 기다리기만(약 40분), 화면 확인 약 15분 | 끝남(10-05, 모델 단독 57.7% · 앱 체인 73.1% · 설정 새 화면 6/6) |
| G | 전시 리허설(대본대로 맥에서 끝까지, 포스터 첫 실측, 정리·실패 대비 확인, 백업 영상) | 맥북, BACKEND_API_KEY(Railway), 선택: backend/.env 의 GEMINI_API_KEY | 화면 조작·녹화, 약 75분 | 끝남(10-06, 기본 4/4 · 추가 7/9 · 결함 7건 → 수정) |
| G2 | 확인 리허설(리허설 결함 수정과 정기 수입 결정이 맥에서 그렇게 보이는지, 10항목) | 맥북, BACKEND_API_KEY | 화면 조작, 약 30분 | 끝남(10-06, 수정 확인 10/10, 새 결함 0) |
| H | 코드 프리즈 회귀(단위·통합 테스트, 130케이스, 50문장 두 열, 선택: 도전 세트, 배포본을 프리즈 커밋에 맞추기) | 맥북, backend/.env 의 GEMINI_API_KEY, 설치된 오프라인 모델, BACKEND_API_KEY, Railway 대시보드 | 준비와 Railway 확인, 약 2시간(대부분 대기) | 10-06 실행: 프리즈 보류(통합 5/6, 130케이스 129/130) → H2 |
| H2 | 코드 프리즈 재실행(단위 테스트, search_fts, Railway 새 배포와 배포 확인 8항목, 130케이스) | 맥북, backend/.env 의 GEMINI_API_KEY, BACKEND_API_KEY, Railway 대시보드 | Railway Deploy, 약 50분 | 다음 |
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
첫 호출부터 402 가 난다. 그때는 `--install-suffix=-2` 를 붙인다(값이 - 로 시작하면 = 로 붙여 써야 한다).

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

## 범위 E. 온디바이스 맥 재측정 + 새 설정 화면 확인 (맥북, 키 불필요)

상태(2026-10-05 계획 변경 뒤). 맥북 하나로 한다. Android·iPhone 은 하지 않는다(DECISIONS_W6_10.md 13번).
10-05 첫 맥 실행(모델 단독 57.7%)은 그날 클라우드 세션이 고친 코드보다 앞선 것이라, 고친 코드로 한 번 더
돌려 온디바이스 최종 수치로 삼는다. 같은 날 설정에 새로 생긴 두 화면도 맥에서 처음 확인한다.

목표.

- E-1·E-2: 배포 모델(`functiongemma-ko_q8_ekv1024.litertlm`, 이 맥에 이미 설치됨)로 도전 세트 52문장을 돌린다.
  - 모델 단독 점수(name·full)와 범위 밖 7문장 무호출
  - 앱 체인 점수(모델이 빈손이면 규칙 파서)
  - 문장당 지연
  - 정책 리플레이: 지금 정책과 후보 "조각마다 다시 묻기"의 점수·지연
- E-3: 설정 > 개인정보 처리방침, 설정 > 기기 기록 모두 지우기가 맥에서 제대로 뜨고 동작하는지 본다.

기준 커밋은 4e2abf3 이후다. 83c1d56 부터 훅이 앱 체인(chain)과 조각별 출력·지연(segments)을 남기고,
4e2abf3 에 두 설정 화면이 들어갔다. 키는 필요 없다. 도전 세트 훅은 서버를 부르지 않는다. 시간은 E-1·E-2 가
약 40분(기다리기만 하면 된다), E-3 이 약 15분(사람이 조작)이다.

### 사람이 미리 할 일

1. 맥 전원을 연결한다. 측정 중 잠자기는 세션이 `caffeinate` 로 막는다.
2. 터미널이 다른 앱의 데이터에 접근한다는 창("다른 앱의 데이터에 접근하려고 합니다")이 뜨면 허용한다.
   E-3 에서 세션이 앱 데이터를 복사·복구할 때 필요하다.
3. 이 맥에 걸어 둔 한 번짜리 알람이나 반복 알람 가운데 꼭 남겨야 할 것이 있으면 적어 둔다. E-3 의
   "모두 지우기"가 예약 알림을 모두 취소한다. 일정 알림은 복구 뒤 앱이 다시 걸지만, 입력으로 만든 알람은
   알림 예약에만 있어서 되살아나지 않는다.

### E-0. 준비 (세션)

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9 && git log --oneline -1    # 4e2abf3 이후인지
cd app && flutter pub get
```

### E-1. 도전 세트 실행·채점 (세션)

```bash
cd ~/d-ai-ly/app
caffeinate -i flutter run -d macos --release --dart-define=FG_EVAL=true 2>&1 | tee /tmp/fg_mac.out
```

앱 창이 뜨면 훅이 바로 시작한다. 다른 창에서 `grep -c 'FG_EVAL#' /tmp/fg_mac.out` 이 52 가 되고
`FG_EVAL done 52` 가 찍히면 q 로 끈다. 날짜는 실행한 날(YYYY-MM-DD)이다. 10-05 첫 실행 파일
(`fg_eval_mac_2026-10-05.log`)과 이름이 겹치면 끝에 `_2` 를 붙인다.

```bash
cd ~/d-ai-ly
L=docs/experiments/ondevice/fg_eval_mac_<날짜>.log
grep 'FG_EVAL#' /tmp/fg_mac.out > $L
grep -c 'FG_EVAL#' $L          # 52
grep -c '"segments"' $L        # 52. 0 이면 옛 코드로 돌았다
cd finetune && python3 score_device_eval.py ../$L | tee ../docs/experiments/ondevice/score_mac_<날짜>.txt
```

채점 출력에는 모델 단독 name·full 과 유형별 점수, "앱 체인" 한 줄, 지연(중앙·최대·3초 초과), full 실패
목록이 나온다.

### E-2. 정책 리플레이 (세션)

```bash
cd ~/d-ai-ly/app
flutter test test/tool/replay_fg_eval_test.dart \
  --dart-define=FG_LOG=$HOME/d-ai-ly/docs/experiments/ondevice/fg_eval_mac_<날짜>.log
cd ../finetune
for p in current reask; do
  python3 score_device_eval.py ../docs/experiments/ondevice/fg_eval_mac_<날짜>.log.$p.log \
    | tee ../docs/experiments/ondevice/replay_mac_<날짜>_$p.txt
done
```

첫 명령은 "REPLAY 다시 계산한 N문장 중 로그와 같은 값 M"을 찍는다. 이번 로그는 조각별 출력이 다 있어 N 은
52, M 도 52 여야 한다. 한두 문장 차이는 적고 넘어간다. 그보다 크면 리플레이 결과는 쓰지 않고 그 사실만
적는다. reask 의 지연은 기기에서 잰 조각별 지연을 더한 추정값이다.

### E-3. 새 설정 화면 확인 (사람이 조작, 세션이 기록)

"모두 지우기"는 이 맥 앱의 실제 기록을 지운다. 그래서 세션이 먼저 앱 데이터 전체를 복사해 두고, 확인이
끝나면 그 사본으로 되돌린다. 오프라인 모델 파일(284MB)은 지워지지 않으니 복사하지 않는다.

1. 스냅샷 (세션). 앱이 꺼져 있어야 한다.

   ```bash
   D=~/Library/Containers/com.ratinum.daily/Data
   rm -rf /tmp/daily_snapshot && mkdir -p /tmp/daily_snapshot
   rsync -a --exclude '*.litertlm' "$D/" /tmp/daily_snapshot/
   find /tmp/daily_snapshot -name 'daily.db*' | head      # DB 가 복사됐는지
   du -sh /tmp/daily_snapshot
   ```

   `daily.db` 가 보이지 않으면 멈추고 보고한다. 사본 없이 지우기를 하면 안 된다.

2. 앱 띄우기 (세션): `cd ~/d-ai-ly/app && flutter run -d macos`. 시연 레이아웃이면 아무 칸의 설정으로 들어간다.

3. 확인 표 (사람이 조작하고 결과를 말하면 세션이 채운다).

| # | 조작 | 기대 | 결과 |
|---|------|------|------|
| 1 | 설정 > 개인정보 처리방침 | 제목과 1~5절이 보인다. 2·3·4절의 표는 행마다 카드로("기능: …" 같은 줄). 글자가 잘리거나 넘치지 않는다 | |
| 2 | 맨 아래까지 내린다 | 5절 끝에 "설정 > 기기 기록 모두 지우기로 한 번에 지울 수 있습니다" 항목이 있다 | |
| 3 | 설정 > 언어 > English 로 바꾼 뒤 1 을 다시 연다 → 한국어로 되돌린다 | 맨 위에 "This policy is available in Korean only for now." 한 줄, 본문은 한국어 | |
| 4 | 설정 > 기기 기록 모두 지우기 → 첫 창에서 [계속] → 둘째 창에서 [취소] | 첫 창에 지워지는 것·남는 것·내보내기 안내, 둘째 창의 [모두 지우기]는 빨간색. 취소하면 아무것도 지워지지 않는다(홈·캘린더 그대로) | |
| 5 | 다시 들어가 둘째 창에서 [모두 지우기] | 앱이 처음 화면으로 다시 그려지고 "기기 기록을 모두 지웠습니다" 스낵바. 홈·목표·캘린더·가계부가 비어 있다. 설정의 테마·언어는 그대로 | |
| 6 | 설정 > 오프라인 AI 모델 | 모델이 여전히 설치됨으로 보인다 | |

4. 복구 (세션). 앱을 q 로 끈 뒤 사본으로 되돌린다.

   ```bash
   D=~/Library/Containers/com.ratinum.daily/Data
   rsync -a --delete --exclude '*.litertlm' /tmp/daily_snapshot/ "$D/"
   killall -u "$USER" cfprefsd 2>/dev/null || true    # 설정 캐시를 버려 복구한 설정 파일을 다시 읽게 한다
   ```

   `--exclude` 덕분에 모델 파일은 지워지지도 덮이지도 않는다. 다시 `flutter run -d macos` 로 띄워 기록이
   돌아왔는지 사람이 홈·캘린더로 확인한다. 돌아왔으면 `/tmp/daily_snapshot` 을 지운다.

4·5 에서 기대와 다르면 화면과 `flutter run` 로그를 그대로 적고 넘어간다. 코드는 고치지 않는다. 5 에서
앱이 멈추거나 기록이 남아 있으면 다음 항목으로 가지 말고 복구부터 한 뒤 보고한다.

### 보고

온디바이스 수치는 80% 판정을 하지 않고 13번 결정대로 적는다.

- 모델 단독 수치와 앱 체인 수치를 함께 적는다.
- 지난 값과 비교한다: 8월 Android(71.2/57.7), 10-05 맥 첫 실행(57.7/42.3), 같은 로그를 고친 코드로 다시
  계산한 앱 체인(73.1%).
- full 실패를 유형으로 묶는다: 모델 빈 출력, 멀티 의도 누락, 방해 숫자·시각 오인, 수입·지출 방향, 날짜 표현,
  범위 밖 호출.

담당자 결정 재료로 두 가지를 보고한다. 세션은 기본값과 앱 정책을 바꾸지 않는다.

- 초안 미리보기 기본값: 지연 중앙값을 10-03 6차 온라인 응답 중앙 821ms 와 비교한다.
- 조각마다 다시 묻기: 두 정책의 모델 단독·앱 체인 점수, 지연 중앙·최대·3초 초과를 표 하나로.

앱 보정 규칙과 정책(`korean_datetime.dart`, `function_gemma_llm.dart`, `rule_based_offline_llm.dart`)과 설정
화면 코드는 고치지 않는다.

### 기록과 커밋

- `docs/experiments/ondevice_<날짜>.md` 새 파일(같은 날이면 기존 파일 끝에 절을 더한다). 서술형으로 쓰고 기기,
  모델 파일, 실행 커밋, '보고'의 내용을 담는다.
- 로그, 채점 출력, `.current.log`·`.reask.log`, 리플레이 채점 출력을 `docs/experiments/ondevice/` 에 둔다.
- `docs/WEEK6_10_HANDOFF.md` 2-6 아래에 "로컬 범위 E 맥 재측정(날짜)" 한 단락. E-3 표는 결과와 함께
  `docs/DECISIONS_W6_10.md` 끝 '결정 결과 (2026-10-05, 8~10번과 처리방침 앱 항목)' 아래에 "맥 확인(날짜)"로 옮긴다.
- 커밋 제목 예: "온디바이스 맥 재측정: 모델 단독 ○○%, 앱 체인 ○○%, 무호출 100% · 설정 새 화면 확인 6/6".

### 실패 대응

| 증상 | 원인 | 할 일 |
|------|------|-------|
| `"segments"` 개수가 0 | 83c1d56 이전 코드로 빌드했다 | `git pull` 뒤 E-1 을 다시 돈다 |
| 로그가 52줄이 아니다 | 앱이 도중에 꺼졌다, 출력이 잘렸다 | `/tmp/fg_mac.out` 끝의 오류와 마지막 케이스 번호를 보고하고 멈춘다 |
| 52문장 calls 가 전부 빈 배열, `FunctionGemma init failed` | 모델 파일이 없거나 로드 실패 | 오류 줄을 보고하고 멈춘다 |
| 지연이 뒤로 갈수록 크게 늘어난다 | 발열, 다른 무거운 작업 | 다른 앱을 닫고 다시 돈다. 두 번 다 그러면 그대로 적는다 |
| 스냅샷·복구에서 "Operation not permitted" | 터미널에 다른 앱 데이터 접근 권한이 없다 | 사람에게 시스템 설정 > 개인정보 보호 및 보안 > 앱 관리(또는 전체 디스크 접근)에서 터미널을 허용해 달라고 하고 기다린다. 스냅샷이 없으면 E-3 의 5 는 하지 않는다 |
| 복구 뒤에도 기록이 비어 있다 | 앱이 켜진 채 복구했거나 경로가 다르다 | 앱을 끄고 복구를 다시 한다. 그래도 비면 `/tmp/daily_snapshot` 을 지우지 말고 멈추고 보고한다 |
| 처리방침 화면이 빈칸·무한 로딩 | 자산이 빌드에 안 들어갔다 | `flutter clean && flutter pub get` 뒤 다시 띄운다. 그래도 같으면 보고 |

## 범위 G. 전시 리허설 (맥북, 사람이 조작, 세션이 기록)

목표. [EXHIBIT_SCRIPT.md](EXHIBIT_SCRIPT.md)를 전시와 같은 조건으로 처음부터 끝까지 한 번 돌린다. 조건은 맥 릴리스
빌드, 시연 레이아웃, Railway 배포본이다. 보는 것은 네 가지다.

- 대본의 입력 문장과 조작이 적힌 대로 동작하는가
- 코스마다 시간이 맞는가
- 시드·정리·실패 대비 절차가 실제로 되는가
- 10-05 에 새로 만든 전시용 포스터에서 일정 4건이 나오는가

전시 당일 쓸 백업 영상도 이때 녹화한다. 세션은 실행·로그 확인·기록을 맡고, 화면 조작과 판정은 사람이 한다.
코드는 고치지 않는다. 결함은 기록해서 클라우드 세션이 고친다(WEEK6_10_HANDOFF.md 0절 4번). 대본의 문구·순서·
예상 시간이 실제 화면과 다르면, 세션이 대본을 실제에 맞게 고칠 수 있다.

시간은 약 75분이다. 시작 전 10분, 기본 코스 두 번(한 번은 녹화) 10분, 추가 코스 15분, 정리·실패 대비 15분,
기록 15분.

### 사람이 미리 할 일

1. 맥 전원 연결. 시스템 설정 > 알림에서 D-AI-LY 허용, 집중 모드 끔. 외부 모니터가 있으면 연결한다(미러링).
2. 터미널에서 Railway 의 BACKEND_API_KEY 를 셸에 넣는다. 값은 화면에 나오지 않게 입력하고, 채팅에 붙여 넣지
   않는다. 넣은 뒤 같은 터미널에서 `claude` 를 시작한다.

   ```bash
   read -rs BACKEND_API_KEY && export BACKEND_API_KEY
   ```

3. G-6 의 로컬 백엔드 확인을 하려면 `backend/.env` 에 GEMINI_API_KEY 가 있는지 본다. 없으면 G-6 의 2 는 건너뛴다.
4. 전시 맥에 남겨야 할 기록이 있으면 알려 준다. G-0 에서 세션이 앱 데이터를 통째로 복사하고, G-8 에서 되돌린다.
   리허설 중 '모두 지우기'를 쓰기 때문이다.

### G-0. 준비 (세션)

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9 && git log --oneline -1     # 919271e 이후
cd app && flutter pub get
# 앱 데이터 스냅샷(범위 E-3 과 같다. 앱이 꺼져 있어야 한다. 모델 파일 제외)
D=~/Library/Containers/com.ratinum.daily/Data
rm -rf /tmp/daily_snapshot_g && mkdir -p /tmp/daily_snapshot_g
rsync -a --exclude '*.litertlm' "$D/" /tmp/daily_snapshot_g/
find /tmp/daily_snapshot_g -name 'daily.db*' | head
# 바탕화면 시연 파일
mkdir -p ~/Desktop/D-AI-LY_시연
cp ../docs/experiments/fixtures/poster_exhibit.png ../docs/experiments/fixtures/timetable_grid_sample.jpg \
   ../docs/experiments/fixtures/receipts/*.jpg ~/Desktop/D-AI-LY_시연/
test -n "$BACKEND_API_KEY" && echo "키 있음" || echo "키 없음"
```

- `daily.db` 가 스냅샷에 없으면 멈추고 보고한다.
- "키 없음"이면 사람이 미리 할 일 2 를 다시 하게 하고 멈춘다.
- 키 값은 어떤 명령으로도 출력하지 않고, 파일·커밋에 쓰지 않는다. `env`·`set -x` 도 쓰지 않는다.

### G-1. 시작 전 (대본 '시작 전' 1~7)

세션이 띄운다.

```bash
cd ~/d-ai-ly/app
flutter run -d macos --release --dart-define=DEMO_STAGE=true --dart-define=API_KEY="$BACKEND_API_KEY" 2>&1 | tee /tmp/exhibit_g.out
```

대본의 '시작 전' 2~7 을 사람이 하고 세션이 결과 칸을 채운다. 5번(재실행 뒤 20초)은 세션이 q 로 끄고 같은 명령으로
다시 띄운다. 이 표의 결과는 아래 G 결과 표의 0-1~0-7 이다.

### G-2. 기본 코스 (첫 번째, 녹화 없이)

대본 기본 코스 1~4 를 적힌 문장 그대로 한다. 사람은 코스마다 걸린 시간을 말한다(입력부터 설명을 끝낼 때까지, 대충).
세션은 각 단계의 서버 응답 시간을 `/tmp/exhibit_g.out` 이나 앱 결과로 확인할 수 있으면 같이 적는다.

포스터(2번)는 이번이 첫 실측이다. 미리보기 시트의 일정을 모두 받아 적는다. 기대값은
`docs/experiments/fixtures/README.md` 의 poster_exhibit.png 줄이다.
- 개막식 · 초청 강연 12/2 14:00
- 캡스톤 작품 전시 12/3 10:00(끝 17:00 은 저장하지 않음)
- 해커톤 결선 발표 12/5 13:30
- 기말고사 기간 12/14 종일

전화번호·금액·장소가 일정으로 나오지 않아야 한다. 연도는 2026 이어야 한다.

### G-3. 추가 코스 A~I

대본 순서대로 한다. 대본에 적힌 시연 뒤 처리는 그대로 따른다(예: F 의 시간표는 저장한 뒤 G-5 정리 때 함께 지워진다).
I 의 '기기 기록 모두 지우기'는 이 단계에서 누르지 않는다.

### G-4. 기본 코스 (두 번째, 녹화)

1. G-5 의 1~2 로 화면을 처음 상태로 돌린다.
2. 사람이 Cmd+Shift+5 → '선택 부분 기록' 또는 '전체 화면 기록'으로 녹화를 시작한다.
3. 기본 코스 1~4 를 말할 것까지 포함해 한 번에 한다.
4. 녹화 파일을 `~/Desktop/D-AI-LY_시연/exhibit_backup_<날짜>.mov` 로 저장한다.

영상은 저장소에 커밋하지 않는다(크기). 세션은 파일 이름·길이·크기만 기록한다(`ls -lh`, `mdls -name kMDItemDurationSeconds`).
전시 당일 서버·네트워크가 모두 안 될 때 틀 영상이다.

### G-5. 관람객 사이 정리

대본의 '관람객 사이 정리' 1~3 을 한 번 한다.
- 모두 지우기 뒤 화면이 비는지
- 시드를 다시 넣었을 때 건수가 G-1 과 같은지
- 재실행 20초 뒤 회고 알림이 다시 오는지

그다음 기본 코스 1 을 한 번 더 넣어 정리 뒤에도 정상인지 본다.

### G-6. 실패 대비 확인

1. 오프라인 빌드. 앱을 끄고 대본의 '오프라인 전환이 안 될 때' 명령(닿지 않는 API_BASE)으로 띄운다. 대본 추가
   코스 B 의 문장을 넣어 "오프라인으로 처리했어요." 가 나오는지 본다.
2. 로컬 백엔드(사람이 미리 할 일 3 이 된 경우). 대본의 '로컬 백엔드' 명령으로 서버와 앱을 띄우고 기본 코스 1 의
   문장을 넣는다. 끝나면 `pkill -f "uvicorn main:app --port 8000"`.

### G-7. 결과 표 (세션이 채운다)

| # | 항목 | 기대(대본) | 결과 | 시간 |
|---|------|-----------|------|------|
| 0-1 | 시연 레이아웃 실행 | 네 칸, 칸 사이 즉시 반영 | | |
| 0-2 | 앱 잠금 끔 | | | |
| 0-3 | 오프라인 모델 | 설치됨 | | |
| 0-4 | 시드 넣기 | 300건 안팎, 오늘 일정 2·밀린 태스크 배너, 목표 3개 | | |
| 0-5 | 재실행 20초 | "지난 한 주 회고가 준비됐어요." 알림, 반복 일정 펼침 | | |
| 0-6 | 입력창 눌러 서버 깨우기 | | | |
| 1 | 한 문장 → 일정과 지출 | 내일 15:00 치과 예약 + 9,000원 식비, 두 칸 동시 | | |
| 2 | 포스터 → 일정 | 4건(위 기대값), 방해 요소 없음, 연도 2026 | | |
| 3 | 한 줄 일기 | 지출·끝낸 할 일(헬스 가기)·일정·기분 4개, 저장 뒤 [오전으로] | | |
| 4 | 주간 회고 | 지난주 카드: 지출 비교, 완료 수, 기분 평균·월요일 낮음, 다음 주 제안 | | |
| A | 목표 분해 + 맥락 | "월·화·목요일은 피했어요 · 토요일(또는 금·토요일)에 배치했어요", 태스크가 월·화·목을 피함 | | |
| B | 오프라인 | "오프라인으로 처리했어요.", 내일 08:00 알람 | | |
| C | 되묻기·무호출 | "기록해줘" 되묻기, "오늘 날씨 어때?" 저장 없음 | | |
| D | 원탭 정정 | [오전으로] → 09:00, 같은 문장 재입력 시 처음부터 09:00 | | |
| E | 영수증 | 스타벅스 18,700원 카페, "영수증 인식" | | |
| F | 시간표 | 7건 + 협상의기술 안내 | | |
| G | 뷰 선택 | 주·3일 격자에 월 10:00 팀 회의·화·목 13:00 수업, 가계부 달력·카테고리 | | |
| H | 상대 시각 알람 | 지금 + 1분 알람, 1분 뒤 '물 마시기' 알림 | | |
| I | 개인정보 화면 | 처리방침 1·2절 표시 | | |
| R | 녹화 | 기본 코스 한 번, 파일 저장 | | |
| S | 관람객 사이 정리 | 비움 → 시드 → 회고 알림, 정리 뒤 기본 코스 1 정상 | | |
| X1 | 오프라인 빌드 | "오프라인으로 처리했어요." | | |
| X2 | 로컬 백엔드 | 기본 코스 1 정상(건너뛰면 '건너뜀') | | |

기본 코스 넷의 시간 합이 4분을 넘으면 어디서 길어졌는지 적는다(서버 응답, 화면 이동, 설명).

### G-8. 정리와 기록 (세션)

- 앱을 끄고 G-0 스냅샷으로 되돌린다.

  ```bash
  D=~/Library/Containers/com.ratinum.daily/Data
  rsync -a --delete --exclude '*.litertlm' /tmp/daily_snapshot_g/ "$D/"
  killall -u "$USER" cfprefsd 2>/dev/null || true
  ```

  다시 띄워 원래 기록이 돌아왔는지 사람이 확인하면 `/tmp/daily_snapshot_g` 를 지운다. 리허설 중 걸린 알람·알림
  예약은 모두 지우기 때 취소됐고 복구로 되살아나지 않는다(일정 알림은 앱이 다시 건다).
- `docs/experiments/exhibit_rehearsal_<날짜>.md` 새 파일. 서술형으로 쓰고 다음을 담는다.
  - 실행 조건(커밋, 릴리스 빌드, Railway, 맥 기종)
  - 위 결과 표
  - 포스터 4건의 실제 값
  - 기본 코스 시간
  - 결함 목록. 결함마다 증상, 재현 문장, 화면 또는 로그 줄
  - 녹화 파일 정보
- 대본을 실제에 맞게 고쳤으면 무엇을 고쳤는지 같은 문서에 적는다.
- `docs/experiments/fixtures/README.md` 의 poster_exhibit.png 줄에서 "아직 앱으로 실측하지 않았다"를 실측 결과로 바꾼다.
- `docs/WEEK6_10_HANDOFF.md` 0절 표 아래에 "로컬 범위 G(날짜)" 한 단락을 쓴다.
- 커밋 제목 예: "전시 리허설: 기본 코스 4/4, 추가 코스 ○/9, 포스터 4건, 결함 ○건".

### 실패 대응

| 증상 | 원인 | 할 일 |
|------|------|-------|
| 첫 문장부터 401 | API_KEY 가 BACKEND_API_KEY 가 아니다(Gemini 키 등) | 사람에게 키를 다시 넣게 하고 앱을 다시 띄운다. 키 값은 보지 않는다 |
| 402 | 오늘 문장 상한(100) | Railway 는 다음 날로 미루거나 G-6 의 로컬 백엔드를 `FEATURE_GATES_DISABLED=1` 로 띄워 이어 간다 |
| 회고 알림이 안 온다 | 재실행 뒤 20초가 안 지났거나, 앱이 지난주 회고를 이미 만들었다 | 1분 기다린다. 그래도 없으면 홈 > 주간 회고를 열어 지난주 카드가 있는지 본다. 카드도 없으면 결함으로 적는다 |
| 포스터 결과가 기대와 다르다 | 서버 해석 또는 인식 | 미리보기 내용을 그대로 적고 한 번 더 넣는다. 두 번 다 다르면 결함으로 적고 대본 F(시간표)로 넘어간다 |
| 계획 초안에 맥락 문구가 없다 | 시드가 안 들어갔거나 서버 분해가 실패해 템플릿으로 갔다 | 목표 칸에 시드 목표 3개가 있는지 보고, 로그(`/tmp/exhibit_g.out`)의 decompose 오류를 적는다 |
| 알림이 안 뜬다 | 맥 알림 권한·집중 모드 | 사람이 설정을 확인. 그래도 안 되면 H 를 결함으로 적는다 |
| 스냅샷·복구에서 "Operation not permitted" | 터미널의 다른 앱 데이터 접근 권한 | 시스템 설정 > 개인정보 보호 및 보안 > 앱 관리에서 터미널 허용. 스냅샷이 없으면 G-5 의 모두 지우기는 하지 않는다 |

## 범위 G2. 확인 리허설 (맥북, 약 30분)

목표. 10-06 리허설(범위 G)의 결함 수정과 정기 수입 결정(10-06, 회차는 미리·배분은 그날)이 맥 앱에서 실제로
그렇게 보이는지 확인한다. 전시 대본 전체를 다시 돌리지는 않는다. 고친 곳과 그 주변만 본다. 조건은 G 와 같다(맥
릴리스 빌드, 시연 레이아웃, Railway). 코드는 고치지 않고, 대본 문구만 실제에 맞게 고칠 수 있다.

기준 커밋은 이 범위를 쓴 커밋 이후다(`git log --oneline -1` 의 제목이 "정기 수입 배분은 회차 날짜에" 이후). 서버 코드는
로그 한 줄만 바뀌었으므로 Railway 재배포는 필요 없다.

### 사람이 미리 할 일

범위 G 의 1~2 와 같다. 알림 허용·집중 모드 끔, 터미널에 `read -rs BACKEND_API_KEY && export BACKEND_API_KEY` 뒤
`claude` 시작. 전시 맥의 기록은 G2-0 에서 세션이 복사하고 G2-4 에서 되돌린다.

### G2-0. 준비 (세션)

범위 G 의 G-0 과 같다. 스냅샷 폴더 이름만 `/tmp/daily_snapshot_g2` 로 한다. 바탕화면 시연 폴더가 이미 있으면 복사는
건너뛴다. `daily.db` 가 스냅샷에 없으면 G2-2 의 1(모두 지우기)은 하지 않는다.

### G2-1. 띄우기 (세션)

```bash
cd ~/d-ai-ly/app
flutter run -d macos --release --dart-define=DEMO_STAGE=true --dart-define=API_KEY="$BACKEND_API_KEY" 2>&1 | tee /tmp/exhibit_g2.out
```

### G2-2. 확인 표 (사람이 조작, 세션이 채운다)

| # | 조작 | 기대 | 확인하는 결함 | 결과 |
|---|------|------|---------------|------|
| 1 | 설정 > 기기 기록 모두 지우기 → 설정 > 시연용 데이터 > 넣기 | 넣은 직후 가계부 칸의 예산 카드가 채워져 보인다("예산 설정하기"가 아니다) | 7 | |
| 2 | 앱을 q 로 끄고 다시 띄워 20초 | 회고 알림. 목표 칸에 목표 셋(자격증 시험 합격, 주 3회 헬스 가기, 노트북 바꾸기 40%). 홈에 '첫 목표 달성' 배지 없음 | 2 | |
| 3 | 가계부 칸 [내역] 또는 [달력]에서 이번 달 25일 | 오늘이 25일 전이면 월급 2,600,000원이 25일 날짜로 보인다(예정 수입). 노트북 바꾸기는 여전히 40%. 25일 이후면 월급 회차가 없다(시드가 막음) — 결과에 오늘 날짜를 함께 적는다 | 정기 수입 결정 | |
| 4 | 캘린더 칸 [주] | 오늘이 월요일이 아니어도 이번 주 월요일 10:00 팀 주간 회의가 보이고, 화·목 13:00 데이터베이스 수업 | 4 | |
| 5 | 홈 칸 입력: "내일 오후 3시 치과 예약하고 점심값 9천원 썼어" | 캘린더 내일 15:00 치과 예약, 가계부 9,000원은 오늘 날짜(달력 뷰에서 오늘 칸) | 1 | |
| 6 | 입력: "모레 9시 회의 잡아줘" | "9시를 오후로 등록했어요 [오전으로]" 스낵바가 6초쯤 뒤 저절로 닫힌다 | 3 | |
| 7 | 바로 이어 입력: "1분 뒤에 물 마시기 알람" | 결과 문구가 가려지지 않고 보인다. 1분 뒤 '물 마시기' 알림 | 3 | |
| 8 | 가계부 칸에서 지출 하나를 지운다 | "지출을 지웠어요. [되돌리기]" 스낵바가 6초쯤 뒤 닫힌다 | 3 | |
| 9 | 홈 > 주간 회고 > [이번 주 지금까지 보기] | 카드가 뜬다. "기기에서 만든 기본 회고예요."가 붙으면 세션이 `/tmp/exhibit_g2.out` 에서 `weekly report fallback` 또는 `weekly report offline` 줄을 찾아 그대로 적는다 | 5 | |
| 10 | 앱을 q 로 끄고 닿지 않는 주소 빌드로 띄운다: `flutter run -d macos --release --dart-define=DEMO_STAGE=true --dart-define=API_BASE=http://10.255.255.1:9` → 5 의 문장 | 10초 안팎 뒤 "서버에 닿지 못해 기기에서 처리했어요.", 지출은 오늘 날짜 | 1(오프라인 경로) | |

9 에서 기본 문장이 나왔다면, 로그 줄의 `source=guarded` 는 서버가 숫자 가드로 문장을 버린 것이다. `HTTP 402` 는
상한, `offline` 은 연결 문제다. 어느 쪽인지만 적고 넘어간다.

### G2-3. 기본 코스 한 번 더 (선택)

시간이 있으면 대본 기본 코스 1~4 를 한 번 더 한다. 백업 영상을 다시 찍고 싶으면 범위 G 의 G-4 처럼 녹화하고 파일
이름 끝에 `_2` 를 붙인다. 10-06 영상에서는 1번의 지출이 내일 칸으로 갔으므로, 화면에 그게 보이는 장면이 있으면 다시
찍는 편이 낫다.

### G2-4. 정리와 기록 (세션)

- 앱을 끄고 스냅샷으로 되돌린다(범위 G 의 G-8 과 같다, 폴더만 `_g2`). 원래 기록이 돌아온 것을 사람이 확인하면 스냅샷을
  지운다.
- `docs/experiments/exhibit_rehearsal_2026-10-06.md` 끝(같은 날) 또는 `exhibit_recheck_<날짜>.md` 새 파일에 위 표와
  9 의 로그 줄, 3 의 날짜, 다시 찍었으면 영상 정보를 적는다.
- `docs/WEEK6_10_HANDOFF.md` 0절 표 아래에 "로컬 범위 G2(날짜)" 한 단락.
- 커밋 제목 예: "전시 확인 리허설: 수정 확인 ○/10, 새 결함 ○건".

### 실패 대응

범위 G 의 표와 같다. 덧붙여:

| 증상 | 할 일 |
|------|-------|
| 2 에서 목표가 둘이고 '첫 목표 달성' 배지 | 커밋이 이 범위 이전인지 확인(`git log`). 최신인데도 그러면 오늘 날짜와 함께 결함으로 적는다 |
| 5 의 지출이 여전히 내일 | `/tmp/exhibit_g2.out` 에서 그 입력 전후 줄을 적는다. 앱이 최신 빌드인지(`flutter run` 이 새로 빌드했는지) 먼저 본다 |
| 6·8 의 스낵바가 안 닫힌다 | 몇 초 뒤에도 남는지 적는다. 다른 화면으로 가면 닫히는지도 본다 |

## 범위 H. 코드 프리즈 회귀 (맥북, 11/13 전)

목표. 제안서 일정의 코드 프리즈(11/13) 직전에, 전시에 쓸 커밋 하나를 정하고 그 커밋이 지금까지의 기준을 모두 지키는지
확인한다. 범위 A(10-03)를 넓힌 것이다. 그 뒤 바뀐 것이 많아서다.
- 오프라인 체인: 말줄임표 분할, 규칙 파서, 조각 묶기, 지출 분류
- 지출 날짜(이미 쓴 돈)
- 반복 회차와 정기 수입 배분
- 설정의 처리방침·모두 지우기
- 시드

여기서 통과한 커밋이 '프리즈 커밋'이다. 그 뒤로는 전시를 막는 결함 수정만 한다.

언제. 클라우드 세션의 마지막 코드 변경 뒤, 11/13 전 아무 날. 다시 코드가 바뀌면 H 를 다시 돈다(H-3·H-4 만 다시 해도 된다).

시간. 약 2시간이고 대부분 기다리는 시간이다. 사람이 손댈 일은 처음의 준비와 H-6 의 Railway 확인뿐이다.

코드는 고치지 않는다. 실패는 기록해서 클라우드 세션이 고치고, 고친 뒤 실패한 단계부터 다시 돈다. 평가 기대값
(eval_cases_*.json, compare_50.json)도 고치지 않는다.

### 사람이 미리 할 일

1. `backend/.env` 에 GEMINI_API_KEY 가 있고 FEATURE_GATES_DISABLED 가 없는지(또는 0) 확인한다.
2. 맥 앱에 오프라인 모델이 설치돼 있는지 확인한다(설정 > 오프라인 AI 모델, "설치됨").
3. 터미널에서 Railway 의 BACKEND_API_KEY 를 셸에 넣고, 같은 터미널에서 `claude` 를 시작한다. 값은 채팅에 붙여 넣지
   않는다.

   ```bash
   read -rs BACKEND_API_KEY && export BACKEND_API_KEY
   export BASE_URL=https://d-ai-ly-production-826a.up.railway.app   # 다른 주소면 그 값
   ```

4. 맥 앱의 기록은 세션이 H-0 에서 통째로 복사하고 H-7 에서 되돌린다. H-2 의 통합 테스트 넷(backup·recurrence·saving·
   search)이 앱의 실제 DB 파일(daily.db)을 지우고 시작하기 때문이다.

### 다시 돌 때

10-06 실행은 프리즈 보류였고, 재실행 절차는 아래 범위 H2 다.

### H-0. 준비 (세션)

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
git log --oneline -1                                   # 이 커밋이 프리즈 후보. 해시를 적어 둔다
git status --short                                     # 비어 있어야 한다(로컬 변경이 있으면 멈추고 보고)
cd backend && source venv/bin/activate && pip install -r requirements.txt
cd ../app && flutter pub get
# 앱 데이터 스냅샷(범위 E-3 과 같다. 앱이 꺼져 있어야 한다. 모델 파일 제외)
D=~/Library/Containers/com.ratinum.daily/Data
rm -rf /tmp/daily_snapshot_h && mkdir -p /tmp/daily_snapshot_h
rsync -a --exclude '*.litertlm' "$D/" /tmp/daily_snapshot_h/
find /tmp/daily_snapshot_h -name 'daily.db*' | head
test -n "$BACKEND_API_KEY" && echo "키 있음" || echo "키 없음"
```

- 스냅샷에 `daily.db` 가 없으면 H-2 의 DB 통합 테스트 넷은 하지 않는다. 나머지는 한다.
- "키 없음"이면 H-6 만 건너뛴다.
- 키 값은 어떤 명령으로도 출력하지 않는다.

### H-1. 단위 테스트와 정합 (세션)

```bash
cd ~/d-ai-ly/app && flutter analyze && flutter test
cd ../backend && source venv/bin/activate && python -m pytest -q
cd .. && python3 finetune/parity_golden.py --check
```

통과 기준. 다음을 모두 지킨다.
- analyze 문제 0
- flutter test 408 이상 통과에 1 건너뜀(리플레이 도구)
- pytest 174 이상 통과(셸에 키가 있어도 된다. 테스트가 스스로 지운다)
- parity "OK: 골든 최신"

### H-2. 통합 테스트 (세션, 맥에서)

앱이 꺼진 상태에서 하나씩 돈다. 각 파일이 앱을 새로 빌드해 띄우므로 파일마다 1~2분 걸린다.

```bash
cd ~/d-ai-ly/app
for f in backup_flow recurrence_flow saving_flow search_fts offline_parser; do
  flutter test integration_test/${f}_test.dart -d macos 2>&1 | tail -3
done
# 시간표 Vision(맥의 실제 글자 인식). 앱 컨테이너 tmp 로 사진을 복사한다
C=~/Library/Containers/com.ratinum.daily/Data/tmp && mkdir -p $C
cp ../docs/experiments/fixtures/timetable_grid_sample.jpg $C/
flutter test integration_test/timetable_ocr_test.dart -d macos \
  --dart-define=TIMETABLE_IMAGE=$C/timetable_grid_sample.jpg \
  --dart-define=TIMETABLE_OUT=$C/timetable_ocr.json 2>&1 | tail -3
```

통과 기준. 여섯 파일 모두 "All tests passed". 파일 머리 주석의 실행 예시에 `-d windows` 라고 적힌 것은 예전 기록이다.
맥에서도 같은 테스트다.

recurrence_flow 가 실패하면 10-06 의 두 변경을 먼저 의심한다. 반복 회차를 이번 주 월요일부터 펼치는 것과 정기 수입
배분을 회차 날짜로 미루는 것이다. 실패 메시지의 reason 을 그대로 적는다.

### H-3. 130케이스 (세션)

범위 A 의 A-2 와 같다(로컬 백엔드, `scripts/eval_100.py`, 결과 파일 `scripts/results/eval130_<날짜>_freeze.txt`).

통과 기준. 목표 130/130(되묻기 포함). 실패 문장이 있으면 같은 명령을 한 번 더 돌린다. 두 번 다 실패한 문장만 실패로
적는다. 서버 프롬프트는 10-03 이후 바뀌지 않았으므로, 새 실패는 모델 응답의 흔들림이거나 앱이 아닌 서버 쪽 원인이다.

### H-4. 50문장 D-AI-LY 두 열 (세션)

범위 A 의 A-3 과 같다(COMPARE_HANDOFF.md 의 실행 절차 2·3·5·6단계, 로컬 백엔드, 온라인·오프라인 두 열).

통과 기준. 온라인 50/50, 오프라인 50/50(10-03 6차). 10-05~06 에 오프라인 체인과 지출 날짜 규칙이 바뀌었다.
- 오프라인 열이 떨어지면 그 문장의 결과 JSON 항목(route, calls)을 그대로 적는다.
- 6차 결과(compare_50.md 표)와 문장별로 대조한다.
- compare_50.md 의 표는 고치지 않는다. 결과 파일만 날짜를 붙여 남긴다.

### H-5. (선택) 온디바이스 도전 세트

시간이 있으면 범위 E 의 E-1·E-2 를 한다. 결과 파일 이름 끝에 `_freeze` 를 붙인다. 10-05 맥 재측정(모델 단독 57.7%,
앱 체인 73.1%)과 비교한다. 그 뒤 바뀐 지출 날짜 규칙은 도전 세트 채점(금액만 본다)에 거의 영향이 없을 것이다.
한두 문장 차이는 모델의 실행 간 차이다.

### H-6. 배포본을 프리즈 커밋에 맞추기 (사람 + 세션)

1. 사람이 Railway 대시보드의 Deployments 에서 최근 배포 커밋을 본다. H-0 의 해시와 다르면 Deploy 로 올리고, 끝나면
   세션에 알린다. 백엔드 코드는 10-06 에 로그 한 줄만 바뀌어서, 다르더라도 동작 차이는 없다. 그래도 전시 서버는 프리즈
   커밋으로 맞춘다.
2. 세션이 배포 기능 확인을 돈다(범위 B 의 B-1 과 같은 스크립트, 약 0.003달러).

   ```bash
   cd ~/d-ai-ly/backend && source venv/bin/activate
   python scripts/deploy_check.py --install-suffix=-freeze
   ```

   통과 기준은 "PASS"다. 끝에 나오는 "Redeploy 한 뒤 --after-redeploy" 안내는 이번에는 하지 않는다(볼륨 지속성은 범위 B 에서
   확인했다). 남은 동기화 1건은 `python scripts/deploy_check.py --after-redeploy --install-suffix=-freeze` 로 지운다.

### H-7. 복구 (세션)

```bash
D=~/Library/Containers/com.ratinum.daily/Data
rsync -a --delete --exclude '*.litertlm' /tmp/daily_snapshot_h/ "$D/"
killall -u "$USER" cfprefsd 2>/dev/null || true
```

`flutter run -d macos` 로 띄워 원래 기록이 돌아왔는지 사람이 확인하면 스냅샷을 지운다.

### H-8. 기록과 커밋 (세션)

- `docs/experiments/freeze_<날짜>.md` 새 파일. 서술형으로 쓰고 다음을 담는다.
  - 프리즈 커밋 해시
  - H-1 테스트 수
  - H-2 여섯 파일 결과
  - 130케이스 점수와 실패 문장
  - 50문장 두 열 점수와 떨어진 문장
  - H-5 를 했다면 그 수치
  - Railway 배포 커밋과 deploy_check 결과
- `README.md` 의 '현재 상태' 표에서 테스트 수, 130케이스, 50문장 칸을 이 결과로 바꾸고 날짜를 적는다.
- `docs/WEEK6_10_HANDOFF.md` 0절 표 아래에 "로컬 범위 H(날짜, 프리즈 커밋 ○○○○○○○)" 한 단락을 쓴다.
- 커밋 제목 예: "코드 프리즈 회귀: 테스트 ○ · 통합 6/6 · 130케이스 ○/130 · 50문장 ○/○ · 배포 PASS".
- 실패가 있었다면 프리즈 커밋을 정하지 말고 "프리즈 보류"로 적는다.

### 실패 대응

| 증상 | 할 일 |
|------|-------|
| `git status` 에 로컬 변경 | 커밋되지 않은 변경이 프리즈에 섞인다. 멈추고 사람에게 묻는다 |
| H-1 실패 | 실패 파일과 메시지를 적고 H-2 로 넘어가지 않는다. 클라우드 세션이 고친 뒤 처음부터 |
| H-2 에서 "Operation not permitted"·앱 실행 실패 | 터미널의 다른 앱 데이터 접근 권한(시스템 설정 > 개인정보 보호 및 보안 > 앱 관리), 맥 앱이 이미 떠 있는지 확인 |
| H-2 의 테스트가 앱 DB 를 지운 뒤 실패 | 다음 파일은 각자 DB 를 새로 만들고 시작하므로 그대로 진행한다. 실패 메시지는 적고, 끝에 H-7 로 반드시 복구한다 |
| H-3·H-4 에서 429·402 | `EVAL_DELAY_MS=4000` 을 붙이거나, 로컬 서버를 `FEATURE_GATES_DISABLED=1` 로 그 명령에서만 띄운다 |
| H-6 의 deploy_check 가 404·옛 동작 | 배포 커밋이 프리즈 커밋이 아니다. 사람에게 Deploy 를 다시 부탁한다 |
| 복구 뒤 기록이 비어 있음 | 앱을 끄고 H-7 을 다시. 그래도 비면 스냅샷을 지우지 말고 멈추고 보고 |

## 범위 H2. 코드 프리즈 회귀 재실행 (맥북, 약 50분)

목표. 10-06 범위 H 는 두 가지로 "프리즈 보류"가 됐다(`docs/experiments/freeze_2026-10-06.md`). 클라우드 세션이 둘 다
고쳤으니(c07f1bb), 고친 곳과 서버가 바뀐 데 따른 확인만 다시 하고, 통과하면 그 커밋을 프리즈 커밋으로 정한다.

| 10-06 보류 원인 | 수정 | 이번에 다시 보는 단계 |
|-----------------|------|----------------------|
| 통합 테스트 search_fts 실패 | 테스트 기대값을 'goal'·'expense' 코드로 | H2-2 |
| 130케이스 일기 "라떼 5500원, 기분 최고"에서 기분 누락 | 서버가 일기 기분 표현을 사전으로 받침(`backfill_diary_mood`) | H2-4, 배포본은 H2-3 |

그 밖에 바뀐 것: 서버 테스트가 셸의 키를 스스로 지운다, 배포 확인(deploy_check)에 일기 기분 한 문장이 더해졌다(8항목).
50문장(H-4)은 입력바 모드라 이번 변경과 무관하고 10-06 에 50/50 이었으므로 하지 않는다. 도전 세트(H-5)도 하지 않는다.

코드와 평가 기대값은 고치지 않는다. 실패하면 기록하고 멈춘다(클라우드 세션이 고친 뒤 다시 H2).

### 사람이 미리 할 일

1. 10-06 에 맥 작업 트리에 남은 `docs/DEMO_TALK.md` 편집을 남길 거면, 그 맥에서 먼저 커밋·푸시한다. 그래야 프리즈 커밋에
   들어간다. 남기지 않을 거면 그대로 둔다(세션은 손대지 않는다).
2. `backend/.env` 에 GEMINI_API_KEY 가 있고 FEATURE_GATES_DISABLED 가 없는지(또는 0) 확인한다.
3. Railway 대시보드에서 백엔드를 최신 커밋으로 올릴 준비를 한다(H2-3 에서 세션이 알려 주면 Deploy).
4. 같은 터미널에서 키를 넣고 `claude` 를 시작한다. 값은 채팅에 붙여 넣지 않는다.

   ```bash
   read -rs BACKEND_API_KEY && export BACKEND_API_KEY
   export BASE_URL=https://d-ai-ly-production-826a.up.railway.app   # 다른 주소면 그 값
   ```

### H2-0. 준비 (세션)

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
git log --oneline -1          # 프리즈 후보. c07f1bb 이후여야 한다. 해시를 적어 둔다
git status --short
```

`git status` 에 나와도 되는 것은 10-06 과 같은 두 종류뿐이다.
- CocoaPods 가 만든 맥·iOS 빌드 설정 변경: `macos/`·`ios/` 아래의 xcconfig, project.pbxproj, contents.xcworkspacedata,
  Podfile.lock, swiftpm 폴더
- 사람이 미리 할 일 1 에서 남겨 둔 `docs/DEMO_TALK.md`

그 밖의 변경이 있으면 멈추고 묻는다. 이 변경들은 커밋에 넣지 않는다.

```bash
cd backend && source venv/bin/activate && pip install -r requirements.txt
cd ../app && flutter pub get
# 앱 데이터 스냅샷 — search_fts 통합 테스트가 앱의 실제 daily.db 를 지우고 시작한다. 앱이 꺼져 있어야 한다
D=~/Library/Containers/com.ratinum.daily/Data
rm -rf /tmp/daily_snapshot_h2 && mkdir -p /tmp/daily_snapshot_h2
rsync -a --exclude '*.litertlm' "$D/" /tmp/daily_snapshot_h2/
find /tmp/daily_snapshot_h2 -name 'daily.db*' | head
test -n "$BACKEND_API_KEY" && echo "키 있음" || echo "키 없음"
```

- 스냅샷에 `daily.db` 가 없으면 H2-2 를 하지 않고 멈추고 보고한다(맥 앱의 기록이 지워진다).
- "키 없음"이면 사람이 미리 할 일 4 를 다시 하게 한다.
- 키 값은 어떤 명령으로도 출력하지 않는다. `env`·`set -x` 도 쓰지 않는다.

### H2-1. 단위 테스트와 정합 (세션)

```bash
cd ~/d-ai-ly/app && flutter analyze && flutter test
cd ../backend && source venv/bin/activate && python -m pytest -q      # 키가 셸에 있어도 된다
cd .. && python3 finetune/parity_golden.py --check
```

통과 기준. 다음을 모두 지킨다.
- analyze 문제 0
- flutter test 408 이상 통과에 1 건너뜀
- pytest 174 이상 통과
- parity "OK: 골든 최신"

### H2-2. search_fts 통합 테스트 (세션, 맥)

```bash
cd ~/d-ai-ly/app
flutter test integration_test/search_fts_test.dart -d macos 2>&1 | tail -3
```

통과 기준. "All tests passed"(2개). 실패하면 실패 줄(행 번호, Expected·Actual)을 그대로 적는다.

### H2-3. 배포본을 후보 커밋으로 (사람 + 세션)

1. 세션이 사람에게 H2-0 의 해시를 알려 준다. 사람은 Railway 의 Deployments 에서 최근 배포 커밋이 그 해시인지 본다. 아니면
   Deploy 로 올리고 기동이 끝나면 세션에 알린다. 이번에는 서버 코드가 바뀌었으므로 반드시 올린다.
2. 세션이 배포 확인을 돈다. 같은 날 10-06 에 `-freeze` 를 썼다면 회고 상한이 차 있으므로 접미사를 바꾼다. 값이 `-` 로
   시작하므로 `=` 로 붙여 쓴다.

   ```bash
   cd ~/d-ai-ly/backend && source venv/bin/activate
   python scripts/deploy_check.py --install-suffix=-freeze2
   python scripts/deploy_check.py --after-redeploy --install-suffix=-freeze2    # 남은 동기화 1건 지우기
   ```

통과 기준. 첫 명령이 "PASS"이고, 새로 더해진 "일기 기분: [... 'record_mood']" 줄이 ✅ 다. 이 줄만 ❌ 면 배포가 옛 커밋이다.
1 로 돌아간다. 두 번째 명령의 "재배포 뒤에도 동기화 사본이 남아 있었다"는 이번에는 재배포 확인이 아니라 남은 1건을
지웠다는 뜻이다.

### H2-4. 130케이스 (세션, 로컬 백엔드)

범위 A 의 A-2 와 같다. 결과 파일은 `backend/scripts/results/eval130_<날짜>_freeze2.txt` 다.

통과 기준. 130/130(되묻기 포함). 일기 "오늘 카페에서 라떼 5500원, 기분 최고"가 통과해야 한다. 다른 문장이 실패하면 한 번
더 돌려 두 번 다 실패한 것만 실패로 적는다(`_freeze2_rerun.txt`). 10-06 실행에서 일기 15문장 중 서버 보정이 바꿀 수 있는
문장은 정답에 record_mood 가 필수인 문장뿐이었으므로, 이 보정 때문에 새로 실패할 문장은 없어야 한다.

### H2-5. 복구 (세션)

```bash
D=~/Library/Containers/com.ratinum.daily/Data
rsync -a --delete --exclude '*.litertlm' /tmp/daily_snapshot_h2/ "$D/"
killall -u "$USER" cfprefsd 2>/dev/null || true
```

`flutter run -d macos` 로 띄워 원래 기록이 돌아왔는지 사람이 확인하면 스냅샷을 지운다.

### H2-6. 기록과 커밋 (세션)

- `docs/experiments/freeze_2026-10-06.md` 끝에 "재실행(날짜)" 절을 더한다. 다음을 담는다.
  - 후보 커밋 해시
  - H2-1 테스트 수
  - search_fts 결과
  - Railway 배포 커밋과 deploy_check 8항목
  - 130케이스 점수
  - 판정: 모두 통과면 "프리즈 커밋 ○○○○○○○"
- 모두 통과했으면 `README.md` 의 '현재 상태' 표에서 다음을 바꾼다.
  - 130케이스 칸과 테스트 칸
  - 일정 칸에 "프리즈 커밋 ○○○○○○○(날짜)"를 더한다
- `docs/WEEK6_10_HANDOFF.md` 0절 표 아래에 "로컬 범위 H2(날짜)" 한 단락을 쓴다.
- 이 기록 커밋에는 H2-0 의 CocoaPods 변경과 `docs/DEMO_TALK.md` 를 넣지 않는다(`git add` 에 파일을 하나씩 지정한다).
- 커밋 제목 예: "코드 프리즈 확정: ○○○○○○○ · 130케이스 130/130 · search_fts 통과 · 배포 PASS".
- 하나라도 실패하면 "프리즈 보류(재실행)"로 적고 실패 내용을 남긴다.

### 실패 대응

| 증상 | 할 일 |
|------|-------|
| `git status` 에 위 두 종류 밖의 변경 | 멈추고 사람에게 묻는다 |
| H2-1 실패 | 실패 파일·메시지를 적고 멈춘다 |
| H2-2 에서 앱 실행 실패·"Operation not permitted" | 맥 앱이 떠 있으면 끈다. 터미널의 다른 앱 데이터 접근 권한(시스템 설정 > 개인정보 보호 및 보안 > 앱 관리) |
| deploy_check 에서 회고 첫 호출 402 | 같은 날 같은 접미사를 썼다. `--install-suffix=-freeze3` 으로 다시 |
| deploy_check 의 일기 기분 줄만 ❌ | 배포가 옛 커밋이다. 사람에게 Deploy 를 다시 부탁하고 기동 뒤 다시 |
| 130케이스에서 429·402 | `EVAL_DELAY_MS=4000` 을 붙이거나, 그 명령에서만 `FEATURE_GATES_DISABLED=1` 로 로컬 서버를 띄운다 |
| 복구 뒤 기록이 비어 있음 | 앱을 끄고 H2-5 를 다시. 그래도 비면 스냅샷을 지우지 말고 멈추고 보고 |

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
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '범위 E' 만 맡는다. 맥북에서만 하고 키는 필요 없다.
'사람이 미리 할 일' 1~3 은 내가 끝냈다. E-0 으로 커밋을 확인하고 E-1 로 도전 세트를 돌려 채점한 뒤 E-2
리플레이까지 해줘. 그다음 E-3 은 스냅샷부터 만들고, 확인 표 1번부터 내가 할 조작을 하나씩 알려줘. 내가
결과를 말하면 결과 칸을 채우고, 끝나면 반드시 복구까지 해. 스냅샷에 daily.db 가 없으면 5번(실제 지우기)은
하지 마. 앱 보정 규칙·정책·기본값·설정 화면 코드는 고치지 말고, 결과가 이상하면 멈추고 보고해. 끝나면
'기록과 커밋'대로 문서를 만들고 커밋·푸시한 뒤 모델 단독 점수, 앱 체인 점수, 지연 중앙값, 두 정책 비교,
E-3 결과를 보고해줘.
```

범위 G

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '범위 G' 와 docs/EXHIBIT_SCRIPT.md 만 맡는다. '사람이 미리
할 일' 1~4 는 내가 끝냈고 BACKEND_API_KEY 는 이 셸에 넣어 뒀다. 값을 출력하거나 파일·커밋에 쓰지 말고 env·set -x
도 쓰지 마. G-0 으로 스냅샷부터 만들고, G-1 부터 순서대로 내가 할 조작과 칠 문장을 하나씩 알려줘. 내가 결과를
말하면 G-7 결과 표를 채워. 코드는 고치지 말고 결함은 기록만 해. 대본 문구가 실제 화면과 다르면 대본을 고쳐도
된다. 스냅샷에 daily.db 가 없으면 모두 지우기는 하지 마. 끝나면 G-8 대로 복구하고 기록·커밋·푸시한 뒤 결과
요약과 결함 목록을 보고해줘.
```

범위 G2

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '범위 G2' 와 docs/EXHIBIT_SCRIPT.md 만 맡는다. 사람이 미리 할 일은
끝냈고 BACKEND_API_KEY 는 이 셸에 넣어 뒀다. 값을 출력하거나 파일·커밋에 쓰지 말고 env·set -x 도 쓰지 마. G2-0 으로
스냅샷부터 만들고, G2-2 표의 1번부터 내가 할 조작과 칠 문장을 하나씩 알려줘. 내가 결과를 말하면 결과 칸을 채우고,
9번에서 기본 문장이 나오면 로그 줄을 찾아 적어. 코드는 고치지 말고 결함은 기록만 해. 끝나면 G2-4 대로 복구하고
기록·커밋·푸시한 뒤 결과를 보고해줘.
```

범위 H

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '범위 H' 만 맡는다. '사람이 미리 할 일' 1~4 는 내가 끝냈고
BACKEND_API_KEY·BASE_URL 은 이 셸에 넣어 뒀다. 값을 출력하거나 파일·커밋에 쓰지 말고 env·set -x 도 쓰지 마. H-0 에서
프리즈 후보 커밋과 git status 를 확인하고 스냅샷부터 만든 뒤 H-1 부터 순서대로 해줘. H-5 는 시간이 남으면 할지 나에게
물어봐. H-6 의 Railway 확인은 내가 하니 그 앞에서 알려줘. 코드와 평가 기대값은 고치지 말고, 실패하면 '실패 대응'대로
기록하고 멈춰. 끝나면 H-7 로 복구하고 H-8 대로 기록·커밋·푸시한 뒤 결과를 보고해줘.
```

범위 H2

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '범위 H2' 만 맡는다. '사람이 미리 할 일' 1~4 는 내가 끝냈고
BACKEND_API_KEY·BASE_URL 은 이 셸에 넣어 뒀다. 값을 출력하거나 파일·커밋에 쓰지 말고 env·set -x 도 쓰지 마. H2-0 에서
후보 커밋과 git status 를 확인하고(허용된 두 종류 밖의 변경이 있으면 멈춰) 스냅샷부터 만든 뒤 H2-1 부터 순서대로 해줘.
H2-3 의 Railway Deploy 는 내가 하니 해시를 알려 주고 기다려. 코드와 평가 기대값은 고치지 말고, 실패하면 '실패 대응'대로
기록하고 멈춰. 끝나면 H2-5 로 복구하고 H2-6 대로 기록·커밋·푸시한 뒤(CocoaPods 변경과 DEMO_TALK.md 는 넣지 마) 결과를
보고해줘.
```

범위 F

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '0. 준비', '범위 F' 만 맡는다. 프롬프트와
채점기는 고치지 마. 재평가를 돌리고, 새로 실패한 문장이 재현되면 멈추고 보고해줘.
```

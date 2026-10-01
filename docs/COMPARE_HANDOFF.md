# 비교 실험 자동 실행 인계 — 맥북 로컬 세션용

이 문서는 타 앱 비교 50문장 실험의 D-AI-LY 두 열(온라인·오프라인)과 Gemini Flash 단독
대조군 열을 맥북 로컬 Claude Code 세션이 돌리기 위한 것이다. 로컬 세션은 아래 범위만
맡는다. 그 밖의 일(보고서, Notion, 데모 리허설, CI 설정, 백엔드 배포, 새 기능)은 건드리지
않는다. 실험 자체를 막는 버그가 있을 때만 예외.

## 범위

- [experiments/compare_50.md](experiments/compare_50.md) 의 '자동 실행' 절대로 세 열을
  돌리고, 결과 JSON 과 채점 출력을 `docs/experiments/compare_50/` 아래에 남긴다.
- 채점 결과를 compare_50.md 의 종합 비교표와 문장별 기록 표에 옮겨 적는다. 상대 앱 세 열
  (Google 캘린더, Dola, Apple 캘린더)은 사람이 하므로 비워 둔다.
- 하네스·채점기가 틀렸을 때만 고친다. 앱 해석 규칙(korean_datetime, harmonizer,
  dispatcher)은 고치지 않는다. 틀린 문장은 그대로 기록하고 이유를 적는다. 그것이 실험
  결과다.
- 두 번째 실행(2026-09-30 실측 뒤 규칙 수정을 반영한 재실행)도 같은 절차다. 결과 파일
  이름은 날짜로 갈리므로 첫 실측을 덮어쓰지 않는다. 같은 날 다시 돌리면 `daily_<날짜>_2`
  로 이름을 바꿔 둘 다 남긴다. compare_50.md 의 종합 비교표는 최신 실측으로 채우고,
  '결과' 절에 첫 실측과의 차이(유형별 점수·H 횟수)를 한 줄로 적는다.
- 끝나면 `main-7mgmo9` 에 커밋·푸시한다. 커밋 제목·본문·코드·문서에 AI 어시스턴트의
  모델명을 쓰지 않는다. 하네스가 붙이는 `Co-Authored-By` / `Claude-Session` 트레일러는
  기존 커밋과 같이 그대로 둔다. 앱이 쓰는 모델(gemini-3.5-flash-lite, FunctionGemma 270M)은
  이 규칙의 대상이 아니다.

## 사전 조건 (사용자가 세션 시작 전에 확인)

- `~/d-ai-ly` 에 저장소가 있고 `main-7mgmo9` 브랜치다.
- `backend/.env` 에 `GEMINI_API_KEY` 가 있다. `BACKEND_API_KEY` 는 비워 둔다(로컬은 인증 off).
- 백엔드 venv 가 있다(`backend/venv`). 없으면 세션이 만든다.
- 시연 빌드에서 설정 > 오프라인 AI 모델이 "설치됨" 이다. 아니면 앱을 띄워 다운로드
  (289MB, Wi-Fi 필요)한 뒤 세션을 시작한다. 모델 파일은 앱 지원 디렉터리에 있고
  하네스가 같은 경로를 읽는다.
- Wi-Fi 는 켠 채로 둔다. 오프라인 열은 온디바이스 체인을 직접 부르므로 끄지 않는다.

## 실행 절차

세션이 아래를 순서대로 한다. 한 단계가 실패하면 다음으로 넘어가지 말고 '실패 대응'을 본다.

1. 최신 코드
   ```bash
   cd ~/d-ai-ly && git pull origin main-7mgmo9
   ```
2. 로컬 백엔드를 백그라운드로 띄우고 살았는지 확인
   ```bash
   cd ~/d-ai-ly/backend && source venv/bin/activate && \
     nohup uvicorn main:app --port 8000 > /tmp/backend.log 2>&1 &
   sleep 3 && curl -s http://127.0.0.1:8000/health
   ```
   venv 가 없으면 `python3 -m venv venv && source venv/bin/activate && pip install -r requirements.txt`.
3. D-AI-LY 두 열. 맥 앱은 샌드박스라 저장소 경로와 `/tmp` 를 읽고 쓸 수 없다. 문장 파일을
   앱 컨테이너의 tmp 로 복사해 넣고 결과도 거기로 받은 뒤 꺼낸다.
   ```bash
   C=~/Library/Containers/com.ratinum.daily/Data/tmp
   cp ~/d-ai-ly/docs/experiments/compare_50.json $C/
   cd ~/d-ai-ly/app
   flutter test integration_test/compare_50_test.dart -d macos \
     --dart-define=API_BASE=http://127.0.0.1:8000 \
     --dart-define=COMPARE_CASES=$C/compare_50.json \
     --dart-define=COMPARE_OUT=$C/compare_daily.json 2>&1 | tee /tmp/compare_daily.log
   cp $C/compare_daily.json /tmp/compare_daily.json
   ```
   첫 빌드 1~3분, 실행 59문장 온라인 + 55문장 오프라인으로 2~10분(2026-09-30 실측은 빌드
   제외 1분 16초). 로그에 `offline model available: true` 가 나와야 한다. `false` 면 모델
   미설치다(사전 조건).
4. Gemini Flash 단독 열
   ```bash
   cd ~/d-ai-ly && source backend/venv/bin/activate && \
     python3 finetune/compare_gemini_bare.py --today $(date +%F) -o /tmp/compare_gemini_bare.json
   ```
5. 채점
   ```bash
   cd ~/d-ai-ly
   python3 finetune/compare_score.py /tmp/compare_daily.json --md | tee /tmp/compare_daily_score.txt
   python3 finetune/compare_score.py /tmp/compare_gemini_bare.json --md | tee /tmp/compare_gemini_bare_score.txt
   ```
6. 결과 보존
   ```bash
   D=$(date +%F); mkdir -p docs/experiments/compare_50
   cp /tmp/compare_daily.json docs/experiments/compare_50/daily_$D.json
   cp /tmp/compare_daily_score.txt docs/experiments/compare_50/daily_$D.txt
   cp /tmp/compare_gemini_bare.json docs/experiments/compare_50/gemini_bare_$D.json
   cp /tmp/compare_gemini_bare_score.txt docs/experiments/compare_50/gemini_bare_$D.txt
   ```
7. compare_50.md 채우기
   - 종합 비교표의 Gemini Flash 단독·D-AI-LY 온라인·D-AI-LY 오프라인 열에 `--md` 출력의
     유형별 점수와 Q·H 횟수를 적는다. 상대 앱 세 열은 비워 둔다.
   - 문장별 기록 표의 같은 세 열에 ○/×/Q/H 를 적고, × 인 문장은 채점기가 찍은 이유를
     비고에 한 줄로 옮긴다.
   - '결과' 절에 기준일, 백엔드(로컬), 모델 상태, 응답 ms 중앙값·최대·3초 초과 건수를 적는다.
     문장은 서술형으로, 굵은 글씨 없이.
8. 백엔드 내리고 커밋·푸시
   ```bash
   pkill -f "uvicorn main:app"
   cd ~/d-ai-ly && git checkout app/pubspec.lock
   git add docs/experiments && git commit -m "비교 실험 D-AI-LY·Gemini 단독 열 실측 결과 (기준일 YYYY-MM-DD)"
   git push -u origin main-7mgmo9
   ```
   커밋 본문에 유형별 합계 세 열과 틀린 문장 번호를 적는다.

## 상대 앱 열 (Siri · Google 캘린더 · Dola)

D-AI-LY 열과 따로 돈다. 스크립트는 `finetune/compare_calendar_apps.py` 이고, 문장은
[experiments/compare_50_other_apps.md](experiments/compare_50_other_apps.md) 의 원문·Siri 명령형
열을 읽는다. 가계부 문장(G1~G5)은 넣지 않는다. 채점 근거는 응답 문구가 아니라 맥 캘린더
앱에 실제로 생긴 일정이다.

사전 조건(사용자가 한 번 해 둔다):

- 맥 캘린더 앱에 iCloud 와 Google 계정을 둘 다 추가한다. Siri 일정은 iCloud(기본 캘린더),
  Gemini·Dola 일정은 Google 캘린더로 들어오고, 스크립트는 둘 다 읽는다.
- 시스템 설정 > Apple Intelligence 및 Siri 에서 Siri 를 켜고 언어를 한국어로, 손쉬운 사용 >
  Siri 에서 '타이핑으로 Siri 사용'을 켠다.
- 크롬에서 gemini.google.com 에 같은 Google 계정으로 로그인하고, 설정 > 연결된 앱에서
  Google Workspace(캘린더)를 켠다. 문장 하나("내일 오후 3시 치과 일정 추가해줘")를 손으로
  넣어 Google 캘린더에 들어오는지 먼저 확인한다.
- Claude Code 를 실행하는 터미널 앱에 손쉬운 사용·화면 기록·자동화(Calendar, System Events)
  권한을 준다(데모 리허설 때와 같다).
- 실험 전에 다른 기기에서 일정이 새로 생기지 않게 한다. 스크립트는 '이 문장 뒤에 새로 생긴
  일정'을 그 문장의 결과로 본다.

실행(세션이 순서대로):

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
D=$(date +%F); O=docs/experiments/compare_50
# 1) Siri 1차(원문) — 대부분 미처리가 정상이다
python3 finetune/compare_calendar_apps.py --app siri --pass raw -o $O/siri_raw_$D.json --cleanup
# 2) Siri 2차(명령형, F 제외 44문장)
python3 finetune/compare_calendar_apps.py --app siri --pass cmd -o $O/siri_cmd_$D.json --cleanup
# 3) Google 캘린더(Gemini 앱). 동기화가 늦어 문장당 최대 60초
python3 finetune/compare_calendar_apps.py --app gemini -o $O/gcal_$D.json --cleanup
# 4) Dola — 사람이 카카오톡에 붙여 넣고 Enter(q=되묻기, u=미처리). 사용자에게 맡긴다
python3 finetune/compare_calendar_apps.py --app manual --mode-name dola -o $O/dola_$D.json --cleanup
```

검토와 채점:

- 자동 모드(Siri·Gemini)는 새 일정이 없던 문장에 `review: true` 와 캡처 경로(`shot`)를 남긴다.
  캡처를 열어 되물었으면 `"q": true`, 문장을 요청으로 받지 않았으면(검색·잡담·무반응)
  `"unhandled": true` 로 고친다. F 유형은 미처리여도 ○ 다.
- 25번(알람만)은 캘린더에 남지 않는다. 시계 앱에 알람이 생겼으면 `calls` 에
  `{"name": "set_alarm", "arguments": {"label": "알람", "time": "HH:MM"}}` 을 손으로 적는다.
- 채점은 같다. 상대 앱 모드에서는 30·36 의 지출 기대를 자동으로 뺀다.
  ```bash
  for f in siri_raw siri_cmd gcal dola; do python3 finetune/compare_score.py $O/${f}_$D.json --md | tee $O/${f}_$D.txt; done
  ```
- 출력의 U 는 미처리 건수다. compare_50.md 종합 비교표의 해당 열과 '미처리 건수' 줄, 문장별
  기록 표를 채운다. 캡처는 커밋하지 않는다(`/tmp/compare_shots`).

이 절의 실패 대응:

- 스크립트가 `Not authorized to send Apple events` 로 멈춤 — 자동화 권한. 같은 터미널에서
  `osascript -e 'tell application "Calendar" to get name of calendars'` 를 손으로 한 번 돌려
  허용한다.
- Siri 창이 안 뜨거나 붙여 넣기가 다른 창으로 감 — '타이핑으로 Siri 사용'이 꺼져 있다.
  켜고 `--ids 1` 로 한 문장만 시험한다.
- Gemini 가 일정을 만들지 않고 "캘린더에 연결할까요?"라고 물음 — 연결된 앱 설정이 꺼져 있다.
  사전 조건을 다시 한다. 문장마다 물으면 그 열은 중단하고 사용자에게 알린다.
- Google 일정이 맥 캘린더에 늦게 들어와 다음 문장 결과로 섞임 — `--wait 120` 으로 늘린다.
  결과의 `events` 에 제목이 남으므로 섞였는지 확인할 수 있다.
- 터미널에 손쉬운 사용·화면 기록 권한이 없으면 Siri 입력이 `키스트로크를 보내도록 허용되지
  않습니다 (1002)`, 캡처가 `could not create image from display` 로 실패한다. 시스템 설정 >
  개인정보 보호 및 보안에서 터미널 앱을 켜고 터미널을 다시 연다. 화면이 잠기면(자리 비움)
  Siri 패널이 뜨지 않고 캡처가 배경화면만 찍히므로, 실행 중에는 `caffeinate -d -i -u` 로
  감싸고 잠금 화면 시간을 늘린다(2026-10-01 실측에서 두 번 겪음).
- Siri 입력창은 보통 창이 아니라 알림 센터(NotificationCenter)의 패널이라 `open -a Siri` 뒤에도
  최전면은 터미널이고 Cmd+V 가 터미널(Claude Code 입력창)로 간다. 스크립트는 손쉬운 사용 API 로
  그 텍스트 필드에 값을 넣고 AXConfirm 으로 제출한다. Esc 도 터미널로 가므로 Siri 는 `quit`
  으로 닫고 다시 연다(quit 직후의 open 은 무시되기도 해 몇 번 재시도한다).
- Gemini 열에서 처음 `tell application "Google Chrome"` 을 쓰면 "'터미널'에서 'Google Chrome'을
  제어하려고 합니다" 대화상자가 뜨고 그동안 명령이 멈춘다. 허용을 누른다. Chrome 은 Cmd+V
  키 입력을 받지 않는 경우가 있어 스크립트는 수정 > 붙여넣기 메뉴를 접근성으로 누른다.
  Chrome 이 없으면 `COMPARE_BROWSER=Safari` 로 바꿀 수 있으나 2026-10-01 에는 Safari 창이
  앞에 오지 않아 쓰지 못했다.
- Google 캘린더 일정이 맥 캘린더에 몇 분이 지나도 안 보임 — AppleScript 의 `reload calendars`
  로는 Google(CalDAV) 계정이 갱신되지 않는다. 스크립트는 폴링마다 캘린더 앱의 보기 > 캘린더
  새로 고침 메뉴를 접근성으로 눌러 강제 동기화한다(그러면 20~30초 안에 들어온다). 캘린더
  앱이 떠 있어야 하며 최전면일 필요는 없다.
- 뒤 문장에서 "…이벤트가 이미 있습니다. 그래도 일정을 설정할까요?"(Siri)처럼 앞 문장의 일정과
  겹쳐 되묻는 경우 — `--cleanup` 은 문장마다 즉시 지우도록 고쳤다(2026-10-01). 그래도 나오면
  실험 전에 캘린더에 같은 시각의 일정이 없는지 본다.

## 실패 대응

- 하네스가 `COMPARE_CASES` 없다고 멈춤 — 3단계의 `cp` 를 빠뜨렸거나 경로가 다르다. 3단계를 다시.
- 하네스가 `PathAccessException … Operation not permitted` 로 멈춤 — 맥 앱 샌드박스가 컨테이너
  밖 파일을 막은 것이다. 3단계처럼 문장 파일을 컨테이너 tmp 로 복사하고 출력도 거기로 받는다.
- 온라인 열 전부 `error dio 401` — 로컬 `.env` 에 `BACKEND_API_KEY` 가 들어 있다. 지우고
  백엔드 재시작. Railway 로 돌리는 경우에만 `--dart-define=API_KEY=<BACKEND_API_KEY>` 를 준다.
- 온라인 열 전부 `error dio connectionError` — 백엔드가 안 떠 있다. `/tmp/backend.log` 확인.
- 온라인 열이 어느 번호부터 전부 `error dio 402` — 백엔드 기능 게이트의 parse 일일 상한
  (`backend/config/feature_gates.json` 의 `per_day` 100)에 걸린 것이다. 같은 날 두 번째 실행
  부터 난다. 로컬 백엔드는 `backend/.env` 에 `FEATURE_GATES_DISABLED=1` 을 넣고 재시작한 뒤
  `COMPARE_MODES=online` 으로 다시 돌린다(실험용 로컬에서만. Railway 에는 넣지 않는다).
  402 로 끝난 번호만 새 결과로 바꿔 넣는다.
- 온라인 열이 몇 건만 `error dio 503` 이나 `rejected` — Gemini 과부하다. 그 번호만 기록 표에
  '재시도'로 적고 `COMPARE_MODES=online` 으로 한 번 더 돌려 그 번호 결과만 바꿔 넣는다.
  두 번째도 실패면 × 로 두고 이유를 적는다.
- `offline model available: false` — 모델 미설치. 시연 빌드를 띄워 설정 > 오프라인 AI 모델
  다운로드 후 다시. 하네스에서 다운로드를 시도하지 않는다.
- 오프라인 열 경로가 전부 `rules` — 모델이 있는데 로드가 안 된 것이다. `/tmp/compare_daily.log`
  에서 `FunctionGemma` 줄을 본다. 고치지 말고 결과와 로그를 그대로 남기고 사용자에게 알린다.
- 채점기가 `unknown date rule` 로 멈춤 — compare_50.json 의 규칙 오타. 그 문장만 고치고 다시
  채점. 이 수정은 커밋에 포함한다.
- Gemini 단독 스크립트가 `GEMINI_API_KEY 가 없다` — venv 를 활성화하지 않았거나 `.env` 위치가
  `backend/` 가 아니다.
- 기대값이 명백히 틀렸다고 판단되는 문장(예: 규칙 해석 차이) — 고치지 말고 비고에 적는다.
  기대값 수정은 사용자가 결정한다.

## 클로드 코드 터미널에서 시작하는 법

터미널(Terminal, iTerm2 등)에서:

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
claude --model fable --effort ultracode
```

세션이 열리면 아래를 그대로 붙여 넣는다. 범위 제한이 첫 문장에 있어야 세션이 다른 일로
번지지 않는다.

```
이 세션은 docs/COMPARE_HANDOFF.md 의 범위만 맡는다. 데모 리허설·보고서·Notion·배포·새 기능은
건드리지 않는다. 문서를 먼저 읽고 '실행 절차' 1~8단계를 순서대로 진행해줘. 앱 해석 규칙은
고치지 말고, 틀린 문장은 이유와 함께 그대로 기록해. 한 단계가 실패하면 '실패 대응'대로
하고, 거기 없는 문제는 멈추고 나에게 물어봐. 끝나면 유형별 합계 세 열과 틀린 문장 번호를
보고해줘.
```

세션이 중간에 멈추고 묻는 경우는 위 '실패 대응'에 없는 문제일 때만이다. 7단계까지 끝나면
compare_50.md 의 표가 채워져 있고 8단계에서 푸시된다. 푸시 뒤 CI 여섯 잡은 결과 파일만
바뀌므로 그대로 통과해야 한다.

이 세션이 끝나면 남는 일은 상대 앱 세 열(Google 캘린더, Dola, Apple 캘린더)을 사람이 같은
문장으로 넣어 채점하는 것과, 그 뒤 4주차 보고서를 제목 → 개요 → 비교표 순으로 쓰는 것이다.
둘 다 이 세션 범위 밖이다.

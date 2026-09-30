# 데모 리허설 인계 — 맥북 로컬 세션용

이 문서는 4주차 데모 리허설을 **맥북 로컬 Claude Code 세션**이 이어받기 위한 것이다.
로컬 세션은 아래 범위만 맡는다. 그 밖의 일(보고서, Notion, CI 설정, 백엔드 배포,
새 기능)은 건드리지 않는다 — 데모를 막는 버그가 그쪽에 있을 때만 예외.

## 범위

- 시연 빌드(DEMO_STAGE)를 맥에서 직접 띄워 [DEMO_SCRIPT.md](DEMO_SCRIPT.md) 의
  남은 리허설 항목을 실행하고, 기대와 다른 것을 고친다.
- 고친 뒤에는 `flutter analyze` · `flutter test` 를 통과시키고 `main-7mgmo9` 에 커밋·푸시한다.
  대본의 기대값이 바뀌면 DEMO_SCRIPT.md 도 같이 고친다.
- 커밋 제목·본문·코드·문서에 AI 어시스턴트의 모델명을 쓰지 않는다. 하네스가 붙이는
  `Co-Authored-By` / `Claude-Session` 트레일러는 기존 커밋과 같이 그대로 둔다. 앱이 쓰는
  모델(gemini-3.5-flash-lite, FunctionGemma 270M)은 이 규칙의 대상이 아니다.

## 현재 상태 (2026-09-27, 커밋 `24757cc` 이후)

끝난 항목:

- ① 자연어 한 문장 → 일정·지출 동시 등록 — 통과. 처음 401 은 `API_KEY` 에 Gemini 키를
  넣은 탓이었다(아래 실행 명령 참고).
- ⑥ "모레 9시 회의 잡아줘" 원탭 정정 — **온라인만** 통과. 오프라인은 아직.
- "다음주 목요일 3시 회의" — 월요일 시작 주 계산으로 돌아오는 목요일에 들어감.
- 일정 행 메뉴(수정·삭제) 여백·테두리, 삭제 확인 + 되돌리기, 스낵바가 입력창 위에 뜸,
  시트·다이얼로그·설정이 칸 안에만 뜸, 홈의 '넛지' → '알림'.

리허설 ③~⑤·체크리스트 (2026-09-27 오후, 맥북 로컬 세션, 로컬 백엔드 `127.0.0.1:8000`):

- ③ 영수증 OCR — 통과. 사진 선택 → 행 생성 2초 남짓, 사용처·합계 한 행. 출처가 화면
  어디에도 안 보이던 것을 고쳐 지출 행 부제에 "· 영수증 인식"을 붙였다.
- ④ 오프라인 폴백 — 두 번 통과(모델 설치 상태, Wi-Fi 끄고 백엔드도 내림). 둘 다
  `on_device`, 1~2초. 스낵바는 "오프라인으로 처리했어요."이고 배지는 없다. `set_alarm` 에
  날짜 인자가 없어 "모레"가 버려지고 다음 08:00 으로 잡히므로 대본 문장을 "내일 아침 8시
  알람 맞춰줘"로 바꿨다. 진단 로그는 오류 전용이라 경로가 안 남는다 — 대본에서 뺐다.
- ⑤ 되묻기 — 세 문장 모두 대본대로. "8시에 알람 맞춰줘"는 서버가 되묻기
  ("8시는 오전인가요, 오후인가요?")로 답했다. 서버 응답은 전부 2초 미만.
- 체크리스트 — 시드 넣기·지우기·넣기·넣기 모두 52건·지출 344,150원으로 중복 없음. 진단
  로그 비우기가 디버그 빌드에서 안 되던 것(setState 단언)을 고쳤다. 일정 삭제 → 되돌리기
  에서 예전 `ref` 오류가 다시 나지 않음을 확인.

남은 항목:

- ② "12월까지 토익 800점 받기" — 마지막 커밋(`10b52e3`·`24757cc`)이 리허설 재확인 전이다.
  기대: 목표 칸에 시트 "추천 태스크 (N주)", 태스크 6개가 N주에 비례 배치되어 'N주차' 표기와
  각 주의 날짜가 붙고, 체크 해제 가능 → 확인 → 카드 유형 **프로젝트**, 진행률 0%
  (저축 0원/800원 이면 오류) → 상세 시트에서 태스크 탭 = 완료·진행률 즉시 변동, 다시 탭 = 해제.
  N 은 날짜에 따라 다르다: N = 마감까지 남은 일수를 7로 올림, 주차 = ((템플릿주차−1)×N)÷6+1.
  마감 12-31 기준 9/30 까지는 14주·1·3·5·8·10·12, 10/1~10/7 은 13주·1·3·5·7·9·11 이 정상이다.
  시트 제목의 주수가 이 계산과 맞는지만 본다. 마감은 서버가 '12월까지'를 어느 날짜로
  돌려주느냐에 따라 12-01 일 수도 있다(그러면 N=10).
- ⑥ 오프라인 — Wi-Fi 끈 상태에서 "모레 9시 회의 잡아줘". 온라인과 같은
  "9시를 오후로 등록했어요 [오전으로]" 가 입력창 위에 떠야 한다.
- Railway 배포본(`BACKEND_API_KEY`)으로 응답 3초 초과 여부 재측정(아래 '응답 시간' 참고).
  ③~⑤ 리허설은 로컬 백엔드로 했다.
- 실제 영수증 사진 1장으로 ③ 확인(리허설은 생성한 영수증 이미지로 했다).
- 타 앱 비교 50문장의 D-AI-LY 두 열 자동 실행 — `docs/experiments/compare_50.md` 의
  '자동 실행' 절 그대로. 모델 설치 상태에서 `flutter test integration_test/compare_50_test.dart
  -d macos --dart-define=...` 한 번이면 온라인·오프라인 결과가 JSON 으로 남고
  `python3 finetune/compare_score.py` 가 채점한다. 결과 JSON 과 채점 출력을 그대로
  `docs/experiments/compare_50/daily_<날짜>.json`·`.txt` 로 커밋한다. 상대 앱 세 열은 사람이
  한다(이 세션 범위 밖).

## 실행

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
cd app
flutter run -d macos --dart-define=DEMO_STAGE=true --dart-define=API_KEY=<Railway Variables 의 BACKEND_API_KEY 값> \
  --pid-file /tmp/flutter.pid > /tmp/stage.log 2>&1
```

- 세션이 직접 띄울 때는 위 명령을 백그라운드로 돌리고 `/tmp/stage.log` 를 읽는다.
  첫 빌드는 1~3분. `grep -nE "prewarm|parse|FunctionGemma|401" /tmp/stage.log`.
- 코드를 고친 뒤에는 `kill -USR2 $(cat /tmp/flutter.pid)` 로 hot restart(dart-define 유지).
  네이티브(Swift·Podfile)를 바꿨을 때만 다시 띄운다. 종료는 `pkill -f "flutter run"`.
  `Failed to foreground app; open returned 1` 은 무해하다.
- `API_KEY` 는 백엔드 공통 키다. Gemini 키(AIzaSy…)가 아니다. 틀리면 첫 문장부터 401.
- 창은 1723×900 을 요청하지만 AppDelegate 가 화면 크기로 자른다. 맥북 내장 화면(논리 폭
  약 1470)에서는 창이 화면 폭이 되고 칸이 약 367px 로 줄어든다 — 정상이다(최소 360 이상이라
  가로 스크롤은 없다). 칸 폭 430 검증은 외부 모니터(1920 이상)나 디스플레이 설정
  '공간 늘리기'에서 한다. 셸 네 칸(홈·목표·캘린더·가계부)이 가로로 놓이고 칸마다
  탭바·입력바가 있으며 같은 상태를 공유한다.
- 시드: 설정 > 시연용 데이터 > 넣기. 앱 잠금은 꺼 둔다(켜면 화면 캡처가 비워진다).
- ④ 전에 설정 > 오프라인 AI 모델이 "설치됨 · 오프라인 입력 처리 활성" 인지 캡처로 확인.
  아니면 다운로드(289MB, GitHub Release, Wi-Fi 필요) 완료 후 진행.
- ③ 전에 `ls ~/Desktop/*.{jpg,jpeg,png}` 로 영수증 사진을 확인하고, 없으면 사용자에게
  2장 요청한다.
- 빌드·세팅의 나머지는 [DEMO_MACOS.md](DEMO_MACOS.md).

## 로컬 세션이 직접 조작하는 법

권한(시스템 설정 > 개인정보 보호 및 보안). 대상은 **Claude Code 를 실행하는 앱**
(Terminal, iTerm2, VS Code 등)이고, 세션을 시작하기 전에 사용자가 켜 둔다:

- 화면 및 시스템 오디오 녹음 — `screencapture`. 없으면 오류 없이 배경화면만 찍힌다.
  허용 후 그 앱을 재시작해야 적용된다.
- 손쉬운 사용 — `osascript` 의 keystroke·key code·click, `cliclick`.
- 자동화 — 첫 `osascript` 때 "System Events 를 제어하려고 합니다" 대화상자가 뜬다.
  세션 안에서 처음 뜨면 응답 전에 타임아웃되므로 같은 앱의 셸에서 아래를 손으로 한 번
  실행해 통과시킨다.

```bash
osascript -e 'tell application "System Events" to get name of first process whose frontmost is true'
screencapture -x /tmp/t.png && sips -g pixelWidth /tmp/t.png   # Read 로 열어 창이 보이는지
cliclick p                                                      # brew install cliclick
```

화면 확인 — 창 사각형을 System Events 에서 얻어 그 영역만 찍는다(프로세스 창에는
window id 속성이 없어 `-l` 은 쓸 수 없다):

```bash
RECT=$(osascript -e 'tell application "System Events" to tell process "D-AI-LY" to get {position, size} of window 1' | tr -d ' ')
screencapture -x -R "$RECT" /tmp/stage.png     # 예: RECT=0,25,1470,875
```

클릭 — 좌표는 논리 포인트인데 맥북 캡처는 2배 픽셀이다. `-R "$RECT"` 로 찍은 이미지에서
잰 픽셀 (px,py) 는 `cliclick c:$((X + px/2)),$((Y + py/2))` (X,Y 는 RECT 의 앞 두 값).
클릭 전 `cliclick m:x,y` 로 커서를 옮기고 `screencapture -x -C /tmp/cur.png`(커서 포함)로
위치를 한 번 확인하면 안전하다. `cliclick p` 는 현재 커서 좌표.

입력 — 입력창을 클릭한 뒤 클립보드로 붙여넣는다(keystroke 는 한글이 깨진다). `pbcopy` 는
로케일을 따르므로 UTF-8 을 고정한다:

```bash
printf '%s' "내일 오후 3시 치과 예약하고 점심값 9천원 썼어" | LC_ALL=en_US.UTF-8 pbcopy
LC_ALL=en_US.UTF-8 pbpaste   # 되읽어 확인
osascript -e 'tell application "System Events"' -e 'keystroke "v" using command down' -e 'delay 0.3' -e 'key code 36' -e 'end tell'
```

파일 선택 시트(③) — 네이티브 열기 창은 ⌘⇧G → 경로 붙여넣기 → Enter → Enter(열기).

Wi-Fi(④·⑥ 오프라인) — 세션 자신도 같은 Wi-Fi 로 API 에 붙어 있어, 끄는 순간 다음 도구
호출을 받지 못한다. **끄기 → 입력 → 대기 → 캡처 → 켜기를 Bash 한 번에 묶어 실행**하고,
입력창 좌표는 끄기 전에 재 둔다:

```bash
WIFI=$(networksetup -listallhardwareports | awk '/^Hardware Port: (Wi-Fi|AirPort)/{getline; print $2}')
networksetup -setairportpower "$WIFI" off; sleep 3
cliclick c:X,Y w:300
printf '%s' "모레 아침 8시 알람 맞춰줘" | LC_ALL=en_US.UTF-8 pbcopy
osascript -e 'tell application "System Events"' -e 'keystroke "v" using command down' -e 'delay 0.3' -e 'key code 36' -e 'end tell'
sleep 20                                        # 첫 실행은 모델 초기화 5~10초 포함, 두 번째는 8
screencapture -x -R "$RECT" /tmp/offline.png
networksetup -setairportpower "$WIFI" on
until ping -c1 -t2 1.1.1.1 >/dev/null 2>&1; do sleep 1; done
```

`flutter run` 의 VM 서비스는 localhost 라 Wi-Fi 와 무관하다. 백엔드 주소를 닿지 않는
값으로 박은 빌드(`--dart-define=API_BASE=http://10.255.255.1:9`)는 Wi-Fi 를 끄지 않아도
되지만 연결 타임아웃 뒤 다른 분기("서버에 닿지 못해 기기에서 처리했어요.")로 가므로 ④ 의
오프라인 분기 검증을 대신하지 못한다.

로그 — `/tmp/stage.log` 의 `flutter:` 줄. 보는 문자열: `parse error`(입력바 예외)·`401`·
`parse unreachable … 온디바이스 강등`(백엔드 불통 → 폴백)·`on-device parse failed, falling
back to rules`(모델 실패 → 규칙 파서)·`FunctionGemma`(모델 로드 상태). 경로 라벨 `on_device`
는 터미널이 아니라 앱 내 상호작용 로그(DB)의 source 값이다.

응답 시간 — 앱은 응답 시간을 찍지 않는다. `/health` 로 한 번 깨운 뒤 문장별로 curl 로 잰다
(이 호출도 parse 100/일 게이트에 들어간다):

```bash
KEY=<실행 명령의 API_KEY>; BASE=https://d-ai-ly-production-826a.up.railway.app
curl -s -o /dev/null "$BASE/health"
curl -s -o /dev/null -w "%{time_total}\n" -H "x-api-key: $KEY" -H "content-type: application/json" \
  -d '{"text":"내일 오후 3시 치과 예약하고 점심값 9천원 썼어","context_tab":"home","mode":"coach","today":"2026-09-28"}' "$BASE/parse"
```

## 고칠 때 지킬 것

- 날짜·시각·금액 해석은 `app/lib/core/services/korean_datetime.dart` 가 결정적으로 계산하고,
  파이썬 미러 `finetune/challenge_eval.py` 와 골든(`app/test/fixtures/parity_golden.json`)이
  대조한다. 규칙을 고치면 미러도 고치고 `python finetune/parity_golden.py` 로 골든을 재생성한다.
- 서버 응답도 같은 규칙을 지난다(`app/lib/features/input/data/backend_harmonizer.dart`).
- 함수 실행 규칙은 `FunctionDispatcher` 한 곳에 둔다. 화면에서 저장소 삽입을 직접 부르면
  아키텍처 테스트가 막는다.
- 문구는 `app/lib/l10n/app_ko.arb`·`app_en.arb` 에 넣고 `flutter gen-l10n`. 조사는 고정하지
  말고 `app/lib/shared/korean_josa.dart` 로 고른다.
- 검증: `cd app && flutter analyze && flutter test`, `cd backend && pytest -q`.
  CI 는 푸시하면 여섯 잡(backend·parity·app·ios·macos·windows)이 돈다.
- 범위 밖이지만 사용자가 원할 수 있는 것: 진단 로그에 처리 경로(서버/온디바이스/규칙) 한 줄을
  남기는 기능. 대본 ④ 의 옛 기대값이 그것이었다. 하려면 먼저 사용자에게 묻는다.

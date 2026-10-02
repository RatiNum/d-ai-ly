# 로컬 세션 인계 지시 — 6~10주차 마무리

클라우드 세션이 할 수 없는 일(키·실기·화면 조작이 필요한 일)을 로컬 Claude Code 세션에 맡기기
위한 지시 문서다. 범위를 A~F 로 나눴다. 세션 하나에 범위 하나만 준다. 범위마다 사람이 미리
해 둘 일, 세션이 실행할 절차, 통과 기준, 실패했을 때 고칠 곳, 결과를 적을 곳, 커밋을 적었다.
맨 끝에 범위별로 세션에 붙여 넣을 시작 문장이 있다.

| 범위 | 내용 | 필요한 것 | 사람 손 | 순서 |
|------|------|-----------|---------|------|
| A | 회귀 + 130케이스(결정 2·3 반영본) + 50문장 D-AI-LY 열 재비교 | 맥북, GEMINI_API_KEY, 오프라인 모델 설치 | 없음 | 먼저 |
| B | 배포 확인 + 부하 측정 + 사용량 스냅샷 | Railway 접근, BACKEND_API_KEY, ADMIN_TOKEN | 배포 버튼 | A 뒤 |
| C | 새 화면 실기 확인(뷰 선택·회고·동기화) | 맥북 시연 빌드 | 화면 조작 | 아무 때나 |
| D | Windows 실기 확인 | x64 Windows 노트북, VS 2022 | 화면 조작 | 아무 때나 |
| E | 온디바이스 실측·q8 확정 | 맥북(Apple Silicon), Android 실기 | 실행만 | 아무 때나 |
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

목표. 새 라우트(/insights/report, /insights/sync)가 배포 서버에 올라갔는지, 스레드풀 변경 뒤 동시
요청을 견디는지 확인한다.

사람이 미리 할 일. Railway 대시보드에서 이 서비스가 어떤 브랜치를 배포하는지 보고, 최근 배포
커밋이 `main-7mgmo9` 의 최신 커밋인지 확인한다. 아니면 배포한다. 세션에 배포 주소, BACKEND_API_KEY,
ADMIN_TOKEN 을 환경변수로 준다(채팅에 값을 붙여 넣지 않는다).

```bash
export BASE=https://<배포 주소> BACKEND_API_KEY=<값> ADMIN_TOKEN=<값>
```

B-1. 라우트 확인

```bash
curl -s $BASE/health
curl -s -X POST $BASE/insights/report -H "x-api-key: $BACKEND_API_KEY" \
  -H "x-install-id: handoff-check" -H "content-type: application/json" \
  -d '{"week_start":"2026-09-28","week_end":"2026-10-04","expense_total":10000}'
```

두 번째 응답은 200 이고 success 가 true 여야 한다. 10-02 결정으로 free 에 일 3회·월 20회로
열렸다(회당 약 0.0006달러). 404 면 새 코드가 배포되지 않은 것이다. 402 면 게이트 설정
(feature_gates.json)이 옛것이다. 같은 설치 ID 로 네 번째를 보내면 402 가 나야 정상이다.

B-2. 볼륨

```bash
cd ~/d-ai-ly/backend && BASE_URL=$BASE python scripts/check_volume.py
```

이 스크립트는 /parse 를 한 번 불러(약 0.0002달러) 계량 행이 쌓이는지까지 본다. 볼륨이 붙어
있다고 나와야 한다. insights.db 는 같은 볼륨 경로에 생긴다. 볼륨이 없으면
재배포 때마다 동의 사본과 사용량 원장이 사라진다. 그 경우 멈추고 보고한다.

B-3. 부하

```bash
python scripts/load_test.py --base $BASE -n 300 -c 30
```

통과 기준은 오류 0, p95 1초 이내다. 429 가 섞이면 한도이고 결함이 아니다(스크립트가 따로
센다). 첫 몇 건만 느리면 콜드 스타트다. 한 번 더 돌린다.

B-4. 사용량 스냅샷(결정 8의 재료)

```bash
curl -s "$BASE/ops/usage?period=day" -H "x-admin-token: $ADMIN_TOKEN" > /tmp/usage_day.json
curl -s "$BASE/ops/usage?period=month" -H "x-admin-token: $ADMIN_TOKEN" > /tmp/usage_month.json
```

ID 는 응답에서 이미 가려져 있다. 두 파일을 `docs/experiments/ops/usage_<날짜>_day.json`,
`..._month.json` 으로 보존한다.

B-5. 기록과 커밋. `docs/SECURITY_REVIEW_W10.md` 1절 표의 부하 행에 배포 서버 결과를 한 줄 더하고,
CI 행은 그대로 둔다. 커밋 제목 예: "배포 서버 부하 측정: 300건 동시 30, 오류 0, p95 ○○ms".

## 범위 C. 새 화면 실기 확인 (사람이 조작, 세션이 기록)

목표. 7·9주차 화면이 실제 앱에서 기대대로 보이는지 확인한다. 세션은 빌드·실행·로그 확인과 기록을
맡고, 화면 조작과 판정은 사람이 한다.

```bash
cd ~/d-ai-ly/app
flutter run -d macos --dart-define=API_KEY=$BACKEND_API_KEY
```

로컬 백엔드로 하려면 `--dart-define=API_BASE=http://127.0.0.1:8000` 을 더한다. 사람이 아래 표를
하나씩 하고 결과를 말하면 세션이 표의 결과 칸을 채운다.

| # | 확인 | 기대 | 결과 |
|---|------|------|------|
| 1 | 캘린더 상단 토글 → 주 | 월~일 시간 격자, 겹친 일정 나란히, 좌우 스와이프로 한 주씩 이동 | |
| 2 | 3일 → 목록 | 선택일부터 3일 격자 / 오늘부터 30일 날짜별 목록 | |
| 3 | 앱을 끄고 다시 켜기 | 마지막에 고른 뷰로 열림 | |
| 4 | 가계부 → 달력 → 지출 있는 날 탭 → 다시 탭 | 그날 내역이 열리고 닫힘 | |
| 5 | 카테고리 → 항목 탭 / 주간 | 그 카테고리 내역 / 주별 지출·건수·최다 카테고리 | |
| 6 | 뷰 전환 체감 | 끊김 없음. DevTools Performance 에서 전환 순간 프레임이 16ms 안쪽인지 한 번 본다 | |
| 7 | 홈 상단 회고 아이콘 → 이번 주 지금까지 보기(네 번) | 세 번까지는 모델 문장, 네 번째는 "기기에서 만든 기본 회고예요"(free 일 3회) | |
| 8 | 설정 > 상호작용 기록 서버 동기화 켜기 → 문장 3개 입력 → 앱 실행 상태로 6시간 이내 대기(데스크톱 주기 작업) | 서버 insights.db 에 행 3개. input_text 같은 원문 칸이 없음 | |
| 9 | 같은 토글 끄기 | 서버 행 삭제 | |
| 10 | 입력바 "모레 오후 2시에 팀 회의 있는 거 까먹지 않게 해줘" | 일정에 종 아이콘. 알림은 모레 13:30 | |
| 11 | 지금부터 35분 뒤 시작하는 일정을 폼으로 만들고 알람 켜기 → 5분 대기 | 알림 "HH:MM 시작 · 30분 전 알림". 일정 삭제 후 같은 실험을 하면 알림이 오지 않음 | |

8·9번은 로컬 백엔드로 하는 것이 빠르다. `sqlite3 backend/insights.db "select * from insight_events"`
로 확인한다. 데스크톱 주기 작업은 앱 실행 20초 뒤 첫 실행이므로, 문장을 넣은 뒤 앱을 껐다 켜고
1분쯤 기다려도 된다.

실패 대응. 화면이 기대와 다르면 증상과 스크린샷 경로를 결과 칸에 적고, 원인이 분명하면
고친다. 관련 파일은 `app/lib/features/calendar/widgets/time_grid.dart`,
`app/lib/features/expenses/widgets/money_view_widgets.dart`,
`app/lib/features/insights/`(회고·업로더)다. 고쳤으면 A-1 테스트를 다시 통과시킨다.

기록과 커밋. 위 표를 결과와 함께 `docs/WEEK6_10_HANDOFF.md` 2-4절 표 자리에 옮긴다. 실험 기록은
지운다.

## 범위 D. Windows 실기 확인

목표. 8주차 Windows 대체 구현이 실제로 컴파일·동작하는지 확인한다. CI 의 windows 잡도 아직
이 코드를 컴파일해 본 적이 없다.

사람이 미리 할 일. DEMO_WINDOWS.md '준비물' 표대로 VS 2022 C++ 워크로드, 한국어 언어팩(광학 문자
인식 포함), Windows Hello 를 준비한다. Windows 에서 Claude Code 를 쓰려면 그 노트북에서
세션을 연다.

```powershell
cd ~\d-ai-ly\app
flutter pub get
flutter build windows --debug
```

D-1. 빌드가 실패하면. 러너는 경고를 오류로 다룬다(/W4 /WX). 처음 나오는 오류만 고치고 다시
빌드한다. 예상되는 곳은 `windows/runner/daily_channels.cpp` 다.

- C4244·C4267(형 변환 경고): 명시적 `static_cast` 로 고친다.
- C++/WinRT 헤더를 못 찾음: VS 설치에 Windows SDK 가 있는지 확인한다.
- `windowsapp.lib` 링크 오류: `windows/runner/CMakeLists.txt` 의 링크 줄을 확인한다.
- C4819(코드 페이지): `/utf-8` 옵션이 CMakeLists 에 있는지 확인한다.

고친 뒤 `cd app && flutter test test/windows_config_test.dart` 가 통과해야 한다(채널 이름 교차 검증).

D-2. 실행과 확인. `flutter run -d windows --dart-define=API_KEY=<값>` 후 DEMO_WINDOWS.md '실기
확인' 표 7항목을 사람이 하고, 세션이 결과 칸을 채운다. 6번(온디바이스 모델)은 지금 판정이 꺼짐이라
설정 화면에 모델 항목이 없을 수 있다. 그때는 `app/lib/core/platform/platform_caps.dart` 의
`onDeviceModel` 에 windows 를 임시로 넣고 빌드해 모델 초기화·문장 하나 추론을 시도한 뒤, 결과와
상관없이 원래대로 되돌린다. 판정을 바꿀지는 담당자가 정한다.

D-3. 기록과 커밋. DEMO_WINDOWS.md 표 결과 칸, WINDOWS_TARGET.md 끝에 "실기 확인(날짜)" 단락.
고친 C++ 이 있으면 같은 커밋에 넣는다. 커밋 제목 예: "Windows 실기 확인: 7항목 중 ○개 통과".

## 범위 E. 온디바이스 실측·q8 확정

목표. 제안서 9주차 "온디바이스 실측·q8 확정"이다. 배포 중인 q8 모델이 도전 세트 52문장에서
함수명 80% 이상, 범위 밖 무호출 100% 를 내는지, 그리고 기기별 지연이 얼마인지 잰다. 지난 기록은
함수명 71.2%, 무호출 100% 였다(제안서 표).

E-1. 도전 세트(Android 실기)

```bash
cd ~/d-ai-ly/app
flutter run -d <안드로이드 기기 ID> --release --dart-define=FG_EVAL=true --dart-define=API_KEY=<값>
# 앱이 뜨면 로그에 'FG_EVAL done 52' 가 나올 때까지 기다린다
adb logcat -d | grep FG_EVAL# > /tmp/device_eval_android.log
cd ~/d-ai-ly/finetune && python score_device_eval.py /tmp/device_eval_android.log
```

E-2. 같은 것을 맥에서. 로그는 adb 가 아니라 실행 출력에 나온다.

```bash
cd ~/d-ai-ly/app
flutter run -d macos --release --dart-define=FG_EVAL=true 2>&1 | tee /tmp/fg_mac.out
grep FG_EVAL# /tmp/fg_mac.out > /tmp/device_eval_mac.log
cd ~/d-ai-ly/finetune && python score_device_eval.py /tmp/device_eval_mac.log
```

E-3. 지연. 범위 A-3 의 결과 JSON(results 의 각 항목)에 문장별 `ms` 와 `route`(model·rules)가 있다. 맥 결과는 A-3 것을 쓰고,
Android 는 같은 통합 테스트를 기기로 돌린다(`-d <기기 ID>`, 문장 파일은 COMPARE_HANDOFF 와 같은
방식으로 넣는다). 중앙값·최대·3초 초과 건수를 기기별로 적는다.

판정. 함수명 80% 이상이고 무호출 100% 면 "q8 확정"으로 기록한다. 80% 미만이면 틀린 문장을 유형별로
묶어(멀티 의도, 방해 문장, 날짜 표현 등) 적고 멈춘다. 모델 재학습이나 앱 보정 규칙 추가는 담당자가
정한다. 앱 보정 규칙을 고치면 parity 골든도 바뀌므로 이 범위에서 하지 않는다.

입력바의 선행 초안 미리보기(설정 > 초안 미리보기) 기본값도 이 지연을 보고 담당자가 정한다.
세션은 기기별 중앙값만 보고한다.

기록과 커밋. `docs/experiments/ondevice_<날짜>.md` 새 파일(기기, 모델 파일명, 52문장 점수, 유형별
실패, 지연 표)과 로그 파일. 커밋 제목 예: "온디바이스 실측: q8 도전 세트 함수명 ○○%, 무호출 100%".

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
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '0. 준비', '범위 B' 만 맡는다. 환경변수 BASE,
BACKEND_API_KEY, ADMIN_TOKEN 은 내가 셸에 넣어 뒀다. 값을 출력하거나 파일·커밋에 쓰지 마. B-1 부터
B-5 까지 순서대로 하고, 404 나 볼륨 없음이 나오면 멈추고 보고해줘.
```

범위 C

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '0. 준비', '범위 C' 만 맡는다. 앱을 빌드해서
띄워 주고, 표의 1번부터 하나씩 내가 할 일을 알려줘. 내가 결과를 말하면 결과 칸을 채우고 다음으로
넘어가. 기대와 다르면 원인을 찾아 보고하고, 고치기 전에 나에게 물어봐.
```

범위 D(Windows 노트북에서)

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '0. 준비', '범위 D' 만 맡는다. 먼저
flutter build windows --debug 를 돌리고, 실패하면 D-1 대로 첫 오류부터 고쳐서 빌드가 통과할 때까지
반복해줘. 빌드가 되면 DEMO_WINDOWS.md 표의 1번부터 하나씩 내가 할 일을 알려주고 결과를 채워줘.
platform_caps 의 판정은 6번 확인 뒤 원래대로 되돌려.
```

범위 E

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '0. 준비', '범위 E' 만 맡는다. 연결된
안드로이드 기기 ID 를 확인한 뒤 E-1, E-2, E-3 을 하고, 판정 기준대로 결과 문서를 만들어줘. 모델
재학습이나 앱 보정 규칙 수정은 하지 말고, 80% 미만이면 실패 유형을 정리해서 멈춰.
```

범위 F

```
이 세션은 docs/LOCAL_HANDOFF_W6_10.md 의 '공통 규칙', '0. 준비', '범위 F' 만 맡는다. 프롬프트와
채점기는 고치지 마. 재평가를 돌리고, 새로 실패한 문장이 재현되면 멈추고 보고해줘.
```

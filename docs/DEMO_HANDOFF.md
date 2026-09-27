# 데모 리허설 인계 — 맥북 로컬 세션용

이 문서는 4주차 데모 리허설을 **맥북 로컬 Claude Code 세션**이 이어받기 위한 것이다.
로컬 세션은 아래 범위만 맡는다. 그 밖의 일(보고서, Notion, CI 설정, 백엔드 배포,
새 기능)은 건드리지 않는다 — 데모를 막는 버그가 그쪽에 있을 때만 예외.

## 범위

- 시연 빌드(DEMO_STAGE)를 맥에서 직접 띄워 [DEMO_SCRIPT.md](DEMO_SCRIPT.md) 의
  남은 리허설 항목을 실행하고, 기대와 다른 것을 고친다.
- 고친 뒤에는 `flutter analyze` · `flutter test` 를 통과시키고 `main-7mgmo9` 에 커밋·푸시한다.
  대본의 기대값이 바뀌면 DEMO_SCRIPT.md 도 같이 고친다.
- 커밋 메시지·코드·문서에 모델 이름을 적지 않는다.

## 현재 상태 (2026-09-27, 커밋 `24757cc` 이후)

끝난 항목:

- ① 자연어 한 문장 → 일정·지출 동시 등록 — 통과. 처음 401 은 `API_KEY` 에 Gemini 키를
  넣은 탓이었다(아래 실행 명령 참고).
- ⑥ "모레 9시 회의 잡아줘" 원탭 정정 — 통과. 정정 표식은 앱 규칙이 붙이므로 서버와 무관.
- "다음주 목요일 3시 회의" — 월요일 시작 주 계산으로 돌아오는 목요일에 들어감.
- ② "12월까지 토익 800점 받기" — 유형 프로젝트, 14주에 걸쳐 1·3·5·8·10·12주차 배치,
  상세 시트에서 완료 토글·진행률 즉시 반영, 주차 표기 'N주차'. 이 커밋은 리허설
  재확인 전이므로 로컬에서 한 번 더 본다.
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
- 남은 것: Railway 배포본(`BACKEND_API_KEY`)으로 응답 3초 초과 여부 재측정, 실제 영수증
  사진 1장 확인(리허설은 생성한 영수증 이미지로 했다).

## 실행

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
cd app
flutter run -d macos --dart-define=DEMO_STAGE=true --dart-define=API_KEY=<Railway Variables 의 BACKEND_API_KEY 값>
```

- `API_KEY` 는 백엔드 공통 키다. Gemini 키(AIzaSy…)가 아니다. 틀리면 첫 문장부터 401.
- 창은 1723×900 으로 열리고 셸 네 칸(홈·목표·캘린더·가계부)이 가로로 놓인다.
  칸마다 탭바·입력바가 있고 같은 상태를 공유한다.
- 시드: 설정 > 시연용 데이터 > 넣기. 앱 잠금은 꺼 둔다(켜면 화면 캡처가 비워진다).
- 빌드·세팅의 나머지는 [DEMO_MACOS.md](DEMO_MACOS.md).

## 로컬 세션이 직접 조작하는 법

- 화면 확인: `screencapture -x /tmp/stage.png` 로 찍어 Read 로 본다. 창만 찍으려면
  `screencapture -l $(osascript -e 'tell app "System Events" to id of window 1 of process "D-AI-LY"') /tmp/stage.png`.
- 입력: 입력창을 클릭한 뒤 `osascript -e 'tell app "System Events" to keystroke "…"'` 로
  문장을 넣고 `key code 36`(Enter). 한글은 keystroke 대신 클립보드에 넣고 `⌘V` 가 안전하다:
  `printf '%s' "문장" | pbcopy` → `osascript -e 'tell app "System Events" to keystroke "v" using command down'`.
- 클릭: `cliclick c:x,y`(`brew install cliclick`). 좌표는 캡처 이미지에서 잰다.
  처음 한 번 시스템 설정 > 개인정보 보호 > 손쉬운 사용에서 터미널을 허용해야 한다.
- 로그: `flutter run` 터미널의 `flutter:` 줄. `parse error`·`401`·`ondevice` 를 본다.
- Wi-Fi: `networksetup -setairportpower en0 off` / `on`.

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

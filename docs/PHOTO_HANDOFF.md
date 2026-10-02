# 사진 → 일정 실측 인계 — 맥북 로컬 세션용

이 문서는 5주차 사진 → 일정 기능(설계보고서 2학기 기능 A, 제안서 FR-20)을 맥북 로컬
Claude Code 세션이 실제 OCR 과 실제 서버로 확인하기 위한 것이다. 클라우드 세션에는 맥과
Gemini 키가 없어 이 둘을 돌리지 못했다. 로컬 세션은 아래 범위만 맡는다.

## 범위

- 시간표 기준 사진을 실제 Apple Vision 으로 읽어 격자 해석기가 기대 7건을 내는지 본다.
- 포스터 기준 사진을 시연 빌드에서 넣어 서버 경로가 기대 4건을 내는지 본다.
- 기대와 다르면 원인을 찾아 고친다. 해석 규칙은 `app/lib/features/calendar/data/timetable_grid.dart`,
  서버 프롬프트는 `backend/services/ocr_service.py` 의 `SCHEDULE_SYSTEM` 이다. 기대값
  (`docs/experiments/fixtures/README.md`)은 고치지 않는다. 기대값이 틀렸다고 보면 멈추고 묻는다.
- 고친 뒤 `flutter analyze` · `flutter test` · `pytest -q` 를 통과시키고 `main-7mgmo9` 에
  커밋·푸시한다. 커밋 제목·본문·코드·문서에 AI 어시스턴트의 모델명을 쓰지 않는다.
- 코드를 고친 뒤 `dart format` 은 바꾼 파일에만 건다. 저장소 전체에 걸면 무관한 파일 수십 개가 바뀐다.

## 1. 시간표 — 실제 Vision 통합 테스트

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
C=~/Library/Containers/com.ratinum.daily/Data/tmp
cp docs/experiments/fixtures/timetable_grid_sample.jpg $C/
cd app
flutter test integration_test/timetable_ocr_test.dart -d macos \
  --dart-define=TIMETABLE_IMAGE=$C/timetable_grid_sample.jpg \
  --dart-define=TIMETABLE_OUT=$C/timetable_ocr.json 2>&1 | tee /tmp/timetable_ocr.log
cp $C/timetable_ocr.json /tmp/
```

통과 기준은 수업 7건이 요일·시작~끝·제목까지 기대와 같고, 협상의기술이 시간 없는 수업으로
잡히는 것이다. 로그에 `timetable entries:` 아래 실제 결과가 찍히고, `/tmp/timetable_ocr.json` 에
Vision 이 준 상자 좌표가 남는다.

실패하면 JSON 의 `boxes` 를 먼저 본다. 단위 테스트의 상자(`app/test/timetable_grid_test.dart` 의
`_fixtureBoxes`)는 이미지에서 잰 값이라, 실제 Vision 과 다른 곳이 원인이다. 흔한 경우:

- 요일 머리글이 안 잡히거나 '원'처럼 오독 — 머리글 판정(`weekdayOfHeader`)을 넓히지 말고 먼저
  Vision 의 `recognitionLevel`·언어 설정을 확인한다(`app/macos/Runner/AppDelegate.swift`).
- 눈금 숫자와 과목명이 붙은 줄의 모양이 '10 소프트웨어공'이 아닌 경우 — `_splitLabelPrefix` 를 맞춘다.
- 한 칸의 줄이 하나로 합쳐지거나(Vision 이 두 줄을 한 관측으로) 강의실 줄이 제목에 붙는 경우 —
  `isDetailLine` 과 제목 잇기를 맞춘다.

고쳤으면 Vision 상자를 단위 테스트에도 넣는다. `boxes` 를 픽셀 좌표 그대로 `_fixtureBoxes` 옆에
`_visionBoxes` 로 추가하고 같은 기대값으로 테스트를 하나 더 둔다. 그래야 CI(리눅스)가 실제 OCR
모양을 계속 지킨다.

## 2. 포스터 — 시연 빌드에서 서버 경로

로컬 백엔드를 띄우고(`docs/COMPARE_HANDOFF.md` 2단계와 같다, `.env` 에 `GEMINI_API_KEY`) 시연
빌드를 실행한다.

```bash
cd ~/d-ai-ly/app
flutter run -d macos --dart-define=DEMO_STAGE=true --dart-define=API_BASE=http://127.0.0.1:8000 \
  --pid-file /tmp/flutter.pid > /tmp/stage.log 2>&1
```

캘린더 칸 앱바의 '사진으로 일정 추가'(문서 스캔 아이콘) → `docs/experiments/fixtures/poster_sample.png`.
미리보기 시트 제목이 '사진에서 찾은 일정'이고 4건(10/15 14:00 개막식·초청 강연, 10/16 10:00 캡스톤
프로젝트 전시, 10/17 13:30 해커톤 결선 발표, 10/20 종일 중간고사 기간)이면 통과다. 전화번호·금액·
장소가 일정으로 나오면 실패다. 같은 버튼으로 `timetable_grid_sample.jpg` 를 넣으면 제목이 '시간표에서
찾은 수업'이고 7건이 '월 10:00~12:00 · T0801' 처럼 보이며, 아래에 협상의기술 안내가 떠야 한다.
저장한 뒤 캘린더에서 수업이 매주 반복되고 시간 칸이 '10:00 / ~12:00' 두 줄로 보이는지 본다.

화면 캡처·조작은 `docs/DEMO_HANDOFF.md` 의 '로컬 세션이 직접 조작하는 법'을 따른다. 저장한
일정은 확인 뒤 지운다.

## 3. 결과 남기기

- `/tmp/timetable_ocr.json` 을 `docs/experiments/photo/timetable_vision_<날짜>.json` 으로 커밋한다.
- 포스터 결과는 미리보기 캡처를 보고 `docs/experiments/photo/poster_<날짜>.md` 에 4건과 대조해 한 줄씩 적는다.
- 끝나면 사용자에게 시간표·포스터 각각 통과 여부와 고친 내용을 보고한다.

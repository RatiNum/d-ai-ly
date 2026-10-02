# 5주차 실측 인계 — 맥북 로컬 세션용

5주차에 클라우드 세션이 만든 세 기능을 맥북 로컬 Claude Code 세션이 실제 Gemini 와 실제
맥 OCR 로 확인하기 위한 지시 문서다. 클라우드 세션에는 맥과 Gemini 키가 없어 코드와 키 없는
테스트까지만 했다(앱 316 · 백엔드 140 통과, CI 여섯 잡 초록, 커밋 `e3bbdba`).

## 범위

로컬 세션은 아래 네 가지만 한다. 보고서·Notion·배포·새 기능은 건드리지 않는다.

1. 함수 선택 정확도 130케이스 실측(기존 100 + 사진·일기 30)
2. 시간표 사진을 실제 Apple Vision 으로 읽는 통합 테스트
3. 포스터 사진을 시연 빌드에서 서버 경로로 확인
4. 하루 한 줄 일기를 시연 빌드에서 온라인·오프라인으로 확인

지킬 것:

- 기대값은 고치지 않는다. 케이스 파일(`backend/scripts/eval_cases_*.json`), 사진 기대값
  (`docs/experiments/fixtures/README.md`), 이 문서의 기대 결과가 틀렸다고 보면 멈추고 묻는다.
- 틀린 결과는 원인을 찾아 고친다. 고칠 곳은 각 절에 적었다. 고친 뒤 `flutter analyze`,
  `flutter test`, `pytest -q` 를 통과시킨다.
- `dart format` 은 바꾼 파일에만 건다. 저장소 전체에 걸면 무관한 파일 수십 개가 바뀐다.
- 고친 코드와 결과 파일은 `main-7mgmo9` 에 커밋·푸시한다. 커밋 제목·본문·코드·문서에 AI
  어시스턴트의 모델명을 쓰지 않는다. 하네스가 붙이는 트레일러는 그대로 둔다.
- 실험으로 만든 일정·지출·기분 기록은 확인 뒤 지운다.

## 0. 준비

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
cd backend && source venv/bin/activate && pip install -r requirements.txt
```

`backend/.env` 에 `GEMINI_API_KEY` 가 있어야 한다. `BACKEND_API_KEY` 는 비워 둔다(로컬은 인증
off). 같은 날 실측을 여러 번 하면 parse 일일 상한(100건)에 걸려 402 가 나므로 `.env` 에
`FEATURE_GATES_DISABLED=1` 을 넣는다(로컬 실험용, Railway 에는 넣지 않는다).

## 1. 함수 선택 정확도 130케이스

```bash
cd ~/d-ai-ly/backend && source venv/bin/activate
D=$(date +%F)
python scripts/eval_100.py --only ext | tee scripts/results/eval_ext30_$D.txt
python scripts/eval_100.py | tee scripts/results/eval130_$D.txt
```

무료·저쿼터 키라 429 가 나면 `EVAL_DELAY_MS=4000` 을 앞에 붙인다.

통과 기준은 제안서 목표인 130케이스 정확도 95% 이상이다. 참고로 기존 100케이스는
gemini-3.5-flash-lite 에서 97.0% 였다(`scripts/results/eval100_gemini-3.5-flash-lite.txt`).
사진 케이스는 일정 개수까지 맞아야 통과하고(출력 끝의 '일정 n/m'), 기준일은 2026-10-01 로
고정돼 있다.

실패한 케이스는 출력 끝 '실패' 목록에 기대와 실제 호출이 함께 나온다. 고칠 곳:

- 일기 케이스 — `backend/services/llm_service.py` 의 `DIARY_RULES`. 과거 일을 일정으로 만들거나,
  끝낸 일을 complete_task 로 부르지 않거나, 기분을 놓치는 경우가 많을 것이다.
- 사진 케이스 — `backend/services/ocr_service.py` 의 `SCHEDULE_SYSTEM`. 기간 표기(10/20~10/24)를
  여러 건으로 쪼개거나, 영수증·메뉴판의 시각을 일정으로 만드는 경우.
- 기존 100케이스가 내려갔으면 — coach 모드는 이번 주에 바뀌지 않았다(record_mood 는 coach 에 없다).
  모델 쪽 변동일 수 있으니 한 번 더 돌려 같은 케이스가 또 틀리는지 본다.

프롬프트를 고쳤으면 `--only ext` 와 130 전체를 다시 돌려 둘 다 남긴다. 고치기 전 결과도 지우지 않는다.

## 2. 시간표 사진 — 실제 Vision

[PHOTO_HANDOFF.md](PHOTO_HANDOFF.md) 의 '1. 시간표' 절을 그대로 한다. 통과 기준은 기준 사진에서
수업 7건이 요일·시작~끝·제목까지 기대와 같고, 협상의기술이 시간 없는 수업으로 잡히는 것이다.
결과 JSON 은 `docs/experiments/photo/timetable_vision_<날짜>.json` 으로 커밋한다.

## 3. 포스터 사진 — 시연 빌드

로컬 백엔드를 띄운다.

```bash
cd ~/d-ai-ly/backend && source venv/bin/activate && \
  nohup uvicorn main:app --port 8000 > /tmp/backend.log 2>&1 &
sleep 3 && curl -s http://127.0.0.1:8000/health
cd ~/d-ai-ly/app
flutter run -d macos --dart-define=DEMO_STAGE=true --dart-define=API_BASE=http://127.0.0.1:8000 \
  --pid-file /tmp/flutter.pid > /tmp/stage.log 2>&1
```

그다음 [PHOTO_HANDOFF.md](PHOTO_HANDOFF.md) 의 '2. 포스터' 절을 한다. 기대는 일정 4건이다.
`docs/experiments/photo/poster_<날짜>.md` 에 4건과 대조해 한 줄씩 적는다. 화면 조작·캡처는
[DEMO_HANDOFF.md](DEMO_HANDOFF.md) 의 '로컬 세션이 직접 조작하는 법'을 따른다.

## 4. 하루 한 줄 일기 — 시연 빌드

3절의 시연 빌드를 그대로 쓴다. 시작 전에 시드 데이터를 넣는다(설정 > 시연용 데이터 > 넣기).
목표 태스크 중에 '헬스'가 들어간 것이 없으면, 목표 칸에서 "매주 헬스 3번 가기" 목표를 만들어
태스크를 하나 둔다. 끝낸 할 일은 실제 태스크가 있을 때만 미리보기에 나오기 때문이다.

홈 칸 앱바의 '하루 한 줄 일기'(노트 아이콘) → 아래 문장 → 정리하기.

```
점심에 김밥 4천원, 저녁엔 헬스 다녀왔고 내일 9시 회의 준비 좀 힘들다
```

온라인 기대: 미리보기 위 안내가 '일기에서 찾은 것'이고 네 줄이 나온다.

| 종류 | 기대 |
|------|------|
| 지출 | 4,000원 김밥, 오늘 날짜로 저장 |
| 끝낸 할 일 | 헬스가 든 태스크 제목 |
| 일정 | 회의 준비, 내일 21:00, 저장 직후 [오전으로] 정정 스낵바 |
| 오늘의 기분 | 🙁 또는 😞, 이유에 회의 준비 |

'4개 기록'을 누른 뒤 가계부·목표·캘린더 칸과 홈의 기분이 바뀌었는지 캡처로 확인한다.

오프라인 기대: Wi-Fi 를 끄고 같은 문장. 안내가 '오프라인이라 기기에서 찾았어요'이고 같은 네 줄이
나온다. Wi-Fi 끄기와 켜기는 한 Bash 호출 안에서 한다(DEMO_HANDOFF 참고).

추가 문장 세 개로 함정을 본다. 기대와 다르면 서버 쪽은 `DIARY_RULES`, 오프라인 쪽은
`app/lib/features/diary/data/diary_plan.dart` 를 고친다.

| 문장 | 기대 |
|------|------|
| 어제 영화 보고 팝콘 6천원 썼다 | 지출 6,000원만. 일정이 생기면 실패 |
| 시험 망쳐서 최악이다 | 기분 😞 하나 |
| 오늘은 아무것도 안 했다 | 아무것도 없거나 기분 하나. 지출·일정이 생기면 실패 |

결과는 `docs/experiments/photo/diary_<날짜>.md` 에 문장별 온라인·오프라인 결과로 적는다.

## 5. 보고

끝나면 사용자에게 아래를 짧게 보고한다.

- 130케이스 정확도(전체·기존 100·확장 30)와 실패한 케이스 번호
- 시간표 7건 통과 여부, 포스터 4건 통과 여부, 일기 네 문장의 온라인·오프라인 결과
- 고친 파일과 이유

## 클로드 코드 터미널에서 시작하는 법

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
claude --model fable --effort ultracode
```

세션이 열리면 아래를 그대로 붙여 넣는다.

```
이 세션은 docs/WEEK5_HANDOFF.md 의 범위만 맡는다. 보고서·Notion·배포·새 기능은 건드리지 않는다.
문서를 먼저 읽고 0~5절을 순서대로 진행해줘. 기대값은 고치지 말고, 틀린 결과는 문서에 적힌 곳에서
원인을 찾아 고쳐. 문서에 없는 문제나 기대값이 틀렸다고 보이는 경우는 멈추고 나에게 물어봐.
```

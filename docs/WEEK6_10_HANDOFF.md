# 6~10주차 인계 — 로컬 실행 항목과 담당자 결정 항목

6~10주차 계획 중 클라우드 세션에서 할 수 있는 것은 모두 커밋했다(아래 1절). 이 문서는 남은
두 종류의 요약이다. 2절은 로컬 기기·키·실기가 있어야 하는 실행 항목이고, 로컬 Claude Code
세션에 넘길 범위별 지시와 시작 문장은 LOCAL_HANDOFF_W6_10.md 에 있다. 3절은 담당자가 정해야
하는 항목이고, 배경·선택지·추천은 DECISIONS_W6_10.md 에 풀어 썼다.

로컬 세션 규칙은 WEEK5_HANDOFF.md 와 같다.

- `dart format` 은 바꾼 파일에만 건다.
- 커밋 제목·본문·코드·문서에 AI 어시스턴트의 모델명을 쓰지 않는다.
- 결과 파일과 고친 코드는 `main-7mgmo9` 에 커밋·푸시한다.
- 실험으로 만든 일정·지출·기분 기록은 확인 뒤 지운다.

## 1. 이번에 끝난 것

| 주차 | 내용 | 확인 |
|------|------|------|
| 6 | 맥락 인식 목표 분해(바쁜 요일·완료 패턴), 입력바 두 문장, 일기 시트 위젯 테스트, 시간표 저장 직후 반복 펼침 | 앱·서버 테스트 |
| 7 | 캘린더 월·주·3일·목록, 가계부 내역·지출 달력·카테고리·주간 요약. 뷰는 탭별로 저장 | 계산 단위 테스트, 화면 전환·좁은 폭 위젯 테스트 |
| 8 | Windows OCR(Windows.Media.Ocr)·토스트 알림·Windows Hello·캡처 방지·창 크기 | windows_config_test, 실기 미확인 |
| 9 | 주간 회고 리포트(기기 집계 + 서버 문장 + 숫자 가드), 블로킹 I/O 스레드풀, 동의 기반 인사이트 업로더, 부하 측정 스크립트 | 앱·서버 테스트, 로컬 부하 1200건 오류 0·p95 213ms |
| 10 | 회귀, 새 표면 보안 점검, pytest 취약점 갱신, CI pip-audit | SECURITY_REVIEW_W10.md |

마지막 확인: 앱 `flutter test` 357 통과, 서버 `pytest` 161 통과, 정합 골든 변화 없음.

## 2. 로컬 실행 항목

### 2-0. 준비

```bash
cd ~/d-ai-ly && git pull origin main-7mgmo9
cd backend && source venv/bin/activate && pip install -r requirements.txt
cd ../app && flutter pub get
```

pytest 가 9.0.3 으로, flutter_local_notifications 가 19.5 로 올라갔다. `pip install` 과
`flutter pub get` 을 꼭 다시 한다. macOS 는 첫 빌드 때 `pod install` 이 알림 플러그인을 새로
받는다.

### 2-1. CI 복구 확인

10-02 현재 GitHub Actions 의 모든 잡(backend·parity·app·ios·macos·windows)이 시작 2~9초 만에
로그 없이 실패한다. 잡 주석에 원인이 그대로 있다. "recent account payments have failed or your
spending limit needs to be increased". 비공개 저장소라 푸시 한 번에 약 107분이 과금되고(맥 잡 둘이
90분), 무료 포함량이 바닥난 뒤 결제가 막힌 것이다. 구조 변경안은 DECISIONS_W6_10.md 1번. 담당자가 GitHub 설정 > Billing and plans 에서 Actions 사용량과
결제 상태를 확인한다. 복구되면 Actions 탭에서 CI 를 Run workflow 로 다시 돌리고 확인한다.

- 6잡이 모두 통과하는지. 특히 `windows` 잡은 이번에 C++/WinRT 코드(`windows/runner/daily_channels.cpp`)가
  처음 컴파일된다. 실패하면 로그의 첫 오류를 고친다. 경고가 오류로 바뀌는 설정(/W4 /WX)이라
  변환 경고(C4244 등)가 나올 수 있다. 명시적 캐스트로 고친다.
- `backend` 잡의 새 pip-audit 단계가 통과하는지.
- 결과를 WINDOWS_TARGET.md 끝의 "8주차 구현 결과" 절에 한 줄 적는다.

### 2-2. 130케이스 재평가와 50문장 재비교

6~9주차에 서버 프롬프트는 바꾸지 않았지만, 의존성과 게이트 경로(스레드풀)가 바뀌었다. 같은
명령으로 다시 돌려 5주차 결과(127/130)와 같은지 본다.

```bash
cd ~/d-ai-ly/backend && source venv/bin/activate
D=$(date +%F)
python scripts/eval_100.py | tee scripts/results/eval130_$D.txt
```

50문장 비교(COMPARE_HANDOFF.md)의 D-AI-LY 온라인·오프라인 열도 같은 절차로 한 번 더 돌린다.
타 앱 열은 다시 돌릴 필요 없다.

### 2-3. 배포와 부하 측정

Railway 에 새 코드를 배포한다(새 라우트 `/insights/report`, `/insights/sync`). 인사이트 사본은
`INSIGHTS_DB_PATH` 가 없으면 Railway 볼륨 경로의 `insights.db` 에 생긴다. 볼륨이 붙어 있는지
`scripts/check_volume.py` 로 확인한다. 배포 뒤:

```bash
cd ~/d-ai-ly/backend
BACKEND_API_KEY=<값> python scripts/load_test.py --base https://<배포 주소> -n 300 -c 30
```

LLM 을 부르지 않는 경로만 친다. 스크립트는 요청마다 설치 ID 를 바꾸므로 설치당 분당 한도
(120)에는 걸리지 않고, 같은 IP 버킷(분당 2,400)만 남는다. 300건이면 걸리지 않는다. 429 가
섞이면 서버 결함이 아니라 한도이고, 스크립트가 따로 센다. 결과를 SECURITY_REVIEW_W10.md 1절 표에 적는다.

### 2-4. 앱 실기 확인

macOS 나 Android 에서 다음을 확인하고, 이상한 것은 증상과 함께 기록한다.

| # | 확인 | 기대 |
|---|------|------|
| 1 | 캘린더 상단 토글 → 주 | 시간 격자, 겹친 일정 나란히, 좌우 스와이프로 한 주 이동 |
| 2 | 캘린더 → 3일, 목록 | 3일 격자, 오늘부터 30일 날짜별 목록 |
| 3 | 앱 재시작 | 마지막에 고른 뷰로 열림 |
| 4 | 가계부 → 달력 → 날짜 탭 | 그날 내역, 다시 탭하면 닫힘 |
| 5 | 가계부 → 카테고리 → 항목 탭 / 주간 | 그 카테고리 내역 / 주별 지출·건수·최다 카테고리 |
| 6 | 뷰 전환 체감 | 끊김 없음(제안서 기준 60fps). DevTools Performance 로 한 번 측정 |
| 7 | 홈 상단 회고 버튼 → 이번 주 지금까지 보기 | 숫자 칩 + 문장 + 다음 주 제안. free 는 하루 세 번까지 모델 문장, 그 뒤 "기기에서 만든 기본 회고예요" |
| 8 | 설정 > 상호작용 기록 서버 동기화 켜기 → 문장 몇 개 입력 → 다음 날(또는 데스크톱은 앱 실행 6시간 내) | 서버 `insights.db` 에 메타데이터 행. 원문 없음 |
| 9 | 같은 토글 끄기 | 서버 행 삭제 |

### 2-5. Windows 실기 확인

DEMO_WINDOWS.md 의 7항목 표를 x64 Windows 노트북에서 채운다. 6번(온디바이스 모델) 결과로
`platform_caps.dart` 의 Windows `onDeviceModel` 판정을 정한다.

### 2-6. 온디바이스 실측·q8 (9주차 계획)

제안서 9주차의 "온디바이스 실측·q8 확정"은 기기가 있어야 한다. macOS(Apple Silicon)와
Android 실기에서 오프라인 모드로 50문장 비교의 오프라인 열 절차를 돌리면서 문장당 지연을
기록한다. q8 모델 파일로 바꿔 같은 절차를 한 번 더 돌리고, 함수명 정확도 80% 이상과 무호출
100% 유지 여부로 기본값을 정한다.

### 2-7. 로컬 .env 정리

5주차 실험 때 `backend/.env` 에 넣은 `FEATURE_GATES_DISABLED=1` 을 지운다. 켜 둔 채로는
`pytest` 의 게이트 테스트가 실패하고, 로컬 서버가 상한 없이 돈다.

## 3. 담당자 결정 항목

| # | 항목 | 선택지 | 지금 상태 |
|---|------|--------|-----------|
| 0 | GitHub Actions 결제·CI 비용 구조 | 결제·한도 올리기 / 맥·Windows 잡을 main·수동 실행에서만 / 저장소 공개 | CI 멈춤. 푸시당 약 107분 과금 |
| 1 | 평가 #97 "모레 오후 2시에 팀 회의 있는 거 까먹지 않게 해줘" 정답 | 유지 / 일정 단독 허용 / 일정 + 알람으로 바꾸고 일정 알림 구현 / 둘 다 필수 | 모델은 계속 add_calendar 만. 일정의 알람 칸(alarm_yn)은 저장·아이콘만 되고 실제 알림은 예약되지 않는다 |
| 2 | "매일 영어 단어 30개 외우기를 새 목표로 … 오늘 분량은 … 완료 처리도 같이" 정답 | 정답 유지 + 프롬프트 규칙 / 유지 / 완화 | 지금 정답은 create_goal + complete_task 둘 다 필수. 모델은 create_goal 만 부른다. 앱은 둘 다 불리면 확정 뒤 오늘 태스크를 완료 처리할 수 있다 |
| 3 | free 플랜에 insights_report 열기 | 열기 / 유지 | 잠김. 앱은 기기 기본 문장으로 회고를 보여 준다. 열면 비용은 주 1회 × 사용자 수 |
| 4 | 인사이트 서버 사본 보관 기간 | 건수 상한만 / 기간 상한(예: 1년) 추가 | 주체당 12,000건 상한만 |
| 5 | CI windows 잡을 hard-fail 로 | 올리기 / soft-fail 유지 | soft-fail(continue-on-error) |
| 6 | Dependabot 경보·보안 업데이트 | 켜기 / 끄기 | 저장소 설정이라 코드로 못 켠다 |
| 7 | 사용량 상한 재조정(9주차 계획) | 운영 데이터를 보고 숫자 변경 | `/ops/usage` 의 실사용 집계가 쌓여야 정할 수 있다. 바꿀 곳은 `config/feature_gates.json` 의 숫자뿐 |
| 8 | 하지 않은 9주차 구조 항목 | SSE 스트리밍, LLM 메타 추출기 | SSE 는 함수 호출 응답이 한 덩어리라 체감 이득이 작다. LLM 메타 추출기는 원문을 서버로 보내야 해 동의 정책과 같이 정해야 한다 |
| 9 | 뷰 선택의 "위젯 연동" | 홈 위젯에 선택한 뷰 반영 / 생략 | 생략. 홈 위젯은 Android 만 있고 오늘 요약 한 가지라, 뷰 선택과 이어 붙일 지점이 없다 |
| 10 | 사용성 평가 5명 | 일정·대상 | 사람이 필요한 항목 |

10-02 담당자 결정: 0~6번(DECISIONS_W6_10.md 1~7번)을 추천대로 진행했다. 반영 내용은
DECISIONS_W6_10.md 끝 '결정 결과'에 있다. 남은 결정은 7~10번이다.

## 4. 보고서

6~10주차 주간 보고서는 피드백이 오면 그때 새로 쓴다(담당자 지시). 재료는 이 문서 1절 표,
SECURITY_REVIEW_W10.md, DEMO_WINDOWS.md, 그리고 2절 실행 결과다.

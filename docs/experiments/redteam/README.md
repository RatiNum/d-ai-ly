# 까다로운 문장 사전 점검

전시에서 교수님·관람객이 시험 삼아 칠 만한 문장 40개(redteam_cases.json)로, 시연 전에 약한 곳을 찾고 고칩니다. 비교 50문장(compare_50.json)과 같은 형식이고, 기준일은 전시 첫날 2026-11-26(목)입니다.

| 유형 | 예 |
| R1 정정·부정 | 내일 말고 모레 3시 치과, 치과 예약 취소됐어 |
| R2 범위·기간 | 내일 3시부터 5시까지 회의, 이번 주말 부산 여행 |
| R3 금액 | 점심 만원인데 반은 친구가 냄, 택시비 1만 2천원 |
| R4 날짜 | 이번 달 말에 보고서 마감, 크리스마스 저녁 약속 |
| R5 시각 모호 | 토요일 점심 약속, 내일 8시 헬스 |
| R6 복합 | 모레 치과, 글피 미용실 |
| R7 영어 혼용 | tomorrow 3pm meeting |
| R8 잡담 | 내일 비 온대, 3시간 동안 공부했어 |
| R9 할 일·목표 | 보고서 쓰기 할 일에 추가 |
| R10 오타(벤치마크 밖) | 낼 오후3시 치과예얏 |

## 세 갈래로 잰다

1. 규칙만: 기기의 규칙 경로(모델 없음). 오프라인 시연과 서버 장애 때의 경로입니다.
2. 이상적인 서버 응답 + 앱 보정: 기대값 그대로의 호출에 앱 보정을 덧입힙니다. 여기서 틀리면 모델이 아니라 앱이 맞는 답을 망친 것입니다.
3. 실제 서버 + 앱 보정: 시연과 같은 경로입니다. 여러 번 돌려 회차 사이 흔들림과 되묻기 비율도 봅니다.

## 결과 (2026-11-21)

| 갈래 | 점수 | 비고 |
| 규칙만 | 30/40 (점검 전 25/40) | 남은 실패는 할 일·목표·영어·기념일처럼 규칙 범위 밖 |
| 이상적인 응답 + 앱 보정 | 40/40 (점검 전 39/40) | "글피"를 몰라 미용실 날짜를 모레로 덮어쓰던 것을 고침 |
| 실제 서버 + 앱 보정 | 측정 후 채움 | |

점검에서 고친 것(app/lib/features/input/data/input_normalizer.dart):
- "내일모레" → 모레(전에는 "내일"로 읽힘), "글피" → 3일 뒤.
- "12월 3일 목요일"처럼 날짜 뒤에 붙인 요일은 뗀다(해석기가 요일을 먼저 읽어 이번 주 목요일로 저장하던 문제).
- 새 기록 문장 안에서 바로 고친 날짜("내일 말고 모레", "토요일 아니고 일요일")는 버린 쪽 날짜를 지운다. 저장한 기록을 고치는 문장("옮겨줘")과 금액 정정("9천원 아니고 8천원")은 그대로 둔다.

같은 도구로 비교 50문장을 재면 규칙만 48/50, 이상적인 응답 + 앱 보정 50/50입니다(기준일 2026-10-13).

## 돌리는 법

규칙만과 이상적인 응답(app/ 에서):

    CASES_EVAL=../docs/experiments/redteam/redteam_cases.json CASES_VERBOSE=1 flutter test test/tool/cases_eval_test.dart

실제 서버(앱처럼 정규화한 문장을 보낸다):

    CASES_EVAL=../docs/experiments/redteam/redteam_cases.json CASES_NORM_OUT=/tmp/redteam_norm.json flutter test test/tool/cases_eval_test.dart
    cd ../finetune
    DAILY_API_BASE=<백엔드 주소> python cases_online_eval.py --cases ../docs/experiments/redteam/redteam_cases.json --norm /tmp/redteam_norm.json --repeat 3 -o /tmp/redteam_online.json
    cd ../app
    CASES_EVAL=../docs/experiments/redteam/redteam_cases.json CASES_ONLINE=/tmp/redteam_online.json CASES_VERBOSE=1 flutter test test/tool/cases_eval_test.dart

비교 50문장 반복 측정은 --cases ../docs/experiments/compare_50.json --today 2026-10-13 --repeat 3 으로 같은 순서를 밟습니다(앱 도구에는 CASES_TODAY=2026-10-13).

백엔드 주소는 배포본이면 Railway 주소와 DAILY_API_KEY(배포본의 BACKEND_API_KEY 값)를, 로컬이면 backend 에서 uvicorn main:app 으로 띄운 http://127.0.0.1:8000 을 씁니다. 키는 환경변수로만 넣고 화면·파일에 남기지 않습니다.

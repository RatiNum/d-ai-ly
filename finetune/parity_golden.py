# -*- coding: utf-8 -*-
"""parity_golden.py — 채점기(Python)와 앱(Dart)의 후처리 미러 일치 검증.

challenge_eval.py 의 한국어 보정·가드 함수들은 앱 korean_datetime.dart /
function_gemma_llm.dart 를 손으로 옮긴 **미러**다. 두 벌이 조용히 갈라지면
finetune/README.md 의 수치는 앱이 실제로 내는 값이 아니게 된다 — 어느 쪽 테스트도
그 사실을 잡지 못한다(각자 자기 구현만 검사하므로).

그래서 파이썬 쪽 출력을 골든으로 떨어뜨리고, Dart 쪽 테스트가 같은 입력에 같은
출력을 내는지 대조한다. 어느 한쪽을 고치면 `flutter test` 나 `--check` 중 하나가
반드시 깨진다.

    python parity_golden.py            # 골든 재생성
    python parity_golden.py --check    # 최신인지 확인(CI/커밋 전)
    cd ../app && flutter test test/parity_golden_test.dart   # Dart 대조

모델·GPU 불필요(전부 정규식 수준의 결정적 함수).
"""
import json
import os
import sys

import challenge_eval as ce

OUT = os.path.join(os.path.dirname(__file__), "..", "app", "test", "fixtures", "parity_golden.json")
CHALLENGE = os.path.join(os.path.dirname(__file__), "data", "challenge.jsonl")

# 도전 세트만으로는 가드의 경계가 다 안 밟힌다. 미러가 갈라지기 쉬운 지점을
# 직접 겨냥한 문장들(압축 금액·만원 단독·꼬리 절·미끼 숫자·월말 롤오버).
EDGE = [
    "만원 썼어",
    "삼만원 썼어",  # 한글 수사 — 양쪽 다 못 잡아야 정상(문서화된 한계)
    "만 2천원 결제했어",
    "3만 5천원 나왔어",
    "45만원 들어왔어",
    "4,500원 커피 기록해줘",
    "8천원 점심값 기록",
    "수입으로 넣어줘",
    "실제 결제한 금액으로 가계부에 올려줘",
    "12월 31일 저녁 8시 송년회 잡아줘",
    "1월 3일 오전 9시 회의 등록해줘",
    "오후 3시에 갔다가 5시에 나온 미용실, 컷 값 18000원 기록해줘",
    "월급 280만원 들어왔고 축하한다고 치킨 23000원 시켜먹었다",
    # 오전/오후 모호성 1층 규칙 — 단서·기본값·용도 경계
    "8시 약속 잡아줘",
    "내일 9시 회의 잡아줘",
    "8시 알람 맞춰줘",
    "10시 수업 일정 등록해줘",
    "7시 회식 잡아줘",
    "3시 미팅 등록",
    "12시 점심 약속",
    "새벽 5시 알람",
    "낮 2시 미팅",
    "내일 10시 30분 병원 예약 잡아줘",
    "3만원 나왔는데 반씩 내서 15000원 냈어",
    "밤 11시 반에 약 먹으라고 알람 만들어주고 내일 병원 예약도 잡아줘",
    "그저께 택시비 9500원 썼고 어제 밥값 12000원도 냈어",
    "오늘 오후 3시에 중고로 판 자전거값 8만원 입금됐더라. 수입으로 넣어줘",
    # 한국식 주 계산(월요일 시작) — 접두어+요일·접두어 없는 요일·반복 규칙 제외
    "다음주 목요일 3시 회의 잡아줘",
    "다음 주 금요일 저녁 7시 동창회",
    "담주 수요일 14시 교수님 면담 일정 잡아주세요",
    "이번주 월요일 9시 출근 알람",
    "다다음주 화요일 오후 2시 치과 예약",
    "지난주 화요일 커피값 4500원 썼어",
    "목요일에 병원 예약 잡아줘",
    "월요일 아침 9시 팀 회의 캘린더에 넣어줘",
    "매주 월요일 아침 9시 팀 회의 캘린더에 넣어줘",
    "커피 두 잔 기록해줘",
    "내일 뭐 하지",
    # 비교 실험(compare_50)에서 드러난 표현 — 말일·N일 뒤·다음 달 N일·주말·줄임말·한글 수사
    "이번 달 말일 오후 5시 월세 송금",
    "다음 달 1일 아침 9시 출근",
    "3일 뒤 오후 2시 병원",
    "일주일 뒤 저녁 8시 동창회",
    "2주 뒤 회의",
    "주말에 등산",
    "이번주 금욜 저녁 회식 있음",
    "담주 화욜 세시에 미팅ㅇㅇ",
    "낼 저녁 7시 반 친구랑 밥",
    "낼모레 점심 12시 약속 ㅇㅋ",
    "다담주 월요일 오전 열시 발표 잡아줘",
    "금요일 밤 열한시 반 야근 끝",
    "정오에 점심 약속",
    "두 시간 뒤에 회의",
    "보낼 자료 정리",
    "2025년 10월 6일 동창회 기록",
    "6시 알람 맞춰줘",
    "내일 6시 알람",
    "4시 미팅",
    # 주 없는 접두어 요일·지난/다음 주말·밤 자정 넘김·조사 낀 단서·기간 'N시간'
    "지난 금요일 회의 기록해줘",
    "저번 월요일 커피값 4500원 썼어",
    "다음 월요일 회의 잡아줘",
    "다음 주말에 등산",
    "지난 주말 영화",
    "밤 12시에 알람",
    "밤 1시에 깨워줘",
    "오늘 밤 12시까지 과제 제출",
    "오늘 자정에 출시 알림",
    "오후에 9시 회의",
    "내일 2시간 등산",
    # 소수 만·천 금액
    "택시비 1.5만원 썼어",
    "2.5천원 결제",
    "",
]

SEED_ARGS = {
    "add_calendar": {"title": "고정제목", "date": "1999-01-01", "time": "00:00"},
    "set_alarm": {"label": "고정라벨", "time": "00:00"},
    "add_expense": {"amount": 1, "date": "1999-01-01"},
    "add_income": {"amount": 1},
}


def corpus():
    texts = []
    with open(CHALLENGE, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                texts.append(json.loads(line)["input"])
    texts.extend(EDGE)
    seen, out = set(), []
    for t in texts:  # 순서 보존 중복 제거(골든 diff 를 읽기 쉽게)
        if t not in seen:
            seen.add(t)
            out.append(t)
    return out


def helper_case(text):
    return {
        "text": text,
        "splitClauses": ce.split_korean_clauses(text),
        "actionClauses": ce.action_clauses(text),
        "hasContent": ce.clause_has_content(text),
        "amountCount": ce.count_amount_exprs(text),
        "amountValues": sorted(ce.amount_values(text)),
        "amount": ce.extract_korean_amount(text),
        "dateCount": ce.count_date_exprs(text),
        "date": ce.extract_korean_date(text),
        "timeCount": ce.count_time_exprs(text),
        "time": ce.extract_korean_time(text),
        "timeIntent": ce.time_intent_of(text),
        "timeInferred": (lambda i: None if i is None else i[1])(ce.extract_korean_time_info(text)),
        "ampmInferred": {
            name: ce.ampm_inferred_for(name, text, 1) for name in ("add_calendar", "set_alarm")
        },
    }


def ghost_case(text):
    """본문 근거 금액 + 유령 1건으로 dropGhostAmountCalls 의 4갈래를 모두 밟는다."""
    vals = sorted(ce.amount_values(text))
    calls = [{"name": "add_expense", "arguments": {"amount": v}} for v in vals]
    if not calls:
        calls = [{"name": "add_expense", "arguments": {"amount": 5000}}]
    calls.append({"name": "add_expense", "arguments": {"amount": 999999}})
    calls.append({"name": "add_calendar", "arguments": {"title": "무관"}})
    kept = ce.drop_ghost_amount_calls(calls, text)
    return {"text": text, "calls": calls, "kept": kept}


def fix_cases(text):
    out = []
    for name, args in SEED_ARGS.items():
        for total in (1, 2):
            out.append(
                {
                    "text": text,
                    "name": name,
                    "args": args,
                    "totalCalls": total,
                    "out": ce.fix_datetime(
                        {"name": name, "arguments": args}, text, total
                    ),
                }
            )
    return out


def build():
    texts = corpus()
    return {
        "_note": "finetune/parity_golden.py 가 생성한다. 손으로 고치지 말 것.",
        "today": ce.TODAY.isoformat(),
        "helpers": [helper_case(t) for t in texts],
        "ghost": [ghost_case(t) for t in texts],
        "fix": [c for t in texts for c in fix_cases(t)],
    }


def main():
    data = build()
    text = json.dumps(data, ensure_ascii=False, indent=1) + "\n"
    if "--check" in sys.argv:
        with open(OUT, encoding="utf-8") as f:
            cur = f.read()
        if cur != text:
            print("STALE: 골든이 challenge_eval.py 와 다르다. python parity_golden.py 로 재생성할 것.")
            return 1
        print(f"OK: 골든 최신 (helpers {len(data['helpers'])} · ghost {len(data['ghost'])} · fix {len(data['fix'])})")
        return 0
    os.makedirs(os.path.dirname(OUT), exist_ok=True)
    with open(OUT, "w", encoding="utf-8") as f:
        f.write(text)
    print(f"wrote {os.path.normpath(OUT)} — helpers {len(data['helpers'])} · ghost {len(data['ghost'])} · fix {len(data['fix'])}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

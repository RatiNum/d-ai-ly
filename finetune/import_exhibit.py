"""전시 기록(앱 설정 > 전시 기록 > 기록 내보내기)을 기기 모델 학습·평가 데이터로 바꾼다.

입력: 앱이 내보낸 exhibit_candidates_*.jsonl (한 줄 = 관람객 입력 한 건)
  status  confirmed  고치지 않고 넘어감 → expected 가 정답 후보
          corrected  오전/오후·날짜·분류·끝 시각을 고침 → 고친 값이 반영된 expected
          undone     되돌림 → expected 없음(사람이 붙이기 전엔 쓰지 않음)
          failed     저장한 것이 없음 → expected 없음
  input   앱이 정규화한 문장(기기 모델이 실제로 받는 문장), today 그날 날짜

먼저 사람이 후보 파일을 훑어 틀린 줄을 지우거나 expected 를 고친다. undone·failed 줄에
expected 를 직접 채우면 그 줄도 쓴다("status" 는 그대로 둬도 된다).

출력:
  data/train_exhibit.jsonl  학습용(messages 형식, "Today is <today>. <input>") — train_lora 가 자동 병합
  data/exhibit_eval.jsonl   평가용 홀드아웃(input·expected·today·category)

기기 모델은 기본 4함수(add_calendar·set_alarm·add_expense·add_income)만 배운다 — 다른
함수가 섞인 줄(할 일·목표·고치기 등)은 건너뛰고 개수만 알린다.

  python import_exhibit.py exhibit_candidates_20261127_1830.jsonl [더 많은 파일] [--holdout 0.2] [--seed 7]
  python import_exhibit.py --self-test
"""

import argparse
import json
import os
import random
import sys

from gen_dataset import TOOLS

HERE = os.path.dirname(os.path.abspath(__file__))
SCHEMA = {
    t["function"]["name"]: set(t["function"]["parameters"]["properties"])
    for t in TOOLS
}
REQUIRED = {
    t["function"]["name"]: set(t["function"]["parameters"].get("required", []))
    for t in TOOLS
}


def usable(row):
    """정답으로 쓸 호출 목록, 못 쓰면 (None, 사유)."""
    calls = row.get("expected")
    if not calls:
        return None, "no_expected"
    out = []
    for c in calls:
        name = c.get("name")
        if name not in SCHEMA:
            return None, "other_function"
        args = {k: v for k, v in (c.get("arguments") or {}).items() if k in SCHEMA[name]}
        # 기기 모델 스키마의 필수 인자 — 일정 날짜는 앱이 오늘로 채우므로 그날로 둔다.
        if name == "add_calendar" and "date" not in args and row.get("today"):
            args["date"] = row["today"]
        if not REQUIRED[name] <= set(args):
            return None, "missing_required"
        out.append({"name": name, "arguments": args})
    return out, None


def to_train(row, calls):
    return {
        "messages": [
            {"role": "user", "content": f"Today is {row['today']}. {row['input']}"},
            {
                "role": "assistant",
                "tool_calls": [{"type": "function", "function": c} for c in calls],
            },
        ],
        "tools": TOOLS,
    }


def convert(rows, holdout=0.2, seed=7):
    seen, keep, skipped = set(), [], {}
    for r in rows:
        text = (r.get("input") or "").strip()
        if not text or text in seen:
            skipped["duplicate_or_empty"] = skipped.get("duplicate_or_empty", 0) + 1
            continue
        calls, why = usable(r)
        if calls is None:
            skipped[why] = skipped.get(why, 0) + 1
            continue
        seen.add(text)
        keep.append((r, calls))
    rng = random.Random(seed)
    rng.shuffle(keep)
    n_eval = int(round(len(keep) * holdout))
    evals, trains = keep[:n_eval], keep[n_eval:]
    train = [to_train(r, c) for r, c in trains]
    ev = [
        {
            "input": r["input"],
            "expected": c,
            "today": r["today"],
            "category": f"exhibit_{r.get('status', '')}",
        }
        for r, c in evals
    ]
    return train, ev, skipped


def self_test():
    rows = [
        {"input": "내일 3시 치과", "today": "2026-11-26", "status": "confirmed",
         "expected": [{"name": "add_calendar", "arguments": {"title": "치과", "date": "2026-11-27", "time": "15:00", "end_time": "16:00"}}]},
        {"input": "커피 4500", "today": "2026-11-26", "status": "corrected",
         "expected": [{"name": "add_expense", "arguments": {"amount": 4500, "category": "카페"}}]},
        {"input": "헬스 완료", "today": "2026-11-26", "status": "confirmed",
         "expected": [{"name": "complete_task", "arguments": {"task_hint": "헬스"}}]},
        {"input": "음", "today": "2026-11-26", "status": "failed", "expected": None},
        {"input": "내일 3시 치과", "today": "2026-11-26", "status": "confirmed",
         "expected": [{"name": "add_calendar", "arguments": {"title": "치과"}}]},
        {"input": "금욜 회식", "today": "2026-11-26", "status": "confirmed",
         "expected": [{"name": "add_calendar", "arguments": {"title": "회식"}}]},
    ]
    train, ev, skipped = convert(rows, holdout=0.0)
    assert len(train) == 3 and not ev, (len(train), ev)
    assert skipped == {"other_function": 1, "no_expected": 1, "duplicate_or_empty": 1}, skipped
    first = train[0]["messages"]
    assert first[0]["content"].startswith("Today is 2026-11-26. ")
    args = [m["messages"][1]["tool_calls"][0]["function"]["arguments"] for m in train]
    assert all("end_time" not in a for a in args)  # 기기 스키마 밖 인자는 뺀다
    assert any(a.get("date") == "2026-11-26" for a in args)  # 날짜 없는 일정은 그날로
    print("self-test ok")


def main():
    ap = argparse.ArgumentParser(description=__doc__.split("\n")[0])
    ap.add_argument("files", nargs="*")
    ap.add_argument("--holdout", type=float, default=0.2)
    ap.add_argument("--seed", type=int, default=7)
    ap.add_argument("--self-test", action="store_true")
    a = ap.parse_args()
    if a.self_test:
        self_test()
        return
    if not a.files:
        ap.error("내보낸 exhibit_candidates_*.jsonl 경로를 주세요")
    rows = []
    for f in a.files:
        with open(f, encoding="utf-8") as fh:
            rows += [json.loads(l) for l in fh if l.strip()]
    train, ev, skipped = convert(rows, a.holdout, a.seed)
    data = os.path.join(HERE, "data")
    os.makedirs(data, exist_ok=True)
    for name, items in (("train_exhibit.jsonl", train), ("exhibit_eval.jsonl", ev)):
        with open(os.path.join(data, name), "w", encoding="utf-8") as fh:
            for it in items:
                fh.write(json.dumps(it, ensure_ascii=False) + "\n")
    print(f"rows {len(rows)} → train {len(train)}, eval {len(ev)}, skipped {skipped}")


if __name__ == "__main__":
    sys.exit(main())

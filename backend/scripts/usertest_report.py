# -*- coding: utf-8 -*-
"""usertest_report.py — 웹 사용자 테스트 기록(/usertest/export)을 요약한다.

    # 내보낸 파일로
    python usertest_report.py usertest_export.jsonl -o out/
    # 서버에서 바로 받기 (주소·토큰은 환경변수로만, 화면·파일에 남기지 않는다)
    DAILY_API_BASE=https://<백엔드 주소> ADMIN_TOKEN=<값> python usertest_report.py --fetch -o out/

만드는 것(out/):
  report.md        참가·완료 수, 과제별 성공률·시간·누른 횟수·입력 방법·쉬움 정도, SUS·추천 지수,
                   이 앱 문항 평균, 자유 입력에서 '원하는 대로 저장되지 않음' 목록, 서술형 답
  inputs.csv       입력 한 건 = 한 줄(어느 과제에서, 친 문장, 저장된 호출, 결과, 참가자 평가)
  candidates.jsonl finetune/import_exhibit.py 입력 형식. 참가자가 '네'라고 한 자유 입력과,
                   문장 하나로 바로 성공한 과제 입력만 confirmed(정답 후보)로 둔다. 나머지는
                   needs_label(사람이 expected 를 채워야 씀) — suggested 에 앱이 저장한 호출.

끝까지 마치지 않은 참가도 그때까지의 과제는 센다(그만둔 지점이 데이터다).
"""
import argparse
import csv
import json
import os
import statistics
import sys
import urllib.request
from collections import Counter, defaultdict

TASK_TITLES = {
    "U1": "지출 기록",
    "U2": "일정 넣기",
    "U3": "두 가지 한 번에",
    "U4": "고치기",
    "U5": "알람",
    "U6": "목표 만들기",
    "U7": "찾아보기",
    "U8": "사진으로 일정 넣기",
}
CUSTOM = {
    "accurate": "뜻한 대로 저장됐다",
    "trust": "결과를 믿고 맡길 수 있었다",
    "one_sentence": "문장 하나로 여러 기록이 편했다",
    "faster": "지금 방법보다 빨랐다",
    "evidence": "근거 보기가 도움이 됐다",
}
TOOL_KO = {
    "calendar_app": "캘린더 앱",
    "budget_app": "가계부 앱",
    "memo": "메모 앱",
    "paper": "종이·다이어리",
    "none": "기록 안 함",
}
BEST_KO = {
    "sentence": "문장 입력",
    "quick": "간편 입력",
    "photo": "사진",
    "voice": "음성",
    "form": "직접 입력 화면",
    "unsure": "잘 모르겠음",
}
METHOD_KO = {
    "sentence": "문장",
    "voice": "음성",
    "quick": "간편 입력",
    "tile": "타일",
    "photo": "사진",
    "other": "직접 입력 화면",
    "voice_heard": "(마이크 사용)",
}


def load(path):
    rows = []
    with open(path, encoding="utf-8") as f:
        for line in f:
            line = line.strip()
            if line:
                rows.append(json.loads(line))
    return rows


def fetch():
    base = os.getenv("DAILY_API_BASE")
    token = os.getenv("ADMIN_TOKEN")
    if not base or not token:
        sys.exit("DAILY_API_BASE 와 ADMIN_TOKEN 을 환경변수로 준다")
    req = urllib.request.Request(
        base.rstrip("/") + "/usertest/export", headers={"x-admin-token": token}
    )
    with urllib.request.urlopen(req, timeout=60) as r:
        text = r.read().decode("utf-8")
    return [json.loads(line) for line in text.splitlines() if line.strip()]


def med(xs):
    return statistics.median(xs) if xs else None


def mean(xs):
    return sum(xs) / len(xs) if xs else None


def fmt(x, digits=1):
    if x is None:
        return "-"
    return f"{x:.{digits}f}"


def calls_text(calls):
    out = []
    for c in calls or []:
        args = c.get("arguments") or {}
        keys = ("title", "date", "time", "end_time", "amount", "category", "label", "repeat")
        bits = [f"{k}={args[k]}" for k in keys if k in args and args[k] not in (None, "")]
        out.append(f"{c.get('name')}({', '.join(bits)})")
    return " / ".join(out)


def summarize(events):
    by_session = defaultdict(list)
    for e in events:
        by_session[e["session"]].append(e)
    for evs in by_session.values():
        evs.sort(key=lambda e: e["seq"])

    sessions = list(by_session)
    consented = [s for s in sessions if any(e["type"] == "consent" for e in by_session[s])]
    finished = [s for s in sessions if any(e["type"] == "survey" for e in by_session[s])]
    minutes = [
        e["data"].get("minutes")
        for s in finished
        for e in by_session[s]
        if e["type"] == "done" and e["data"].get("minutes") is not None
    ]

    profiles = [e["data"] for e in events if e["type"] == "profile"]
    tasks = defaultdict(list)
    for e in events:
        if e["type"] == "task":
            tasks[e["data"]["id"]].append(e["data"])
    ease = defaultdict(list)
    ease_comments = defaultdict(list)
    for e in events:
        if e["type"] == "ease":
            ease[e["data"]["id"]].append(e["data"]["score"])
            if e["data"].get("comment"):
                ease_comments[e["data"]["id"]].append(e["data"]["comment"])

    surveys = [e["data"] for e in events if e["type"] == "survey"]

    # 입력과 평가·정정 잇기
    ratings = {}
    rating_comments = {}
    for e in events:
        if e["type"] == "free_rating":
            ratings[(e["session"], e["data"]["ref"])] = e["data"]["ok"]
            if e["data"].get("comment"):
                rating_comments[(e["session"], e["data"]["ref"])] = e["data"]["comment"]
    fixed = Counter()
    for e in events:
        if e["type"] == "fix" and e["data"].get("ref"):
            fixed[(e["session"], e["data"]["ref"])] += 1
    task_result = {}
    for s, evs in by_session.items():
        for e in evs:
            if e["type"] == "task":
                task_result[(s, e["data"]["id"])] = e["data"]
    inputs = []
    for e in events:
        if e["type"] != "input":
            continue
        d = e["data"]
        key = (e["session"], d.get("id"))
        where = d.get("where")
        t = task_result.get((e["session"], where)) if where in TASK_TITLES else None
        inputs.append(
            {
                "session": e["session"],
                "id": d.get("id"),
                "where": where,
                "today": d.get("today"),
                "typed": d.get("typed"),
                "text": d.get("text"),
                "path": d.get("path"),
                "outcome": d.get("outcome"),
                "calls": d.get("calls") or [],
                "user_ok": ratings.get(key),
                "user_comment": rating_comments.get(key, ""),
                "fixes": fixed.get(key, 0),
                "task_success": None if t is None else t.get("success"),
                "task_sentences": None if t is None else t.get("sentences"),
            }
        )
    return {
        "sessions": sessions,
        "consented": consented,
        "finished": finished,
        "minutes": minutes,
        "profiles": profiles,
        "tasks": tasks,
        "ease": ease,
        "ease_comments": ease_comments,
        "surveys": surveys,
        "inputs": inputs,
    }


def nps(scores):
    scores = [s for s in scores if s is not None]
    if not scores:
        return None
    promoters = sum(1 for s in scores if s >= 9)
    detractors = sum(1 for s in scores if s <= 6)
    return 100 * (promoters - detractors) / len(scores)


def report_md(S):
    L = []
    w = L.append
    w("# 웹 사용자 테스트 결과\n")
    w(f"- 들어온 참가: {len(S['sessions'])}명, 동의: {len(S['consented'])}명, 끝까지 마침: {len(S['finished'])}명")
    w(f"- 마친 사람의 소요 시간 중앙값: {fmt(med(S['minutes']))}분\n")

    if S["profiles"]:
        w("## 참가자\n")
        w("| 항목 | 분포 |")
        w("| --- | --- |")
        w("| 나이대 | " + ", ".join(f"{k} {v}" for k, v in Counter(p['age'] for p in S['profiles']).most_common()) + " |")
        tools = Counter(TOOL_KO.get(t, t) for p in S["profiles"] for t in p.get("tools", []))
        w("| 지금 기록하는 곳 | " + ", ".join(f"{k} {v}" for k, v in tools.most_common()) + " |")
        w("| 기록 빈도 | " + ", ".join(f"{k} {v}" for k, v in Counter(p['frequency'] for p in S['profiles']).most_common()) + " |\n")

    w("## 과제\n")
    w("성공은 참가자의 말이 아니라 실제로 저장된 기록으로 판정했습니다. 시간과 누른 횟수는 성공한 시도만의 중앙값입니다(자판 입력은 누른 횟수에 들어가지 않습니다).\n")
    w("| 과제 | 시도 | 성공률 | 시간(초) | 누른 횟수 | 입력 방법 | 문장 수 | 쉬움(1~7) |")
    w("| --- | --- | --- | --- | --- | --- | --- | --- |")
    for tid, title in TASK_TITLES.items():
        rs = S["tasks"].get(tid, [])
        if not rs:
            continue
        ok = [r for r in rs if r.get("success")]
        methods = Counter(METHOD_KO.get(m, m) for r in ok for m in set(r.get("methods") or []))
        w(
            f"| {tid} {title} | {len(rs)} | {100 * len(ok) / len(rs):.0f}% | "
            f"{fmt(med([r['seconds'] for r in ok]))} | {fmt(med([r['taps'] for r in ok]), 0)} | "
            f"{', '.join(f'{k} {v}' for k, v in methods.most_common()) or '-'} | "
            f"{fmt(mean([r.get('sentences', 0) for r in ok]))} | {fmt(mean(S['ease'].get(tid, [])))} |"
        )
    ends = Counter(r.get("end") for rs in S["tasks"].values() for r in rs)
    w("\n끝난 방식: " + ", ".join(f"{k} {v}" for k, v in ends.most_common()) + "\n")

    if S["surveys"]:
        sus = [s["sus_score"] for s in S["surveys"] if s.get("sus_score") is not None]
        w("## 설문\n")
        w(f"- SUS: 평균 {fmt(mean(sus))}, 중앙값 {fmt(med(sus))} (n={len(sus)}). 업계 평균은 68점입니다.")
        w(f"- 추천 지수(NPS): {fmt(nps([s.get('nps') for s in S['surveys']]), 0)} (9~10점 비율 − 0~6점 비율)")
        best = Counter(BEST_KO.get(s.get("best_method"), s.get("best_method")) for s in S["surveys"] if s.get("best_method"))
        w("- 가장 편했던 입력 방법: " + ", ".join(f"{k} {v}" for k, v in best.most_common()) + "\n")
        w("| 이 앱 문항(1~5) | 평균 | 응답 수 |")
        w("| --- | --- | --- |")
        for k, label in CUSTOM.items():
            vals = [s["custom"].get(k) for s in S["surveys"] if (s.get("custom") or {}).get(k)]
            vals = [v for v in vals if v and v > 0]
            not_used = sum(1 for s in S["surveys"] if (s.get("custom") or {}).get(k) == 0)
            extra = f" (안 써 봄 {not_used})" if not_used else ""
            w(f"| {label} | {fmt(mean(vals))} | {len(vals)}{extra} |")
        w("")

    free = [i for i in S["inputs"] if i["where"] == "free"]
    rated = [i for i in free if i["user_ok"] is not None]
    w("## 자유 입력\n")
    w(f"- 입력 {len(free)}건, 평가 {len(rated)}건 중 '원하는 대로 저장됨' {sum(1 for i in rated if i['user_ok'])}건\n")
    bad = [i for i in rated if not i["user_ok"]]
    if bad:
        w("| 친 문장 | 저장된 것 | 참가자 설명 |")
        w("| --- | --- | --- |")
        for i in bad:
            w(f"| {i['typed']} | {calls_text(i['calls']) or i['outcome']} | {i['user_comment']} |")
        w("")

    all_inputs = S["inputs"]
    if all_inputs:
        w("## 입력 경로\n")
        w("- 처리한 곳: " + ", ".join(f"{k} {v}" for k, v in Counter(i['path'] for i in all_inputs).most_common()))
        w("- 결과: " + ", ".join(f"{k} {v}" for k, v in Counter(i['outcome'] for i in all_inputs).most_common()))
        w(f"- 저장 직후 정정이 붙은 입력: {sum(1 for i in all_inputs if i['fixes'])}건\n")

    w("## 서술형 답\n")
    for key, title in (("good", "좋았던 점"), ("bad", "불편하거나 헷갈렸던 점"), ("wish", "있었으면 하는 기능")):
        texts = [s.get(key) for s in S["surveys"] if s.get(key)]
        w(f"### {title}\n")
        for t in texts:
            w(f"- {t}")
        if not texts:
            w("- (없음)")
        w("")
    if any(S["ease_comments"].values()):
        w("### 과제별 메모\n")
        for tid, cs in S["ease_comments"].items():
            for c in cs:
                w(f"- {tid}: {c}")
        w("")
    return "\n".join(L)


def write_inputs_csv(S, path):
    with open(path, "w", encoding="utf-8-sig", newline="") as f:
        wr = csv.writer(f)
        wr.writerow(["session", "where", "typed", "text", "saved", "outcome", "path", "user_ok", "user_comment", "fixes", "task_success"])
        for i in S["inputs"]:
            wr.writerow([
                i["session"], i["where"], i["typed"], i["text"], calls_text(i["calls"]),
                i["outcome"], i["path"], i["user_ok"], i["user_comment"], i["fixes"], i["task_success"],
            ])


def candidates(S):
    out = []
    for i in S["inputs"]:
        confirmed = i["user_ok"] is True or (
            i["task_success"] and i["task_sentences"] == 1 and not i["fixes"]
        )
        row = {
            "id": f"{i['session']}-{i['id']}",
            "today": i["today"],
            "typed": i["typed"],
            "input": i["text"] or i["typed"],
            "status": "confirmed" if confirmed and i["calls"] else "needs_label",
            "expected": i["calls"] if confirmed and i["calls"] else None,
            "suggested": i["calls"],
            "path": i["path"],
            "outcome": i["outcome"],
            "source": "usertest",
        }
        out.append(row)
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("export", nargs="?", help="/usertest/export 로 받은 JSONL")
    ap.add_argument("--fetch", action="store_true", help="서버에서 바로 받는다(환경변수)")
    ap.add_argument("-o", "--out", default="usertest_out")
    a = ap.parse_args()
    if a.fetch:
        events = fetch()
    elif a.export:
        events = load(a.export)
    else:
        ap.error("파일이나 --fetch 를 준다")
    os.makedirs(a.out, exist_ok=True)
    S = summarize(events)
    with open(os.path.join(a.out, "report.md"), "w", encoding="utf-8") as f:
        f.write(report_md(S))
    write_inputs_csv(S, os.path.join(a.out, "inputs.csv"))
    cands = candidates(S)
    with open(os.path.join(a.out, "candidates.jsonl"), "w", encoding="utf-8") as f:
        for r in cands:
            f.write(json.dumps(r, ensure_ascii=False) + "\n")
    print(
        f"참가 {len(S['sessions'])} · 마침 {len(S['finished'])} · 입력 {len(S['inputs'])} · "
        f"정답 후보 {sum(1 for r in cands if r['status'] == 'confirmed')} → {a.out}/"
    )


if __name__ == "__main__":
    main()

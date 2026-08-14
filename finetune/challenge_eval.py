# -*- coding: utf-8 -*-
"""challenge_eval.py — 난이도 도전 세트 평가(멀티콜·무호출·시스템 보정 포함).

사용: python challenge_eval.py <model_dir> [challenge.jsonl]
채점:
  - name: 생성된 함수명 멀티셋 == 기대 멀티셋 (무호출이면 빈 셋 일치)
  - full: name 일치 + 기대 호출별 필수 인자 일치
    (amount 수치 동일 / date·time 문자열 동일 / title·label 은 느슨 포함 비교)
시스템 정확도 = 모델 출력에 앱과 동일한 한국어 날짜·시각 코드 보정을 적용한 뒤 채점.
"""
import json
import re
import sys
from collections import Counter
from datetime import date, timedelta

import torch
from transformers import AutoModelForCausalLM, AutoTokenizer

from gen_dataset import TOOLS

TODAY = date(2026, 8, 10)

CALL_RE = re.compile(
    r"<start_function_call>(?:call|declaration):(\w+)\{(.*?)\}"
    r"(?:<end_function_call>|$)",
    re.S,
)
ARG_RE = re.compile(r"(\w+):(?:<escape>(.*?)<escape>|([-\d.]+))")
# Qwen/hermes 계열 포맷: <tool_call>{"name":..,"arguments":{..}}</tool_call>
TOOL_CALL_RE = re.compile(r"<tool_call>\s*(\{.*?\})\s*</tool_call>", re.S)
# Qwen3.5 신포맷: <function=name><parameter=k>v</parameter>...</function>
QWEN35_FN_RE = re.compile(r"<function=(\w+)>(.*?)</function>", re.S)
QWEN35_PARAM_RE = re.compile(r"<parameter=(\w+)>\s*(.*?)\s*</parameter>", re.S)


def _coerce(v):
    try:
        return float(v) if "." in v else int(v)
    except ValueError:
        return v


def parse_calls(text):
    out = []
    for m in CALL_RE.finditer(text):  # FunctionGemma 포맷
        args = {}
        for a in ARG_RE.finditer(m.group(2)):
            k, sv, nv = a.group(1), a.group(2), a.group(3)
            args[k] = sv if sv is not None else (
                float(nv) if "." in nv else int(nv)
            )
        out.append({"name": m.group(1), "arguments": args})
    if out:
        return out
    for m in TOOL_CALL_RE.finditer(text):  # Qwen(hermes) 포맷 — 대체 베이스 비교용
        try:
            obj = json.loads(m.group(1))
        except json.JSONDecodeError:
            continue
        if isinstance(obj, dict) and obj.get("name"):
            out.append({"name": obj["name"], "arguments": obj.get("arguments") or {}})
    if out:
        return out
    for m in QWEN35_FN_RE.finditer(text):  # Qwen3.5 XML 포맷
        args = {
            a.group(1): _coerce(a.group(2))
            for a in QWEN35_PARAM_RE.finditer(m.group(2))
        }
        out.append({"name": m.group(1), "arguments": args})
    return out


# ── 앱 korean_datetime.dart 와 동일한 보정 ──────────────────────────────────
def extract_korean_date(text):
    if "오늘" in text:
        return TODAY.isoformat()
    if "내일" in text:
        return (TODAY + timedelta(days=1)).isoformat()
    if "모레" in text:
        return (TODAY + timedelta(days=2)).isoformat()
    if "그저께" in text or "그제" in text:
        return (TODAY - timedelta(days=2)).isoformat()
    if "어제" in text:
        return (TODAY - timedelta(days=1)).isoformat()
    m = re.search(r"(\d{1,2})\s*월\s*(\d{1,2})\s*일", text)
    if m:
        mo, d = int(m.group(1)), int(m.group(2))
        cand = date(TODAY.year, mo, d)
        if cand < TODAY:
            cand = date(TODAY.year + 1, mo, d)
        return cand.isoformat()
    return None


def extract_korean_time(text):
    m = re.search(
        r"(오전|오후|아침|저녁|밤|낮)?\s*(\d{1,2})\s*시\s*(반|(\d{1,2})\s*분)?", text
    )
    if not m:
        return None
    hour = int(m.group(2))
    if m.group(1) in ("오후", "저녁", "밤") and hour < 12:
        hour += 12
    if hour > 23:
        return None
    minute = 30 if m.group(3) == "반" else int(m.group(4) or 0)
    return f"{hour:02d}:{minute:02d}"


_ACTION = re.compile(
    r"기록|적어|넣어|잡아|잡고|맞춰|추가|설정|등록|올려|올리고|만들|해줘|해달|부탁|처리|"
    r"썼|결제|샀|냈|들어왔|받았|입금|울려|해놔|해라|박아|ㄱㄱ"
)
_ANCHOR = re.compile(
    r"원|\d\s*시|알람|알림|일정|예약|회의|약속|미팅|수입|월급|급여|용돈|지출|썼|결제|샀|냈|기록|입금"
)


def split_korean_clauses(text):
    """앱 splitKoreanClauses 미러."""
    parts = [p.strip() for p in re.split(r"\s*그리고\s+|(?<=고),?\s+|\.\s+|,\s+", text) if p.strip()]
    merged = []
    for p in parts:
        if merged and not _ANCHOR.search(p):
            merged[-1] = merged[-1] + " " + p
        else:
            merged.append(p)
    out = []
    for p in merged:
        if out and not _ANCHOR.search(out[-1]):
            out[-1] = out[-1] + " " + p
        else:
            out.append(p)
    return out or [text]


def action_clauses(text):
    """파싱 대상 절 목록 — 앱 clauseQualifies 미러 + 선행 조각 병합.

    행동 동사가 없는 조각을 그냥 버리면 '밤 11시 반에 약 먹으라고 / 알람 만들어주고'
    처럼 시각·날짜가 잘려 나간다. 한국어는 수식어가 앞에 오므로 뒤따르는 행동 절에
    붙여 문맥을 보존한다(행동 절이 없이 끝나는 꼬리 조각은 그대로 버림 = 미끼 필터).
    """
    out, buf = [], ""
    for c in split_korean_clauses(text):
        buf = f"{buf} {c}".strip() if buf else c
        if _ACTION.search(c):
            out.append(buf)
            buf = ""
    return out


def count_date_exprs(text):
    n = sum(text.count(k) for k in ["오늘", "내일", "모레", "그저께", "그제", "어제"])
    return n + len(re.findall(r"\d{1,2}\s*월\s*\d{1,2}\s*일", text))


# 앱 extractKoreanAmount 미러 — 숫자 기반 표기만(한글 수사는 모델 담당).
_AMOUNT_EXPR = re.compile(
    r"\d*\s*만\s*\d+\s*천\s*원"
    r"|\d[\d,]*\s*만\s*원"
    r"|(?<![일이삼사오육칠팔구십백천\d,])만\s*원"
    r"|\d[\d,]*\s*천\s*원"
    r"|\d[\d,]*\s*원"
)


def extract_korean_amount(text):
    m = _AMOUNT_EXPR.search(text)
    if not m:
        return None
    s = m.group(0).replace(",", "")
    c = re.search(r"(\d*)\s*만\s*(\d+)\s*천", s)
    if c:
        return (int(c.group(1)) if c.group(1) else 1) * 10000 + int(c.group(2)) * 1000
    man = re.search(r"(\d*)\s*만", s)
    if man:
        return (int(man.group(1)) if man.group(1) else 1) * 10000
    chun = re.search(r"(\d+)\s*천", s)
    if chun:
        return int(chun.group(1)) * 1000
    return int(re.search(r"\d+", s).group(0))


def count_amount_exprs(text):
    return len(_AMOUNT_EXPR.findall(text))


def count_time_exprs(text):
    return len(re.findall(r"\d{1,2}\s*시", text))


def fix_datetime(call, text, total_calls):
    """앱 _fixDateTime 과 동일한 가드: 단일 호출 + 표현 1개일 때만 덮어쓰기."""
    name, args = call["name"], dict(call["arguments"])
    single = total_calls == 1
    if name in ("add_calendar", "add_expense"):
        dc = count_date_exprs(text)
        if single and dc == 1:
            d = extract_korean_date(text)
            if d:
                args["date"] = d
        elif name == "add_expense" and dc == 0:
            args.pop("date", None)
    if name in ("add_calendar", "set_alarm"):
        if single and count_time_exprs(text) == 1:
            t = extract_korean_time(text)
            if t:
                args["time"] = t
    # 압축 금액 보정(앱 fixDateTime 과 동일 가드)
    if name in ("add_expense", "add_income"):
        if single and count_amount_exprs(text) == 1:
            a = extract_korean_amount(text)
            if a is not None:
                args["amount"] = a
    return {"name": name, "arguments": args}


REQUIRED = {
    "add_calendar": ["title", "date"],
    "set_alarm": ["label", "time"],
    "add_expense": ["amount"],
    "add_income": ["amount"],
}
LOOSE = {"title", "label"}


def arg_ok(key, exp, got):
    if key in LOOSE:
        e = re.sub(r"\s", "", str(exp))
        g = re.sub(r"\s", "", str(got))
        return e in g or g in e
    if isinstance(exp, (int, float)):
        try:
            return float(exp) == float(got)
        except (TypeError, ValueError):
            return False
    return str(exp) == str(got)


def score(expected, got):
    """(name_ok, full_ok)"""
    if Counter(c["name"] for c in expected) != Counter(c["name"] for c in got):
        return False, False
    used = [False] * len(got)
    for e in expected:
        hit = False
        for i, g in enumerate(got):
            if used[i] or g["name"] != e["name"]:
                continue
            reqs = REQUIRED[e["name"]]
            if all(
                k in g["arguments"] and arg_ok(k, e["arguments"][k], g["arguments"][k])
                for k in reqs
                if k in e["arguments"]
            ):
                used[i] = hit = True
                break
        if not hit:
            return True, False
    return True, True


def main():
    model_dir = sys.argv[1]
    path = sys.argv[2] if len(sys.argv) > 2 else "data/challenge.jsonl"
    tokenizer = AutoTokenizer.from_pretrained(model_dir)
    model = AutoModelForCausalLM.from_pretrained(
        model_dir, torch_dtype=torch.bfloat16, attn_implementation="eager"
    ).to("cuda")
    model.eval()

    def gen_calls(text):
        prompt = tokenizer.apply_chat_template(
            [{"role": "user", "content": f"Today is {TODAY.isoformat()}. {text}"}],
            tools=TOOLS,
            add_generation_prompt=True,
            tokenize=False,
            enable_thinking=False,  # Qwen3 계열 thinking 차단(타 템플릿은 무시)
        )
        inputs = tokenizer(prompt, return_tensors="pt").to("cuda")
        with torch.no_grad():
            out = model.generate(
                # Qwen JSON 포맷은 장황해 멀티콜이 160 을 넘을 수 있음.
                **inputs, max_new_tokens=256, do_sample=False,
                pad_token_id=tokenizer.eos_token_id,
            )
        gen = tokenizer.decode(
            out[0][inputs["input_ids"].shape[1]:], skip_special_tokens=False
        )
        raw = parse_calls(gen)
        # 멀티 호출이면 전체 문장 기준으론 날짜·시각·금액 표현이 2개 이상이라
        # 보정 가드에 전부 막힌다 → 절 수와 호출 수가 같을 때만 절 문맥으로 좁혀
        # 호출별 보정을 살린다(모델은 문장 순서대로 호출을 내므로 순서 매칭).
        if len(raw) >= 2:
            clauses = action_clauses(text)
            if len(clauses) == len(raw):
                return [fix_datetime(c, cl, 1) for c, cl in zip(raw, clauses)]
        return [fix_datetime(c, text, len(raw)) for c in raw]

    rows = [json.loads(l) for l in open(path, encoding="utf-8")]
    stats = {}
    fails = []
    for r in rows:
        # 앱과 동일한 시스템 파이프라인: 전체 → (호출<2 이면) 절 분할 재시도
        got = gen_calls(r["input"])
        if len(got) < 2:
            clauses = action_clauses(r["input"])
            if len(clauses) >= 2:
                combined = []
                for c in clauses:
                    combined.extend(gen_calls(c))
                if len(combined) >= 2 or (not got and combined):
                    got = combined
        name_ok, full_ok = score(r["expected"], got)
        cat = r["category"]
        s = stats.setdefault(cat, [0, 0, 0])
        s[0] += 1
        s[1] += name_ok
        s[2] += full_ok
        if not full_ok:
            fails.append((cat, r["input"], r["expected"], got))

    print(f"\n=== challenge: {model_dir} (n={len(rows)}) ===")
    tn = sum(s[0] for s in stats.values())
    tnm = sum(s[1] for s in stats.values())
    tf = sum(s[2] for s in stats.values())
    print(f"{'category':13s} {'n':>3s} {'name':>7s} {'full':>7s}")
    for cat, (n, nm, fl) in sorted(stats.items()):
        print(f"{cat:13s} {n:3d} {nm / n:6.1%} {fl / n:6.1%}")
    print(f"{'TOTAL':13s} {tn:3d} {tnm / tn:6.1%} {tf / tn:6.1%}")
    print("\n--- failures ---")
    for cat, inp, exp, got in fails:
        print(f"[{cat}] {inp}")
        print(f"  기대: {json.dumps(exp, ensure_ascii=False)}")
        print(f"  출력: {json.dumps(got, ensure_ascii=False)}\n")


if __name__ == "__main__":
    main()

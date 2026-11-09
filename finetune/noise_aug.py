# -*- coding: utf-8 -*-
"""noise_aug.py — 학습 문장을 지저분한 입력 7유형으로 비틀어 증강한다(라벨 상속).

    python noise_aug.py [n_per_row=1] [--src data/train.jsonl ...]   # → data/train_noisy.jsonl
    python noise_aug.py --self-test                                  # 모델·GPU 없이 수 초

유형은 지저분한 입력 벤치마크(docs/experiments/noisy/README.md)와 같다:
  1 띄어쓰기 없음 · 2 두벌식 자판 오타 · 3 줄임말·초성 · 4 조사 생략·어순 · 5 한글 수사 ·
  6 받아쓰기 오류 · 7 복합(둘 이상)

라벨(tool_calls)은 그대로 물려받는다. 그래서 비튼 문장에서도 날짜·시각·금액이 같은 값으로
읽혀야 한다 — `key_values()` 가 숫자와 한글 표기(세시·사천오백원·낼·담주·10:30)를 모두
읽어 원문과 같은 값인지 확인하고, 다르면 버린다. 자판 오타는 값 낱말(날짜·때·숫자 단위)이
아닌 음절에만 낸다.

벤치마크 문장(지저분한 원문과 깔끔한 문장 모두)과 띄어쓰기를 뺀 글자가 같은 학습 문장은
원본이든 증강이든 넣지 않는다 — 벤치마크 수치가 학습 데이터 암기가 되지 않게.

앱에서는 기기 모델이 정규화된 문장(input_normalizer.dart)을 받는다. 이 증강은 정규화가
고치지 못한 잡음(제목 낱말 오타, 처음 보는 줄임 등)에 모델이 덜 흔들리게 하는 몫이다.
"""
import json
import os
import random
import re
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from hangul_keys import CHO, JONG, JUNG  # noqa: E402

BENCH = os.path.join(HERE, "..", "docs", "experiments", "noisy", "noisy_cases.json")
TYPES = ["spacing", "typo", "slang", "order", "numeral", "stt"]  # + mixed(둘 이상)

# ── 값 읽기(검증용) ─────────────────────────────────────────────────────────────
NATIVE = {"한": 1, "두": 2, "세": 3, "네": 4, "다섯": 5, "여섯": 6, "일곱": 7, "여덟": 8,
          "아홉": 9, "열": 10, "열한": 11, "열두": 12}
NATIVE_ALT = "|".join(sorted(NATIVE, key=len, reverse=True))
SINO = {"일": 1, "이": 2, "삼": 3, "사": 4, "오": 5, "육": 6, "칠": 7, "팔": 8, "구": 9}
SMALL = {"십": 10, "백": 100, "천": 1000}
BIG = {"만": 10000, "억": 100000000}
MERIDIEM = {"오전": "am", "아침": "am", "새벽": "am", "am": "am", "오후": "pm", "저녁": "pm",
            "밤": "pm", "pm": "pm", "낮": "noon", "점심": "noon"}
DATE_WORDS = [("낼모레", "모레"), ("낼 모레", "모레"), ("모래", "모레"), ("다담주", "다다음주"),
              ("담주", "다음주"), ("담달", "다음달"), ("낼", "내일"), ("욜", "요일")]


def sino_number(s):
    """'사천오백'·'4천5백'·'만오천' → 정수. 형식이 아니면 None."""
    s = re.sub(r"\s+", "", s)
    if not s:
        return None
    total = section = 0
    pending = None
    last_small, last_big = 10 ** 6, 10 ** 12
    i = 0
    while i < len(s):
        m = re.match(r"\d+", s[i:])
        if m:
            if pending is not None:
                return None
            pending = int(m.group(0))
            i += len(m.group(0))
            continue
        ch = s[i]
        if ch in SINO:
            if pending is not None:
                return None
            pending = SINO[ch]
        elif ch in SMALL:
            if SMALL[ch] >= last_small:
                return None
            section += (1 if pending is None else pending) * SMALL[ch]
            pending, last_small = None, SMALL[ch]
        elif ch in BIG:
            if BIG[ch] >= last_big:
                return None
            section += pending or 0
            total += (section or 1) * BIG[ch]
            section, pending, last_small, last_big = 0, None, 10 ** 6, BIG[ch]
        else:
            return None
        i += 1
    return total + section + (pending or 0)


def key_values(text):
    """문장의 (날짜 낱말, 시각, 금액) — 표기가 달라도 값이 같으면 같다."""
    t = text.replace(",", "")
    for a, b in DATE_WORDS:
        t = t.replace(a, b)
    t = re.sub(r"\s+", "", t)
    dates = sorted(re.findall(r"오늘|내일|모레|어제|그저께|다다음주|다음주|이번주|지난주|"
                              r"다음달|이번달|말일|주말|[월화수목금토일]요일|\d+월\d+일|\d+일(?:뒤|후)", t))
    # 내일·모레 안의 겹침 제거('내일모레' 같은 것은 위에서 모레로 바뀐다)
    times = []
    for m in re.finditer(r"(오전|오후|아침|저녁|밤|낮|새벽|점심|am|pm)?(?:에)?"
                         rf"(\d{{1,2}}|{NATIVE_ALT})시(?!간)(반|(\d{{1,2}}|[이삼사오]?십[일이삼사오육칠팔구]?|"
                         r"[일이삼사오육칠팔구])분)?", t):
        h = int(m.group(2)) if m.group(2).isdigit() else NATIVE[m.group(2)]
        mins = 30 if m.group(3) == "반" else (
            0 if m.group(4) is None else (int(m.group(4)) if m.group(4).isdigit() else sino_number(m.group(4))))
        times.append((MERIDIEM.get(m.group(1) or "", ""), h, mins))
    for m in re.finditer(r"(오전|오후|아침|저녁|밤|낮|새벽|am|pm)?(\d{1,2}):(\d{2})", t):
        times.append((MERIDIEM.get(m.group(1) or "", ""), int(m.group(2)), int(m.group(3))))
    amounts = []
    for m in re.finditer(r"([\d.일이삼사오육칠팔구십백천만억]+)원", t):
        run = m.group(1)
        if re.fullmatch(r"\d+(?:\.\d+)?만", run):
            amounts.append(round(float(run[:-1]) * 10000))
            continue
        # 앞쪽 낱말 글자(구원·사원)를 떼어 가며 수가 되는 가장 긴 꼬리를 찾는다.
        for k in range(len(run)):
            v = sino_number(run[k:])
            if v is not None and (k == 0 or re.search(r"[\d십백천만억]", run[k:])):
                amounts.append(v)
                break
    # 단위 없는 숫자 금액(세 자리 이상)
    amounts += [int(x) for x in re.findall(r"(?<![\d:.])(\d{3,})(?![\d:]|원|시|분|일|월|년|보|명|개)", t)]
    return sorted(dates), sorted(times), sorted(amounts)


# ── 비틀기 ─────────────────────────────────────────────────────────────────────
ROWS = ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
POS = {c: (r, i) for r, row in enumerate(ROWS) for i, c in enumerate(row)}

# 값이 실린 낱말 — 자판 오타를 내지 않는다(라벨을 지키기 위해).
PROTECTED = re.compile(r"오늘|내일|모레|어제|그저께|다음|이번|지난|주말|[월화수목금토일]요일|오전|오후|"
                       r"아침|저녁|점심|밤|낮|새벽|매일|매월|매달|평일|\d|시|분|원|반|월|일|만|천")


def _nbrs(k):
    if k.lower() not in POS:
        return []
    r, i = POS[k.lower()]
    out = []
    for dr, di in [(0, -1), (0, 1), (-1, 0), (-1, 1), (1, 0), (1, -1)]:
        rr, ii = r + dr, i + di
        if 0 <= rr < 3 and 0 <= ii < len(ROWS[rr]):
            out.append(ROWS[rr][ii])
    return out


def slip_syllable(ch, rng):
    """음절 하나에 두벌식 실수 하나(이웃 키·받침 누락). 못 만들면 None."""
    o = ord(ch) - 0xAC00
    if not 0 <= o < 11172:
        return None
    c, j, t = o // 588, (o % 588) // 28, o % 28
    opts = [(CHO.index(k), j, t) for k in _nbrs(CHO[c]) if k in CHO]
    if len(JUNG[j]) == 1:
        opts += [(c, JUNG.index(k), t) for k in _nbrs(JUNG[j]) if k in JUNG]
    if t and len(JONG[t]) == 1:
        opts.append((c, j, 0))
        opts += [(c, j, JONG.index(k)) for k in _nbrs(JONG[t]) if k in JONG]
    if not opts:
        return None
    c2, j2, t2 = rng.choice(opts)
    return chr(0xAC00 + c2 * 588 + j2 * 28 + t2)


def n_spacing(t, rng):
    return t.replace(" ", "") if rng.random() < 0.6 else re.sub(r"\s+(?=\S)", lambda m: "" if rng.random() < .6 else " ", t)


def n_typo(t, rng):
    words = t.split(" ")
    idx = [i for i, w in enumerate(words) if re.fullmatch(r"[가-힣]{2,}", w) and not PROTECTED.search(w)]
    if not idx:
        return None
    i = rng.choice(idx)
    w = words[i]
    k = rng.randrange(len(w))
    s = slip_syllable(w[k], rng)
    if s is None:
        return None
    words[i] = w[:k] + s + w[k + 1:]
    return " ".join(words)


SLANG = [(r"(?<![가-힣])내일(?=\s|$)", "낼"), (r"다음\s*주", "담주"), (r"(?<![가-힣])모레", "낼모레"),
         (r"([월화수목금토일])요일", r"\1욜"), (r"다음\s*달", "담달")]
TAILS = [" ㄱㄱ", "ㄱㄱ", " ㅇㅋ", " ㅋㅋ", " ㅠㅠ", "ㅎㅎ", " ㅇㅇ"]


def n_slang(t, rng):
    out = t
    for pat, rep in rng.sample(SLANG, len(SLANG)):
        if re.search(pat, out) and rng.random() < .7:
            out = re.sub(pat, rep, out, count=1)
    if rng.random() < .6:
        out = out.rstrip(".!") + rng.choice(TAILS)
    return out if out != t else out + rng.choice(TAILS)


def n_order(t, rng):
    out = re.sub(r"(?<=[가-힣])(?:에서|에는|에|을|를|은|는|이랑|랑)(?=\s)", "", t)
    words = out.split(" ")
    if len(words) >= 3 and rng.random() < .7:
        k = rng.randrange(1, len(words))
        words = words[k:] + words[:k]
    return " ".join(words)


def _sino_of(n):
    """정수 → 한자어 수(1~99,999,999)."""
    digits = "영일이삼사오육칠팔구"

    def under_10k(x):
        s = ""
        for u, name in ((1000, "천"), (100, "백"), (10, "십")):
            q, x = divmod(x, u)
            if q:
                s += ("" if q == 1 else digits[q]) + name
        return s + (digits[x] if x else "")
    man, rest = divmod(n, 10000)
    return (("" if man == 1 else under_10k(man)) + "만" if man else "") + under_10k(rest)


def _native_hour(h):
    return {v: k for k, v in NATIVE.items()}.get(h)


def n_numeral(t, rng):
    out = re.sub(r"(?<!\d)(\d{1,2})\s*시(?!간)",
                 lambda m: (_native_hour(int(m.group(1))) or m.group(1)) + ("시" if rng.random() < .5 else " 시"), t)
    out = re.sub(r"(?<=시)\s*(\d{1,2})\s*분", lambda m: " " + _sino_of(int(m.group(1))) + "분", out)

    def money(m):
        v = int(m.group(1).replace(",", ""))
        return (_sino_of(v) if v < 100000000 else m.group(1)) + ("원" if rng.random() < .6 else " 원")
    out = re.sub(r"(?<![\d.])(\d[\d,]*)\s*원", money, out)
    return out


SPLIT = ["회의", "예약", "알람", "미팅", "약속", "저녁", "아침", "점심", "월급"]


def n_stt(t, rng):
    out = t
    for w in rng.sample(SPLIT, len(SPLIT)):
        if w in out and rng.random() < .6:
            out = out.replace(w, w[0] + " " + w[1], 1)
    out = re.sub(r"(?<!\d)(\d{1,2})\s*시\s*(\d{1,2})\s*분", lambda m: f"{m.group(1)}:{int(m.group(2)):02d}", out)
    out = re.sub(r"(?<!\d)(\d{1,2})\s*시\s*반", lambda m: f"{m.group(1)}:30", out) if rng.random() < .5 else out
    out = re.sub(r"(?<![\d,])(\d{4,})(?=\s*원)", lambda m: f"{int(m.group(1)):,}", out)
    out = re.sub(r"(?<![가-힣])모레", "모래", out) if rng.random() < .5 else out
    if out == t or rng.random() < .5:
        out = out.rstrip(".") + "."
    return out


OPS = {"spacing": n_spacing, "typo": n_typo, "slang": n_slang, "order": n_order,
       "numeral": n_numeral, "stt": n_stt}


def noisify(text, kind, rng):
    """→ 비튼 문장 또는 None(값을 지키지 못했거나 바뀐 게 없음)."""
    if kind == "mixed":
        a, b = rng.sample([k for k in TYPES if k != "spacing"], 2)
        out = OPS[a](text, rng)
        out = OPS[b](out, rng) if out else None
        if out and rng.random() < .4:
            out = n_spacing(out, rng)
    else:
        out = OPS[kind](text, rng)
    if not out or out.strip() == text.strip():
        return None
    return out if key_values(out) == key_values(text) else None


# ── 데이터 ─────────────────────────────────────────────────────────────────────
def squash(s):
    return re.sub(r"\s+", "", s)


def benchmark_texts(path=BENCH):
    with open(path, encoding="utf-8") as f:
        cases = json.load(f)["cases"]
    return {squash(c[k]) for c in cases for k in ("text", "clean")}


def split_prompt(content):
    prefix, text = content.split(". ", 1)
    return prefix, text


def augment(rows, n_per_row, rng, banned):
    out, rejected, excluded = [], 0, 0
    kinds = TYPES + ["mixed"]
    for r in rows:
        prefix, text = split_prompt(r["messages"][0]["content"])
        if squash(text) in banned:
            excluded += 1
            continue
        for _ in range(n_per_row):
            kind = rng.choice(kinds)
            noisy = noisify(text, kind, rng)
            if noisy is None:
                rejected += 1
                continue
            if squash(noisy) in banned:
                excluded += 1
                continue
            nr = json.loads(json.dumps(r, ensure_ascii=False))
            nr["messages"][0]["content"] = f"{prefix}. {noisy}"
            nr["noise"] = kind
            out.append(nr)
    return out, rejected, excluded


def main(argv):
    n_per_row = int(argv[0]) if argv and argv[0].isdigit() else 1
    srcs = [os.path.join(HERE, "data", "train.jsonl")]
    if "--src" in argv:
        srcs = argv[argv.index("--src") + 1:]
    rows = []
    for p in srcs:
        with open(p, encoding="utf-8") as f:
            rows += [json.loads(line) for line in f if line.strip()]
    rng = random.Random(20261109)
    out, rejected, excluded = augment(rows, n_per_row, rng, benchmark_texts())
    path = os.path.join(HERE, "data", "train_noisy.jsonl")
    with open(path, "w", encoding="utf-8") as f:
        for r in out:
            r.pop("noise", None)
            f.write(json.dumps(r, ensure_ascii=False) + "\n")
    print(f"채택 {len(out)} · 값 불일치·무변화 반려 {rejected} · 벤치마크 겹침 제외 {excluded} → {path}")
    return 0


# ── 자기 검증 ──────────────────────────────────────────────────────────────────
SAMPLES = [
    "내일 오후 3시 팀 회의 잡아줘",
    "다음 주 금요일 저녁 7시 반 동창회",
    "스타벅스에서 커피 4500원 썼어",
    "어제 택시비 12000원 기록해줘",
    "모레 오전 10시 30분 치과 예약",
    "월급 280만원 들어왔어",
    "매일 아침 6시 반 기상 알람 맞춰줘",
    "11월 20일 오후 2시 면접",
    "토요일 낮 12시 점심 약속",
    "오늘 뭐 먹지",
]


def self_test():
    # 값 읽기: 표기가 달라도 같은 값
    assert sino_number("사천오백") == 4500 and sino_number("만오천") == 15000
    assert sino_number("이백팔십만") == 2800000 and sino_number("4천5백") == 4500
    assert sino_number("이삼") is None
    assert key_values("내일 오후 3시 회의") == key_values("낼 오후 세시 회의")
    assert key_values("커피 4500원") == key_values("커피 사천오백 원")
    assert key_values("오전 10시 30분") == key_values("오전 10:30") == key_values("오전 열시 삼십분")
    assert key_values("다음 주 금요일") == key_values("담주 금욜")
    assert key_values("내일 3시") != key_values("모레 3시")
    assert key_values("커피 4500원") != key_values("커피 5400원")
    assert _sino_of(4500) == "사천오백" and _sino_of(2800000) == "이백팔십만" and _sino_of(15000) == "만오천"

    rng = random.Random(7)
    made = {k: 0 for k in TYPES + ["mixed"]}
    for _ in range(40):
        for s in SAMPLES:
            for k in made:
                out = noisify(s, k, rng)
                if out is None:
                    continue
                assert key_values(out) == key_values(s), (k, s, out)
                assert out != s
                made[k] += 1
    assert all(v > 0 for v in made.values()), made

    # 자판 오타는 값 낱말을 건드리지 않는다
    for _ in range(200):
        out = n_typo("내일 오후 3시 팀 회의", rng)
        assert out is None or out.startswith("내일 오후 3시 "), out

    # 벤치마크 문장은 원본도 증강도 제외
    banned = benchmark_texts()
    assert squash("내일 3시 치과 예약") in banned  # 벤치마크 1번의 깔끔한 문장
    row = {"messages": [{"role": "user", "content": "Today is 2026-08-10. 내일 3시 치과 예약"},
                        {"role": "assistant", "tool_calls": []}]}
    out, _, excluded = augment([row], 3, random.Random(1), banned)
    assert out == [] and excluded == 1

    print("noise_aug self-test OK —", ", ".join(f"{k} {v}" for k, v in made.items()))
    rng = random.Random(3)
    for k in TYPES + ["mixed"]:
        print(f"  {k:<8} {SAMPLES[0]} → {noisify(SAMPLES[0], k, rng) or noisify(SAMPLES[2], k, rng)}")
    return 0


if __name__ == "__main__":
    if "--self-test" in sys.argv:
        sys.exit(self_test())
    sys.exit(main(sys.argv[1:]))

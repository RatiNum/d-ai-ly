# -*- coding: utf-8 -*-
"""challenge_eval.py — 난이도 도전 세트 평가(멀티콜·무호출·시스템 보정 포함).

사용: python challenge_eval.py <model_dir> [challenge.jsonl]
채점:
  - name: 생성된 함수명 멀티셋 == 기대 멀티셋 (무호출이면 빈 셋 일치)
  - full: name 일치 + 기대 호출별 필수 인자 일치
    (amount 수치 동일 / date·time 문자열 동일 / title·label 은 느슨 포함 비교)
시스템 정확도 = 모델 출력에 앱과 동일한 한국어 날짜·시각 코드 보정을 적용한 뒤 채점.
"""
import calendar
import json
import re
import sys
from collections import Counter
from datetime import date, timedelta

TODAY = date(2026, 8, 10)

# torch/transformers 는 main() 안에서만 import 한다 — 이 파일의 보정·채점 헬퍼는
# 앱 Dart 코드의 미러라서 ML 의존성 없이 임포트돼야 한다(파이프라인 정책 리플레이,
# parity_golden.py 의 교차 언어 대조가 GPU 없는 환경에서 돌아야 하므로).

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
_WEEKDAY_INDEX = {"월": 1, "화": 2, "수": 3, "목": 4, "금": 5, "토": 6, "일": 7}
_WEEK_RELATIVE = re.compile(r"(다다음|다담|이번|다음|담|지난|저번)\s*주\s*(월|화|수|목|금|토|일)(요일|욜)")
_PREFIXED_WEEKDAY = re.compile(r"(다다음|다음|지난|저번)\s*(월|화|수|목|금|토|일)(요일|욜)")
_BARE_WEEKDAY = re.compile(r"(월|화|수|목|금|토|일)(요일|욜)")
_WEEKLY_REPEAT = re.compile(r"매주|격주|매\s*(월|화|수|목|금|토|일)(요일|욜)")
_WEEK_OFFSET = {"이번": 0, "다음": 1, "담": 1, "다다음": 2, "다담": 2, "지난": -1, "저번": -1}
_DAYS_AHEAD = re.compile(r"(\d+)\s*일\s*(뒤|후)")
_WEEKS_AHEAD = re.compile(r"(일주일|(\d+)\s*주)\s*(뒤|후)")
_MONTH_END = re.compile(r"(다음\s*달|담\s*달|내달|이번\s*달|이달)?\s*(말일|월말)")
_MONTH_DAY = re.compile(r"(다음\s*달|담\s*달|내달|이번\s*달|이달)\s*(\d{1,2})\s*일")
_MONTH_DATE = re.compile(r"(?:(\d{4})\s*년\s*)?(\d{1,2})\s*월\s*(\d{1,2})\s*일")
_NAEL = re.compile(r"(^|\s)낼(?![가-힣])")


def _last_day_of(year, month):
    while month > 12:
        month -= 12
        year += 1
    return date(year, month, calendar.monthrange(year, month)[1])


_WEEKEND = re.compile(r"(?:(다다음|다담|이번|다음|담|지난|저번)\s*(?:주\s*)?)?주말")


def _weekend_date(text):
    m = _WEEKEND.search(text)
    if not m:
        return None
    offset = _WEEK_OFFSET.get(m.group(1), 0)
    if offset:
        monday = TODAY - timedelta(days=TODAY.isoweekday() - 1)
        return (monday + timedelta(days=offset * 7 + 5)).isoformat()
    if TODAY.isoweekday() == 7:
        return TODAY.isoformat()
    return (TODAY + timedelta(days=(6 - TODAY.isoweekday()) % 7)).isoformat()


def _week_relative_date(text):
    """한국식 주 계산 미러 — 월요일 시작. '다음 주 목요일'은 일요일에 말해도 바로 돌아오는 목요일."""
    m = _WEEK_RELATIVE.search(text)
    if m:
        monday = TODAY - timedelta(days=TODAY.isoweekday() - 1)
        d = monday + timedelta(days=_WEEK_OFFSET[m.group(1)] * 7 + _WEEKDAY_INDEX[m.group(2)] - 1)
        return d.isoformat()
    p = _PREFIXED_WEEKDAY.search(text)
    if p:
        target = _WEEKDAY_INDEX[p.group(2)]
        if p.group(1) in ("지난", "저번"):
            back = (TODAY.isoweekday() - target) % 7
            return (TODAY - timedelta(days=back or 7)).isoformat()
        ahead = (target - TODAY.isoweekday()) % 7 or 7
        return (TODAY + timedelta(days=ahead + (7 if p.group(1) == "다다음" else 0))).isoformat()
    if _WEEKLY_REPEAT.search(text):
        return None
    b = _BARE_WEEKDAY.search(text)
    if not b:
        return None
    ahead = (_WEEKDAY_INDEX[b.group(1)] - TODAY.isoweekday()) % 7
    return (TODAY + timedelta(days=ahead)).isoformat()


def _count_weekday_exprs(text):
    rest = _WEEK_RELATIVE.sub(" ", text)
    rel = len(_WEEK_RELATIVE.findall(text)) + len(_PREFIXED_WEEKDAY.findall(rest))
    rest = _PREFIXED_WEEKDAY.sub(" ", rest)
    if _WEEKLY_REPEAT.search(rest):
        return rel
    return rel + len(_BARE_WEEKDAY.findall(rest))


def extract_korean_date(text):
    """그 날 밤 자정을 넘긴 시각('오늘 밤 12시', '오늘 자정')이면 하루 뒤(앱 미러)."""
    d = _extract_date(text)
    if d is None or not _past_midnight_of_night(text):
        return d
    return (date.fromisoformat(d) + timedelta(days=1)).isoformat()


def _past_midnight_of_night(text):
    if count_time_exprs(text) != 1:
        return False
    return "자정" in text or bool(
        re.search(r"밤\s*(?:(?:에|엔|에는)\s*)?(12|[1-4])\s*시(?!간)", normalize_korean_hours(text))
    )


def _extract_date(text):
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
    if _NAEL.search(text):
        return (TODAY + timedelta(days=1)).isoformat()
    weekly = _week_relative_date(text)
    if weekly:
        return weekly
    weekend = _weekend_date(text)
    if weekend:
        return weekend
    m = _DAYS_AHEAD.search(text)
    if m:
        return (TODAY + timedelta(days=int(m.group(1)))).isoformat()
    m = _WEEKS_AHEAD.search(text)
    if m:
        n = 1 if m.group(2) is None else int(m.group(2))
        return (TODAY + timedelta(days=7 * n)).isoformat()
    m = _MONTH_DAY.search(text)
    if m:
        month = TODAY.month + (0 if m.group(1).startswith("이") else 1)
        last = _last_day_of(TODAY.year, month)
        day = min(int(m.group(2)), last.day)
        return date(last.year, last.month, day).isoformat()
    m = _MONTH_END.search(text)
    if m:
        nxt = m.group(1) is not None and not m.group(1).startswith("이")
        return _last_day_of(TODAY.year, TODAY.month + (1 if nxt else 0)).isoformat()
    m = _MONTH_DATE.search(text)
    if m:
        mo, d = int(m.group(2)), int(m.group(3))
        if m.group(1):
            return date(int(m.group(1)), mo, d).isoformat()
        cand = date(TODAY.year, mo, d)
        if cand < TODAY:
            cand = date(TODAY.year + 1, mo, d)
        return cand.isoformat()
    return None


# 앱 korean_datetime.dart 의 오전/오후 규칙 미러(3계층 대응의 1층). 갈라지면
# parity_golden --check 가 잡는다.
_PM_CUE = re.compile(r"약속|회식|저녁|영화|퇴근|술|야근|데이트|야식|공연|모임|디너")
_AM_CUE = re.compile(r"출근|수업|기상|운동|아침|등교|조식|브런치|모닝")
_ALARM_INTENT = re.compile(r"알람|알림|깨워|기상")


def time_intent_of(text):
    return "alarm" if _ALARM_INTENT.search(text) else "calendar"


_NUMERAL_HOUR = re.compile(r"(열두|열한|열|아홉|여덟|일곱|여섯|다섯|네|세|두|한)\s*시(?!간)")
_NUMERAL_HOURS = {"한": 1, "두": 2, "세": 3, "네": 4, "다섯": 5, "여섯": 6, "일곱": 7, "여덟": 8,
                  "아홉": 9, "열": 10, "열한": 11, "열두": 12}


def normalize_korean_hours(text):
    """한글 수사 시각('세시')과 정오·자정을 숫자 표기로(앱 normalizeKoreanHours 미러)."""
    t = _NUMERAL_HOUR.sub(lambda m: f"{_NUMERAL_HOURS[m.group(1)]}시", text)
    return t.replace("정오", "12시").replace("자정", "0시")


def extract_korean_time_info(text, intent=None):
    """(HH:MM, inferred) — inferred 는 오전/오후를 규칙이 기본값으로 고른 경우."""
    m = re.search(
        r"(오전|오후|아침|저녁|밤|낮|새벽)?\s*(?:(?:에|엔|에는)\s*)?"
        r"(\d{1,2})\s*시(?!간)\s*(반|(\d{1,2})\s*분)?",
        normalize_korean_hours(text),
    )
    if not m:
        return None
    hour = int(m.group(2))
    meridiem = m.group(1)
    inferred = False
    if meridiem is not None:
        if meridiem in ("밤", "새벽") and hour == 12:
            hour = 0  # 밤 12시 = 자정
        elif meridiem == "밤" and hour <= 4:
            pass  # 밤 1~4시는 자정을 넘긴 새벽
        elif meridiem in ("오후", "저녁", "밤") and 1 <= hour < 12:
            hour += 12
        if meridiem == "낮" and 1 <= hour <= 6:
            hour += 12
    elif 1 <= hour <= 6:
        hour += 12
        if (intent or time_intent_of(text)) == "alarm":
            inferred = True
    elif 7 <= hour <= 11:
        if _PM_CUE.search(text):
            hour += 12
        elif not _AM_CUE.search(text):
            inferred = True
            if (intent or time_intent_of(text)) == "calendar":
                hour += 12
    if hour > 23:
        return None
    minute = 30 if m.group(3) == "반" else int(m.group(4) or 0)
    return f"{hour:02d}:{minute:02d}", inferred


def extract_korean_time(text):
    info = extract_korean_time_info(text)
    return None if info is None else info[0]


def ampm_inferred_for(name, text, total_calls):
    if name not in ("add_calendar", "set_alarm"):
        return False
    if total_calls != 1 or count_time_exprs(text) != 1:
        return False
    intent = "alarm" if name == "set_alarm" else "calendar"
    info = extract_korean_time_info(text, intent)
    return bool(info and info[1])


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
    n = sum(text.count(k) for k in ["오늘", "내일", "모레", "그저께", "그제", "어제", "주말"])
    n += len(_NAEL.findall(text))
    n += _count_weekday_exprs(text)
    n += len(_DAYS_AHEAD.findall(text))
    n += len(_WEEKS_AHEAD.findall(text))
    n += len(_MONTH_DAY.findall(text))
    n += len(_MONTH_END.findall(text))
    return n + len(_MONTH_DATE.findall(text))


# 앱 extractKoreanAmount 미러 — 숫자 기반 표기만(한글 수사는 모델 담당).
_AMOUNT_EXPR = re.compile(
    r"\d*\s*만\s*\d+\s*천\s*원"
    r"|\d[\d,]*(?:\.\d+)?\s*만\s*원"
    r"|(?<![일이삼사오육칠팔구십백천\d,])만\s*원"
    r"|\d[\d,]*(?:\.\d+)?\s*천\s*원"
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
    man = re.search(r"(\d*(?:\.\d+)?)\s*만", s)
    if man:
        return int((float(man.group(1)) if man.group(1) else 1) * 10000 + 0.5)  # Dart round() 미러
    chun = re.search(r"(\d+(?:\.\d+)?)\s*천", s)
    if chun:
        return int(float(chun.group(1)) * 1000 + 0.5)
    return int(re.search(r"\d+", s).group(0))


def count_amount_exprs(text):
    return len(_AMOUNT_EXPR.findall(text))


_AMOUNT_CALLS = ("add_expense", "add_income")


def amount_values(text):
    """본문에 실제로 등장한 금액 값 집합."""
    out = set()
    for m in _AMOUNT_EXPR.finditer(text):
        v = extract_korean_amount(m.group(0))
        if v is not None:
            out.add(v)
    return out


def drop_ghost_amount_calls(calls, text):
    """본문에 근거가 없는 금액 호출을 제거(앱 dropGhostAmountCalls 미러).

    방해 문장에서 모델이 미끼 숫자를 금액으로 오독해 호출을 하나 더 만드는 실패가
    반복된다('5시에 나온' → amount 5000). 본문의 금액 표현과 대조해 근거 없는
    금액 호출만 지운다.

    가드 두 겹: 본문에 금액 표현이 하나도 없으면 판단 근거가 없으므로 손대지 않고,
    금액 호출이 전부 지워지는 경우에도 적용하지 않는다(최소 1콜 보존).
    한계: _AMOUNT_EXPR 은 숫자 표기만 잡으므로 한글 수사 금액('삼만원')은 근거
    집합에 안 잡힌다 — 숫자 금액과 한글 수사 금액이 섞인 다중 호출에서는
    정답 호출을 지울 수 있다. 그 경우 첫 번째 가드가 못 막으므로 주의.
    """
    money_ids = {id(c) for c in calls if c["name"] in _AMOUNT_CALLS}
    if len(money_ids) < 2:
        return calls
    vals = amount_values(text)
    if not vals:
        return calls
    keep_ids = {
        id(c)
        for c in calls
        if id(c) in money_ids and c["arguments"].get("amount") in vals
    }
    if not keep_ids or len(keep_ids) == len(money_ids):
        return calls
    return [c for c in calls if id(c) not in money_ids or id(c) in keep_ids]


def clause_has_content(text):
    """금액·시각·날짜 중 하나라도 있는 절인가.

    없으면 앞 절을 다시 지시하는 꼬리 절이다('실제 결제한 금액으로 가계부에
    올려줘', '수입으로 넣어줘'). 이런 절에 모델을 다시 태우면 근거 없는 금액의
    유령 호출이 나와, 이미 얻은 정답 단일 호출을 밀어낸다.
    """
    return bool(
        count_amount_exprs(text) or count_time_exprs(text) or count_date_exprs(text)
    )


def count_time_exprs(text):
    return len(re.findall(r"\d{1,2}\s*시(?!간)", normalize_korean_hours(text)))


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
    import torch
    from transformers import AutoModelForCausalLM, AutoTokenizer

    from gen_dataset import TOOLS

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
        # 유령 금액 호출은 보정 이전에 걷어낸다 — 1콜로 줄어야 fix_datetime 의
        # single 가드가 다시 켜져 금액·날짜 덮어쓰기가 살아난다.
        raw = drop_ghost_amount_calls(raw, text)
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
            # 이미 호출을 얻었다면 내용 없는 꼬리 절은 다시 묻지 않는다. 전체 문장이
            # 아무것도 못 냈을 때만 전 절을 질의해 '무호출'을 구제한다.
            targets = (
                clauses if not got else [c for c in clauses if clause_has_content(c)]
            )
            if len(targets) >= 2:
                combined = []
                for c in targets:
                    combined.extend(gen_calls(c))
                combined = drop_ghost_amount_calls(combined, r["input"])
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

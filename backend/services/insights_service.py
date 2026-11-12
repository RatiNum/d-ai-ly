"""
insights_service.py — 주간 회고 리포트 문장 생성.

집계는 앱이 기기에서 끝내고 숫자만 보낸다. 서버는 그 숫자 사이의 관계를 사람
말로 풀어 한 문단(summary)과 다음 주 제안 한 문장(suggestion)을 만든다.

할루시네이션 가드: 모델 문장에 나온 숫자가 집계에서 나올 수 있는 값이 아니면
문장을 버린다(source=guarded). 앱은 그때 자기 기본 문장을 쓴다. 회고는 사용자가
자기 기록과 대조해 읽는 글이라, 틀린 숫자 한 개가 리포트 전체의 신뢰를 깎는다.
"""
import json
import logging
import re
from typing import Any, Dict, Optional, Set

from google.genai import types

from services.llm_call import call_llm
from services.llm_common import KOREAN_POLITE_RULE, make_client, thinking_off
from services.pii_masking import PIIMasking

logger = logging.getLogger(__name__)

_WD = ["월", "화", "수", "목", "금", "토", "일"]

INSIGHTS_SYSTEM = """You are the weekly-review writer of D-AI-LY, a Korean daily-management app.
You receive ONE week's numbers that the app aggregated on the user's device.
Write in Korean, warm and concrete, never preachy.
""" + KOREAN_POLITE_RULE + """
Return JSON: {"summary": "...", "suggestion": "..."}
- summary: ONE paragraph, 2-4 sentences, at most 220 characters. Interpret the
  RELATIONSHIPS between the numbers (e.g. low-mood day vs busy day, spending change
  vs completion change). Do not just list them.
- suggestion: ONE sentence, one small concrete action for next week.
- Use ONLY numbers given below (you may round money to 만원, e.g. 123,000원 → 12만 원).
  Never invent amounts, counts, percentages or dates. If a comparison value is
  missing, do not compare.
- If mood notes are given, you may refer to their theme, never quote personal details.
- No markdown, no emoji."""


def _won(v: float) -> str:
    return f"{round(v):,}원"


def build_report_prompt(stats: Dict[str, Any]) -> str:
    lines = [f"Week: {stats['week_start']} ~ {stats['week_end']} (Mon-Sun)"]
    lines.append(f"Spending: {_won(stats.get('expense_total') or 0)}")
    prev = stats.get("expense_prev")
    if prev is not None:
        lines.append(f"Spending last week: {_won(prev)}")
    if stats.get("income_total"):
        lines.append(f"Income: {_won(stats['income_total'])}")
    cats = stats.get("top_categories") or []
    if cats:
        lines.append(
            "Top categories: "
            + ", ".join(f"{c['category']} {_won(c['total'])}" for c in cats)
        )
    planned = int(stats.get("tasks_planned") or 0)
    done = int(stats.get("tasks_done") or 0)
    if planned:
        lines.append(f"Tasks done: {done}/{planned} ({round(done / planned * 100)}%)")
        cp = stats.get("completion_prev")
        if cp is not None:
            lines.append(f"Completion last week: {round(cp * 100)}%")
    if stats.get("events_count"):
        lines.append(f"Calendar events: {stats['events_count']}")
    if stats.get("busiest_weekday"):
        lines.append(f"Busiest day: {_WD[stats['busiest_weekday'] - 1]}요일")
    if stats.get("mood_avg") is not None and stats.get("mood_count"):
        lines.append(
            f"Mood average: {stats['mood_avg']:.1f}/5 over {stats['mood_count']} days"
        )
        if stats.get("mood_prev_avg") is not None:
            lines.append(f"Mood last week: {stats['mood_prev_avg']:.1f}/5")
        if stats.get("low_mood_weekday"):
            lines.append(f"Lowest mood day: {_WD[stats['low_mood_weekday'] - 1]}요일")
    notes = [n for n in (stats.get("mood_notes") or []) if n.strip()]
    if notes:
        masker = PIIMasking()
        lines.append("Mood notes: " + " / ".join(masker.mask(n[:60]) for n in notes[:5]))
    lines.append("Write the JSON now.")
    return "\n".join(lines)


def allowed_numbers(stats: Dict[str, Any]) -> Set[str]:
    """집계에서 나올 수 있는 숫자 표기(쉼표 제거). 1~7 과 100 은 늘 허용(요일·'한 가지'·%)."""
    vals: Set[float] = set(range(0, 8)) | {100, 5}
    money = [stats.get("expense_total"), stats.get("expense_prev"), stats.get("income_total")]
    money += [c.get("total") for c in stats.get("top_categories") or []]
    exp, prev = stats.get("expense_total"), stats.get("expense_prev")
    if exp is not None and prev is not None:
        money.append(abs(exp - prev))
        if prev:
            vals.add(round(abs(exp - prev) / prev * 100))
    for m in money:
        if m is None:
            continue
        vals.add(round(m))
        # 만원·천원 단위 반올림 표기(12만, 12.3만, 4천). 만원은 버림도 쓴다(305,100원 →
        # '30만 원 정도', 11-12 리허설).
        vals.add(round(m / 10000))
        vals.add(int(m // 10000))
        vals.add(round(m / 10000, 1))
        vals.add(round(m / 1000))
    planned = int(stats.get("tasks_planned") or 0)
    done = int(stats.get("tasks_done") or 0)
    vals.update({planned, done, max(planned - done, 0), int(stats.get("events_count") or 0)})
    rate = None
    if planned:
        rate = round(done / planned * 100)
        vals.add(rate)
    cp = stats.get("completion_prev")
    if cp is not None:
        vals.add(round(cp * 100))
        if rate is not None:
            vals.add(abs(rate - round(cp * 100)))
    for k in ("mood_avg", "mood_prev_avg"):
        if stats.get(k) is not None:
            vals.add(round(stats[k], 1))
            vals.add(round(stats[k]))
    if stats.get("mood_avg") is not None and stats.get("mood_prev_avg") is not None:
        vals.add(round(abs(stats["mood_avg"] - stats["mood_prev_avg"]), 1))
    vals.add(int(stats.get("mood_count") or 0))
    # 날짜(월·일)
    for k in ("week_start", "week_end"):
        d = str(stats.get(k) or "")
        m = re.match(r"(\d{4})-(\d{2})-(\d{2})", d)
        if m:
            vals.update({int(m.group(1)), int(m.group(2)), int(m.group(3))})
    out: Set[str] = set()
    for v in vals:
        f = float(v)
        out.add(str(int(f)) if f.is_integer() else f"{f:.1f}")
    return out


_NUM = re.compile(r"\d[\d,]*(?:\.\d+)?")
# '30만 5천 원' — 만·천 단위를 나눠 쓴 금액. 토막('30', '5')으로 보면 30 이 집계에 없어
# 맞는 문장을 버린다(11-12 리허설, 305,100원). 천 원 단위 한 값(305천)으로 합쳐 본다.
_MAN_CHEON = re.compile(r"(\d+)\s*만\s*(\d)\s*천")


def invented_numbers(text: str, stats: Dict[str, Any]) -> list[str]:
    allowed = allowed_numbers(stats)
    text = _MAN_CHEON.sub(lambda m: f"{int(m.group(1)) * 10 + int(m.group(2))}천", text)
    bad = []
    for tok in _NUM.findall(text):
        n = tok.replace(",", "")
        try:
            f = float(n)
        except ValueError:
            continue
        key = str(int(f)) if f.is_integer() else f"{f:.1f}"
        if key not in allowed:
            bad.append(tok)
    return bad


def parse_report(raw: str) -> Dict[str, Optional[str]]:
    text = (raw or "").strip()
    text = re.sub(r"^```(?:json)?\s*|\s*```$", "", text)
    data = json.loads(text)
    summary = str(data.get("summary") or "").strip()
    suggestion = str(data.get("suggestion") or "").strip()
    if not summary:
        raise ValueError("empty summary")
    return {"summary": summary[:400], "suggestion": suggestion[:200] or None}


class InsightsService:
    def __init__(self, api_key: Optional[str] = None):
        self.client = make_client(api_key)

    async def weekly_report(self, stats: Dict[str, Any]) -> Dict[str, Any]:
        response = await call_llm(
            feature="insights_report",
            contents=build_report_prompt(stats),
            config=types.GenerateContentConfig(
                system_instruction=INSIGHTS_SYSTEM,
                temperature=0.4,
                response_mime_type="application/json",
                thinking_config=thinking_off(),
            ),
            client=self.client,
        )
        report = parse_report(response.text or "")
        bad = invented_numbers(
            f"{report['summary']} {report['suggestion'] or ''}", stats
        )
        if bad:
            # 어떤 숫자가 걸렸는지 서버 로그에 남긴다(문장 자체는 남기지 않는다).
            logger.info("insights_report guarded: invented=%s week=%s", bad, stats.get("week_start"))
            return {"summary": None, "suggestion": None, "source": "guarded", "invented": bad}
        return {**report, "source": "llm"}

"""
coach_service.py — COACH 실행 로직(LLM 의존 생성).

create_goal / reschedule_goal 은 functions.py 에서 자연어 *hint* 만 추출한다.
앱이 그 hint 로 DB 레코드를 해소한 뒤, 아래 두 LLM 생성 작업을 백엔드에 요청한다:
  1) decompose  — 목표를 주차별 태스크로 자동 분해 (FR-GOAL-02)
  2) reschedule — 남은 태스크를 상황(3케이스)에 맞춰 재배분 (FR-GOAL-04)

complete_task / check_progress 는 앱 로컬 SQLite 연산이라 백엔드를 거치지 않는다.

구조화 출력(JSON)을 위해 function calling 이 아니라 response_schema 를 쓴다.
모델/설정은 llm_service 와 동일: config/model_routing.json 체인, temperature 0, thinking off.
"""
import json
import math
from datetime import date, datetime, timedelta, timezone
from typing import Any, Dict, List, Optional
from zoneinfo import ZoneInfo

from google.genai import types

from services.llm_call import call_llm
from services.llm_common import make_client, thinking_off

DEFAULT_WEEKS = 4  # 마감일이 없을 때 기본 분해 주차 수

_Type = types.Type

# 분해/재조정 공통 출력 스키마: {"tasks": [{week_number, title, scheduled_date}]}
TASKS_RESPONSE_SCHEMA = types.Schema(
    type=_Type.OBJECT,
    properties={
        "tasks": types.Schema(
            type=_Type.ARRAY,
            items=types.Schema(
                type=_Type.OBJECT,
                properties={
                    "week_number": types.Schema(
                        type=_Type.INTEGER, description="1부터 시작하는 주차."
                    ),
                    "title": types.Schema(
                        type=_Type.STRING, description="태스크 제목(한국어)."
                    ),
                    "scheduled_date": types.Schema(
                        type=_Type.STRING,
                        description="권장 수행일 YYYY-MM-DD. blocked_dates 는 피한다.",
                    ),
                },
                required=["week_number", "title"],
            ),
        ),
    },
    required=["tasks"],
)

COACH_SYSTEM = """You are the COACH planner of D-AI-LY.
You break personal goals into concrete tasks and reschedule them.
Rules:
- Output ONLY JSON matching the provided schema. No prose outside JSON.
- Task titles MUST be written in Korean, concrete and actionable, and ALL DISTINCT.
  NEVER output the same title repeated across weeks.
- Do NOT create one identical task per week. Cap the total at about 12 tasks; for long
  horizons, group weeks into phases/milestones rather than one row per week.
- For saving goals, use increasing cumulative milestones (예: '8월까지 100만원 모으기'),
  not identical weekly deposits.
- Schedule dates as YYYY-MM-DD and never place a task on a blocked date."""


_KST = ZoneInfo("Asia/Seoul")


def kst_today(now: Optional[datetime] = None) -> date:
    """앱이 날짜를 안 보냈을 때의 '오늘' — 서버 시계(UTC)가 아니라 한국 날짜.

    UTC 로 잡으면 한국 아침(00~09시)에는 어제부터 계획이 시작된다.
    """
    return (now or datetime.now(timezone.utc)).astimezone(_KST).date()


def _parse_date(s: Any) -> Optional[date]:
    """YYYY-MM-DD 만 날짜로 본다. 비었거나 깨졌으면 None.

    모델이 낸 날짜 하나가 깨졌다고 분해·재조정 전체가 실패하면 안 된다.
    """
    if not s or not isinstance(s, str):
        return None
    try:
        return datetime.strptime(s.strip(), "%Y-%m-%d").date()
    except ValueError:
        return None


def compute_total_weeks(start: date, deadline: Optional[date]) -> int:
    """시작일~마감일을 주 단위로 환산(최소 1주). 마감 없으면 기본값."""
    if deadline is None:
        return DEFAULT_WEEKS
    days = (deadline - start).days
    if days <= 0:
        return 1
    return max(1, (days + 6) // 7)


_WD = "월화수목금토일"


def _wd_names(days: List[int]) -> str:
    return "·".join(_WD[d - 1] for d in sorted(set(days)) if 1 <= d <= 7)


def context_prompt_lines(ctx: Optional[Dict[str, Any]]) -> List[str]:
    """생활 패턴 숫자 → 프롬프트 지시. 판단은 모델이, 날짜 옮기기는 코드가 한다."""
    if not ctx:
        return []
    lines = ["User's life context (computed on the device from their calendar and past tasks):"]
    busy = ctx.get("busy_weekdays") or []
    pref = ctx.get("preferred_weekdays") or []
    if busy:
        lines.append(f"- Busy weekdays (avoid scheduling tasks): {_wd_names(busy)}")
    if pref:
        lines.append(f"- Weekdays the user usually completes tasks (prefer): {_wd_names(pref)}")
    rate = ctx.get("completion_rate")
    if rate is not None:
        lines.append(f"- Recent task completion rate: {round(rate * 100)}%")
        if rate < 0.5:
            lines.append("  The user often misses tasks — make each task smaller and lighter.")
    cap = ctx.get("weekly_capacity")
    if cap:
        lines.append(
            f"- The user completes about {cap:.1f} tasks per week — do not plan more than "
            f"{math.ceil(cap) + 1} tasks in any single week."
        )
    if ctx.get("busy_dates"):
        lines.append(f"- Crowded dates (avoid if possible): {', '.join(ctx['busy_dates'][:20])}")
    lines.append("Mention nothing about this context in task titles.")
    return lines


def place_on_good_day(
    d: date,
    *,
    busy_weekdays: List[int],
    preferred_weekdays: List[int],
    blocked: set,
    start: date,
    deadline: Optional[date],
) -> date:
    """날짜가 바쁜 요일·막힌 날이면 같은 주(월~일) 안의 좋은 날로 옮긴다.

    선호 요일 → 바쁘지 않은 요일 순으로, 원래 날짜에 가까운 날을 고른다. 시작일 이전·
    마감 이후로는 옮기지 않고, 마땅한 날이 없으면 그대로 둔다.
    """
    busy = set(busy_weekdays)
    if d.isoweekday() not in busy and d.isoformat() not in blocked:
        return d
    monday = d - timedelta(days=d.isoweekday() - 1)
    week = [monday + timedelta(days=i) for i in range(7)]
    ok = [
        x for x in week
        if x.isoweekday() not in busy
        and x.isoformat() not in blocked
        and x >= start
        and (deadline is None or x <= deadline)
    ]
    if not ok:
        return d
    pref = [x for x in ok if x.isoweekday() in set(preferred_weekdays)]
    pool = pref or ok
    return min(pool, key=lambda x: (abs((x - d).days), x))


def apply_context_placement(
    tasks: List[Dict[str, Any]],
    ctx: Optional[Dict[str, Any]],
    *,
    blocked_dates: List[str],
    start: date,
    deadline: Optional[date],
) -> List[Dict[str, Any]]:
    """모델이 바쁜 요일·막힌 날에 둔 태스크를 코드가 옮긴다(LLM 은 고르고 코드는 계산)."""
    if not ctx and not blocked_dates:
        return tasks
    busy = (ctx or {}).get("busy_weekdays") or []
    pref = (ctx or {}).get("preferred_weekdays") or []
    blocked = set(blocked_dates) | set((ctx or {}).get("busy_dates") or [])
    out = []
    for t in tasks:
        # 깨진 날짜는 _parse_date 가 None 으로 돌려준다 — 그 태스크만 옮기지 않는다.
        d = _parse_date(t.get("scheduled_date"))
        if d is not None:
            try:
                nd = place_on_good_day(
                    d, busy_weekdays=busy, preferred_weekdays=pref,
                    blocked=blocked, start=start, deadline=deadline,
                )
                t = {**t, "scheduled_date": nd.isoformat()}
            except (ValueError, OverflowError):
                pass
        out.append(t)
    out.sort(key=lambda x: (x["week_number"], x["scheduled_date"] or ""))
    return out


def _nearest_open_day(
    d: date, *, lo: date, hi: Optional[date], blocked: set
) -> Optional[date]:
    """막힌 날 d 에서 [lo, hi] 안의 가장 가까운 빈 날. 같은 거리면 뒤쪽(미루기)이 먼저."""
    for off in range(1, 367):
        for delta in (off, -off):
            try:
                cand = d + timedelta(days=delta)
            except OverflowError:
                continue
            if cand < lo or (hi is not None and cand > hi):
                continue
            if cand.isoformat() not in blocked:
                return cand
    return None


def validate_reschedule_dates(
    tasks: List[Dict[str, Any]],
    *,
    today: date,
    deadline: Optional[date],
    blocked_dates: List[str],
) -> List[Dict[str, Any]]:
    """모델이 다시 잡은 날짜를 코드가 검증한다(LLM 은 고르고 코드는 검증한다).

    - 형식이 깨졌으면 날짜를 비운다(미정) — 깨진 문자열이 앱 DB 로 가지 않게.
    - 오늘 이전은 오늘로, 마감 이후는 마감으로 당긴다. 마감이 이미 지났으면 마감 제한은
      보지 않는다(남은 일을 과거로 몰 수는 없다).
    - 막힌 날은 범위 안의 가장 가까운 빈 날로 옮기고, 빈 날이 없으면 비운다.
    """
    blocked = set(blocked_dates)
    hi = deadline if deadline is not None and deadline >= today else None
    out = []
    for t in tasks:
        d = _parse_date(t.get("scheduled_date"))
        if d is not None:
            if d < today:
                d = today
            if hi is not None and d > hi:
                d = hi
            if d.isoformat() in blocked:
                d = _nearest_open_day(d, lo=today, hi=hi, blocked=blocked)
        out.append({**t, "scheduled_date": d.isoformat() if d else None})
    out.sort(key=lambda x: (x["week_number"], x["scheduled_date"] or ""))
    return out


def context_note(ctx: Optional[Dict[str, Any]]) -> str:
    """맥락을 어떻게 반영했는지 한국어 한 문장(결정적)."""
    if not ctx:
        return ""
    parts = []
    if ctx.get("busy_weekdays"):
        parts.append(f"일정이 많은 {_wd_names(ctx['busy_weekdays'])}요일을 피하고")
    if ctx.get("preferred_weekdays"):
        parts.append(f"평소 잘 끝내는 {_wd_names(ctx['preferred_weekdays'])}요일에 배치했어요")
    rate = ctx.get("completion_rate")
    if rate is not None and rate < 0.5:
        parts.append("최근 완료율이 낮아 태스크를 작게 나눴어요")
    if not parts:
        return ""
    s = " ".join(parts)
    if not s.endswith("요"):
        s += " 배치했어요"
    return s + "."


def build_decompose_prompt(
    *,
    title: str,
    type: str,
    start: date,
    deadline: Optional[date],
    total_weeks: int,
    target_value: Optional[float],
    blocked_dates: List[str],
    template_key: Optional[str],
    frequency: Optional[str],
    context: Optional[Dict[str, Any]] = None,
) -> str:
    lines = [
        f"Goal title: {title}",
        f"Goal type: {type}  (habit=반복 습관, saving=저축, project=기한 프로젝트)",
        f"Start date: {start.isoformat()}",
        f"Deadline: {deadline.isoformat() if deadline else '(none)'}",
        f"Total weeks to plan: {total_weeks}",
    ]
    if target_value is not None:
        lines.append(f"Target value: {target_value}")
        if type == "saving":
            lines.append("For saving goals, split target_value roughly evenly per week and reflect it in titles.")
    if frequency:
        lines.append(f"Desired cadence: {frequency}")
    if template_key:
        lines.append(
            f"Template key: {template_key} — follow the standard curriculum for this if known."
        )
    if blocked_dates:
        lines.append(f"Blocked dates (do NOT schedule on these): {', '.join(blocked_dates)}")
    lines.extend(context_prompt_lines(context))
    lines.append(
        f"Plan spans about {total_weeks} weeks. Assign each task a week_number in "
        f"1..{total_weeks}, but produce DISTINCT, varied tasks (about 6-12 total) — "
        "never one identical task per week. Return JSON {\"tasks\": [...]}."
    )
    return "\n".join(lines)


def build_reschedule_prompt(
    *,
    title: str,
    type: str,
    mode: str,
    remaining_tasks: List[Dict[str, Any]],
    today: date,
    deadline: Optional[date],
    new_deadline: Optional[date],
    blocked_dates: List[str],
) -> str:
    mode_semantics = {
        "sprint": "남은 기간에 핵심 태스크 위주로 압축한다(벼락치기). 우선순위 낮은 항목은 합치거나 제거하고 강도를 앞당긴다.",
        "extend": f"마감일을 {new_deadline.isoformat() if new_deadline else '연장된 날짜'}로 미루고 태스크를 여유 있게 재배치한다.",
        "redistribute": "남은 태스크를 오늘부터 마감일까지 균등하게 재배분한다.",
    }
    task_lines = [
        f"  - W{t.get('week_number', '?')} {t.get('title', '')} (was {t.get('scheduled_date') or 'unscheduled'})"
        for t in remaining_tasks
    ]
    lines = [
        f"Goal title: {title}",
        f"Goal type: {type}",
        f"Reschedule mode: {mode} — {mode_semantics.get(mode, mode_semantics['redistribute'])}",
        f"Today: {today.isoformat()}",
        f"Current deadline: {deadline.isoformat() if deadline else '(none)'}",
    ]
    if new_deadline:
        lines.append(f"New deadline: {new_deadline.isoformat()}")
    if blocked_dates:
        lines.append(f"Blocked dates (avoid): {', '.join(blocked_dates)}")
    lines.append("Remaining (incomplete) tasks:")
    lines.extend(task_lines or ["  (none)"])
    lines.append('Return the rescheduled plan as JSON {"tasks": [...]} covering all remaining tasks.')
    return "\n".join(lines)


class CoachService:
    def __init__(self, api_key: Optional[str] = None):
        self.client = make_client(api_key)

    def _config(self) -> types.GenerateContentConfig:
        # 함수호출이 아니라 구조화 출력(response_schema)을 쓰므로 공용
        # function_calling_config 를 쓰지 않고 여기서 직접 구성한다.
        return types.GenerateContentConfig(
            system_instruction=COACH_SYSTEM,
            temperature=0,
            thinking_config=thinking_off(),
            response_mime_type="application/json",
            response_schema=TASKS_RESPONSE_SCHEMA,
        )

    async def _generate_tasks(
        self,
        prompt: str,
        total_weeks: Optional[int] = None,
        *,
        feature: str = "coach_decompose",
    ) -> List[Dict[str, Any]]:
        response = await call_llm(
            feature=feature, contents=prompt, config=self._config(), client=self.client
        )
        data = json.loads(response.text or "{}")
        tasks = data.get("tasks", []) if isinstance(data, dict) else []
        # week_number 클램프 + 정수 보정
        cleaned: List[Dict[str, Any]] = []
        for t in tasks:
            if not isinstance(t, dict) or not t.get("title"):
                continue
            try:
                wn = int(t.get("week_number", 1) or 1)
            except (TypeError, ValueError):
                wn = 1
            if total_weeks:
                wn = max(1, min(wn, total_weeks))
            # 날짜는 YYYY-MM-DD 로 맞추고, 깨졌으면 비운다(미정) — 앱 DB 에 깨진 값이 가지 않게.
            d = _parse_date(t.get("scheduled_date"))
            cleaned.append(
                {
                    "week_number": wn,
                    "title": str(t["title"]).strip(),
                    "scheduled_date": d.isoformat() if d else None,
                    "is_done": False,
                }
            )
        cleaned.sort(key=lambda x: (x["week_number"], x["scheduled_date"] or ""))
        return cleaned

    async def decompose(
        self,
        *,
        title: str,
        type: str = "project",
        deadline: Optional[str] = None,
        target_value: Optional[float] = None,
        start_date: Optional[str] = None,
        blocked_dates: Optional[List[str]] = None,
        template_key: Optional[str] = None,
        frequency: Optional[str] = None,
        context: Optional[Dict[str, Any]] = None,
    ) -> Dict[str, Any]:
        # 앱이 기기의 오늘을 보낸다. 없으면(구버전 앱) 서버 UTC 가 아니라 한국 날짜.
        start = _parse_date(start_date) or kst_today()
        dl = _parse_date(deadline)
        total_weeks = compute_total_weeks(start, dl)
        prompt = build_decompose_prompt(
            title=title,
            type=type,
            start=start,
            deadline=dl,
            total_weeks=total_weeks,
            target_value=target_value,
            blocked_dates=blocked_dates or [],
            template_key=template_key,
            frequency=frequency,
            context=context,
        )
        tasks = await self._generate_tasks(prompt, total_weeks=total_weeks)
        tasks = apply_context_placement(
            tasks, context, blocked_dates=blocked_dates or [], start=start, deadline=dl
        )
        return {"total_weeks": total_weeks, "tasks": tasks, "context_note": context_note(context)}

    async def reschedule(
        self,
        *,
        title: str,
        type: str = "project",
        mode: str = "redistribute",
        remaining_tasks: Optional[List[Dict[str, Any]]] = None,
        deadline: Optional[str] = None,
        new_deadline: Optional[str] = None,
        blocked_dates: Optional[List[str]] = None,
        today: Optional[str] = None,
    ) -> Dict[str, Any]:
        today_d = _parse_date(today) or kst_today()
        mode = mode if mode in ("sprint", "extend", "redistribute") else "redistribute"
        dl = _parse_date(deadline)
        new_dl = _parse_date(new_deadline)
        prompt = build_reschedule_prompt(
            title=title,
            type=type,
            mode=mode,
            remaining_tasks=remaining_tasks or [],
            today=today_d,
            deadline=dl,
            new_deadline=new_dl,
            blocked_dates=blocked_dates or [],
        )
        tasks = await self._generate_tasks(prompt, feature="coach_reschedule")
        # 모델 날짜를 그대로 넘기지 않는다 — 과거·마감 뒤·막힌 날·깨진 형식을 걸러 낸다.
        tasks = validate_reschedule_dates(
            tasks, today=today_d, deadline=new_dl or dl, blocked_dates=blocked_dates or []
        )
        return {
            "mode": mode,
            "tasks": tasks,
            "new_deadline": new_dl.isoformat() if new_dl else None,
        }

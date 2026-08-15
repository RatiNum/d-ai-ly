"""
coach_service.py — COACH 실행 로직(LLM 의존 생성).

create_goal / reschedule_goal 은 functions.py 에서 자연어 *hint* 만 추출한다.
앱이 그 hint 로 DB 레코드를 해소한 뒤, 아래 두 LLM 생성 작업을 백엔드에 요청한다:
  1) decompose  — 목표를 주차별 태스크로 자동 분해 (FR-GOAL-02)
  2) reschedule — 남은 태스크를 상황(3케이스)에 맞춰 재배분 (FR-GOAL-04)

complete_task / check_progress 는 앱 로컬 SQLite 연산이라 백엔드를 거치지 않는다.

구조화 출력(JSON)을 위해 function calling 이 아니라 response_schema 를 쓴다.
모델/설정은 llm_service 와 동일: gemini_retry.PRIMARY_MODEL, temperature 0, thinking off.
"""
import json
from datetime import date, datetime, timedelta
from typing import Any, Dict, List, Optional

from google.genai import types

from services.gemini_retry import generate_with_retry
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


def _parse_date(s: Optional[str]) -> Optional[date]:
    if not s:
        return None
    return datetime.strptime(s, "%Y-%m-%d").date()


def compute_total_weeks(start: date, deadline: Optional[date]) -> int:
    """시작일~마감일을 주 단위로 환산(최소 1주). 마감 없으면 기본값."""
    if deadline is None:
        return DEFAULT_WEEKS
    days = (deadline - start).days
    if days <= 0:
        return 1
    return max(1, (days + 6) // 7)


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
        response = await generate_with_retry(
            self.client, contents=prompt, config=self._config(), feature=feature
        )
        data = json.loads(response.text or "{}")
        tasks = data.get("tasks", []) if isinstance(data, dict) else []
        # week_number 클램프 + 정수 보정
        cleaned: List[Dict[str, Any]] = []
        for t in tasks:
            if not isinstance(t, dict) or not t.get("title"):
                continue
            wn = int(t.get("week_number", 1) or 1)
            if total_weeks:
                wn = max(1, min(wn, total_weeks))
            cleaned.append(
                {
                    "week_number": wn,
                    "title": str(t["title"]).strip(),
                    "scheduled_date": t.get("scheduled_date") or None,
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
    ) -> Dict[str, Any]:
        start = _parse_date(start_date) or date.today()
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
        )
        tasks = await self._generate_tasks(prompt, total_weeks=total_weeks)
        return {"total_weeks": total_weeks, "tasks": tasks}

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
        today_d = _parse_date(today) or date.today()
        prompt = build_reschedule_prompt(
            title=title,
            type=type,
            mode=mode if mode in ("sprint", "extend", "redistribute") else "redistribute",
            remaining_tasks=remaining_tasks or [],
            today=today_d,
            deadline=_parse_date(deadline),
            new_deadline=_parse_date(new_deadline),
            blocked_dates=blocked_dates or [],
        )
        tasks = await self._generate_tasks(prompt, feature="coach_reschedule")
        return {"mode": mode, "tasks": tasks, "new_deadline": new_deadline}

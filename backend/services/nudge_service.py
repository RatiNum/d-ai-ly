"""
nudge_service.py — 이탈 감지 + 맞춤 넛지 문구 생성(COACH).

- 이탈 감지(detect_deviations)는 순수 로직(LLM 불필요): 활성 목표의 무활동 일수를
  빈도별 임계치와 비교. 워커/앱이 로컬 SQLite 로 last_activity 를 계산해 넘긴다.
- 넛지 문구 생성(NudgeService.generate)은 LLM 으로 짧은 한국어 격려 문구를 만든다.
  (목표당 하루 1회 발송 — already_nudged_today 로 중복 차단.)

이탈 기준(무활동 일수): 매일=2일 / 주3회=4일 / 주1회=7일.
"""
import os
from typing import Any, Dict, List, Optional

from dotenv import load_dotenv
from google import genai
from google.genai import types

from services.gemini_retry import generate_with_retry

load_dotenv()

MODEL_ID = os.getenv("GEMINI_MODEL", "gemini-3.5-flash-lite")
# 넛지는 매번 똑같으면 안 되므로 약간의 다양성을 준다(함수호출의 temperature 0 과 별개).
NUDGE_TEMPERATURE = float(os.getenv("NUDGE_TEMPERATURE", "0.8"))

# 빈도(cadence) → 이탈 판정 무활동 일수 임계치
DEVIATION_THRESHOLDS = {
    "daily": 2,
    "3x_week": 4,
    "1x_week": 7,
}
DEFAULT_THRESHOLD = 3  # 빈도 미상 목표의 기본 임계치


def deviation_threshold(frequency: Optional[str]) -> int:
    return DEVIATION_THRESHOLDS.get(frequency or "", DEFAULT_THRESHOLD)


def is_deviating(frequency: Optional[str], days_inactive: int) -> bool:
    return days_inactive >= deviation_threshold(frequency)


def detect_deviations(
    goals: List[Dict[str, Any]], already_nudged_today: Optional[List[int]] = None
) -> List[Dict[str, Any]]:
    """이탈한(넛지 대상) 목표만 골라낸다. 오늘 이미 넛지한 목표는 제외."""
    skip = set(already_nudged_today or [])
    result: List[Dict[str, Any]] = []
    for g in goals:
        gid = g.get("goal_id")
        if gid in skip:
            continue
        days_inactive = int(g.get("days_inactive", 0) or 0)
        threshold = deviation_threshold(g.get("frequency"))
        if days_inactive >= threshold:
            result.append(
                {
                    "goal_id": gid,
                    "title": g.get("title"),
                    "days_inactive": days_inactive,
                    "threshold": threshold,
                }
            )
    return result


NUDGE_SYSTEM = """You are the COACH of D-AI-LY, a supportive daily-goal coach.
Write exactly ONE short nudge message in Korean (1-2 sentences) that gently
re-engages the user with a goal they have been neglecting.
Tone: warm, specific, encouraging — never guilt-tripping or preachy.
Reference the goal concretely. Do not use markdown. Output only the message text."""


def build_nudge_prompt(
    *,
    title: str,
    type: str,
    days_inactive: int,
    frequency: Optional[str],
    progress: Optional[float],
    deadline: Optional[str],
    tone: Optional[str],
) -> str:
    lines = [
        f"Goal title: {title}",
        f"Goal type: {type}",
        f"Days inactive: {days_inactive}",
    ]
    if frequency:
        lines.append(f"Intended cadence: {frequency}")
    if progress is not None:
        lines.append(f"Progress: {round(progress)}%")
    if deadline:
        lines.append(f"Deadline: {deadline} (mention urgency only if it is close)")
    if tone:
        lines.append(f"Preferred tone hint: {tone}")
    lines.append("Write the nudge now (Korean, 1-2 sentences).")
    return "\n".join(lines)


class NudgeService:
    def __init__(self, api_key: Optional[str] = None):
        self.client = genai.Client(api_key=api_key or os.getenv("GEMINI_API_KEY"))

    async def generate(
        self,
        *,
        title: str,
        type: str = "project",
        days_inactive: int = 0,
        frequency: Optional[str] = None,
        progress: Optional[float] = None,
        deadline: Optional[str] = None,
        tone: Optional[str] = "warm",
    ) -> Dict[str, Any]:
        prompt = build_nudge_prompt(
            title=title,
            type=type,
            days_inactive=days_inactive,
            frequency=frequency,
            progress=progress,
            deadline=deadline,
            tone=tone,
        )
        response = await generate_with_retry(
            self.client,
            contents=prompt,
            config=types.GenerateContentConfig(
                system_instruction=NUDGE_SYSTEM,
                temperature=NUDGE_TEMPERATURE,
                thinking_config=types.ThinkingConfig(thinking_budget=0),
            ),
        )
        message = (response.text or "").strip()
        return {"message": message}

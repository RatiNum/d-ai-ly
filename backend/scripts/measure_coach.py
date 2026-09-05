"""
measure_coach.py — COACH/넛지 라이브 측정 (실제 Gemini 호출).

지연·토큰·비용·산출물 품질을 눈으로 확인하기 위한 스크립트. 모델은 운영과 같이
config/model_routing.json 의 기능별 체인을 따르고(GEMINI_MODEL 로 오버라이드 가능),
thinking 은 llm_call.normalize_thinking 이 세대별로 정규화한다. 단가도 config 에서 읽는다.

실행 (GEMINI_API_KEY 필요):
    cd C:\\D-AI-LY\\backend
    venv\\Scripts\\activate
    python scripts\\measure_coach.py
또는 .env 에 GEMINI_API_KEY 를 넣고 실행.
"""
import asyncio
import os
import sys
import tempfile
import time

# Windows 콘솔(cp949)에서 한글·이모지 출력이 깨지지 않도록 UTF-8 강제
try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

# backend 디렉터리를 import 경로에 추가
sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

from dotenv import load_dotenv

load_dotenv()

if not os.getenv("GEMINI_API_KEY"):
    print("❌ GEMINI_API_KEY 가 설정되지 않았습니다.")
    print("   backend/.env 에 GEMINI_API_KEY=... 를 넣거나 환경변수로 export 후 다시 실행하세요.")
    sys.exit(1)

from google import genai  # noqa: E402
from google.genai import types  # noqa: E402

from services import coach_service, model_routing, nudge_service  # noqa: E402
from services.llm_call import call_llm  # noqa: E402

# 측정 실행이 운영 계량 원장(./usage.db)을 더럽히지 않게 임시 경로로 격리한다.
os.environ.setdefault(
    "USAGE_DB_PATH", os.path.join(tempfile.gettempdir(), "daily-measure-usage.db")
)

client = genai.Client()


def _cost(um, model: str) -> float:
    # 단가의 단일 진실은 config/model_routing.json — 여기 복제하면 config 를
    # 고쳤을 때 이 리포트만 옛 값을 계속 인쇄한다.
    pin = getattr(um, "prompt_token_count", 0) or 0
    pout = getattr(um, "candidates_token_count", 0) or 0
    return model_routing.estimate_cost(model, pin, pout) or 0.0


async def _run(label: str, prompt: str, config, *, feature: str) -> dict:
    t0 = time.perf_counter()
    # 직접 generate_content 를 부르면 세대별 thinking 정규화를 못 받아
    # 3.5+ 모델에서 400 이 난다 — 운영과 동일하게 단일 관문을 쓴다.
    # feature 는 실제 기능 키를 넘긴다 — 기능별 체인을 가르는 순간에도
    # 측정이 운영과 같은 모델을 타야 이 스크립트의 존재 이유가 성립한다.
    resp = await call_llm(feature=feature, contents=prompt, config=config, client=client)
    ms = (time.perf_counter() - t0) * 1000
    um = resp.usage_metadata
    model = model_routing.chain_for(feature)[0]
    cost = _cost(um, model)
    print(f"\n=== {label} ===")
    print(f"latency: {ms:7.1f} ms | in {um.prompt_token_count} / out {um.candidates_token_count} tok"
          f" | ${cost:.6f}/call")
    print((resp.text or "").strip())
    return {"label": label, "ms": ms, "cost": cost}


async def main():
    coach_cfg = coach_service.CoachService()._config()
    runs = []

    # 1) 목표 분해 (project)
    p1 = coach_service.build_decompose_prompt(
        title="정보처리기사 3개월 안에 합격",
        type="project",
        start=coach_service.date(2026, 6, 6),
        deadline=coach_service.date(2026, 9, 6),
        total_weeks=13,
        target_value=None,
        blocked_dates=["2026-07-25", "2026-07-26"],
        template_key="info_processing_engineer",
        frequency="3x_week",
    )
    runs.append(await _run("decompose · project", p1, coach_cfg, feature="coach_decompose"))

    # 2) 목표 분해 (saving)
    p2 = coach_service.build_decompose_prompt(
        title="6개월에 300만원 모으기",
        type="saving",
        start=coach_service.date(2026, 6, 6),
        deadline=coach_service.date(2026, 12, 6),
        total_weeks=26,
        target_value=3_000_000,
        blocked_dates=[],
        template_key=None,
        frequency=None,
    )
    runs.append(await _run("decompose · saving", p2, coach_cfg, feature="coach_decompose"))

    # 3) 재조정 (sprint)
    p3 = coach_service.build_reschedule_prompt(
        title="러닝 100km 달성",
        type="project",
        mode="sprint",
        remaining_tasks=[
            {"week_number": 3, "title": "15km 장거리", "scheduled_date": "2026-06-20"},
            {"week_number": 4, "title": "20km 장거리", "scheduled_date": "2026-06-27"},
        ],
        today=coach_service.date(2026, 6, 22),
        deadline=coach_service.date(2026, 6, 30),
        new_deadline=None,
        blocked_dates=[],
    )
    runs.append(await _run("reschedule · sprint", p3, coach_cfg, feature="coach_reschedule"))

    # 4) 넛지 문구 생성
    nudge_cfg = types.GenerateContentConfig(
        system_instruction=nudge_service.NUDGE_SYSTEM,
        temperature=nudge_service.NUDGE_TEMPERATURE,
        thinking_config=types.ThinkingConfig(thinking_budget=0),
    )
    p4 = nudge_service.build_nudge_prompt(
        title="매일 아침 영어 단어 30개",
        type="habit",
        days_inactive=3,
        frequency="daily",
        progress=40.0,
        deadline=None,
        tone="warm",
    )
    runs.append(await _run("nudge · habit", p4, nudge_cfg, feature="nudge_generate"))

    # 요약
    avg = sum(r["ms"] for r in runs) / len(runs)
    print("\n──────── 요약 ────────")
    print(f"호출 {len(runs)}건, 평균 지연 {avg:.1f} ms")
    for r in runs:
        print(f"  {r['label']:24s} {r['ms']:7.1f} ms  ${r['cost']:.6f}")


if __name__ == "__main__":
    asyncio.run(main())

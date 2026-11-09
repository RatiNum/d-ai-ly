"""
eval_100.py — 함수 선택 정확도 실측(기초 제안서 100케이스 + 2학기 사진·일기 30케이스).

원 20케이스(v8 방식) + 신규 80케이스(BASIC 30·COACH 30·경계 20) = scripts/eval_cases_100.json.
2학기 확장 30케이스(일기 15·사진 15) = scripts/eval_cases_ext30.json. 제안서 목표는 130케이스
95% 이상 유지다. 같은 파일 끝에 고치기·지우기 15케이스(group "edit": edit_record·delete_record,
만들기와의 경계, 대상 없는 지우기)를 붙였다 — 기본 실행은 145케이스다.
케이스: {"text","required":[],"allow":[], "mode"?, "count"?, "args"?}
  · mode 없음 → /parse coach 모드(입력바)
  · mode "diary" → /parse diary 모드(하루 한 줄 일기, 되묻기 없음)
  · mode "photo" → /ocr/parse_schedule(포스터·공지 OCR 텍스트 → 일정 여러 건).
    "count" 는 add_calendar 호출 수 — 사진 한 장의 일정 개수까지 맞아야 통과다.
  · "alternatives" 는 [{"required", "allow"}, ...] — 본 정답이 틀려도 이 중 하나를
    만족하면 통과(예: 대상 없는 재조정 요청은 되묻기도 정답, #69).
  · "args" 는 {함수: {인자: 값}} — 그 함수 호출 중 하나가 이 인자 값을 가져야 한다
    (예: 까먹지 않게 → add_calendar 의 alarm_yn=1).
채점: 통과 = (required ⊆ 호출됨) AND (호출됨 ⊆ required ∪ allow) [AND 일정 수 = count]
      [AND args 조건]
되묻기(request_clarification)만 호출한 경우는 '되묻기 포함' 지표에 반영.

실행 (GEMINI_API_KEY 필요):
    cd C:\\D-AI-LY\\backend
    python scripts\\eval_100.py              # 145케이스 전부
    python scripts\\eval_100.py --only 130   # 이전 130케이스(고치기·지우기 제외)
    python scripts\\eval_100.py --only 100   # 기존 100케이스만(이전 수치와 비교)
    python scripts\\eval_100.py --only ext   # 사진·일기 30케이스만
    python scripts\\eval_100.py --only edit  # 고치기·지우기 15케이스만
    (무료/저쿼터 키는 EVAL_DELAY_MS=4000 으로 호출 간격을 벌린다 — 15 RPM 대응)
"""
import asyncio
import json
import os
import sys
import time
from collections import defaultdict

try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

sys.path.insert(0, os.path.dirname(os.path.dirname(os.path.abspath(__file__))))

import tempfile  # noqa: E402

# 평가 실행이 운영 계량 원장(./usage.db)을 더럽히지 않게 임시 경로로 격리한다.
os.environ.setdefault(
    "USAGE_DB_PATH", os.path.join(tempfile.gettempdir(), "daily-eval-usage.db")
)

from dotenv import load_dotenv

load_dotenv()
if not os.getenv("GEMINI_API_KEY"):
    print("❌ GEMINI_API_KEY 필요")
    sys.exit(1)

from services.llm_service import LLMService  # noqa: E402
from services.ocr_service import OcrService  # noqa: E402

HERE = os.path.dirname(os.path.abspath(__file__))


def load_cases(only: str | None = None) -> list[dict]:
    base = json.load(open(os.path.join(HERE, "eval_cases_100.json"), encoding="utf-8"))
    ext_all = json.load(open(os.path.join(HERE, "eval_cases_ext30.json"), encoding="utf-8"))
    # 고치기·지우기 케이스(group "edit")는 확장 파일 끝에 붙어 있다. 이전 130케이스 수치와
    # 비교할 때는 --only 130 으로 뺀다.
    edit = [c for c in ext_all if c.get("group") == "edit"]
    ext = [c for c in ext_all if c.get("group") != "edit"]
    if only == "100":
        return base
    if only == "ext":
        return ext
    if only == "edit":
        return edit
    if only == "130":
        return base + ext
    return base + ext + edit


def score(case: dict, calls: list[dict]) -> bool:
    if _score_one(case, calls):
        return True
    return any(
        _score_one({**case, **alt, "args": alt.get("args")}, calls)
        for alt in case.get("alternatives") or []
    )


def _score_one(case: dict, calls: list[dict]) -> bool:
    called = {f["name"] for f in calls}
    required, allow = set(case["required"]), set(case["allow"])
    ok = required <= called and called <= (required | allow)
    if ok and "count" in case:
        ok = sum(1 for f in calls if f["name"] == "add_calendar") == case["count"]
    for fn, want in (case.get("args") or {}).items():
        if not ok:
            break
        ok = any(
            f["name"] == fn
            and all(_same(f.get("arguments", {}).get(k), v) for k, v in want.items())
            for f in calls
        )
    return ok


def _same(got, want) -> bool:
    """1 과 '1', 1.0 을 같게 본다(모델이 정수를 문자열·실수로 줄 때가 있다)."""
    if got is None:
        return False
    try:
        return float(got) == float(want)
    except (TypeError, ValueError):
        return str(got) == str(want)


# 사진 케이스의 기준일 — 연도 없는 날짜(10/20)와 요일 표기를 같은 날로 맞춘다.
PHOTO_TODAY = os.getenv("EVAL_TODAY", "2026-10-01")


async def run_case(llm, ocr, case: dict) -> dict:
    mode = case.get("mode", "coach")
    if mode == "photo":
        return await ocr.parse_schedule(case["text"], PHOTO_TODAY)
    return await llm.call_function(text=case["text"], context_tab="home", mode=mode)


async def main():
    only = None
    if "--only" in sys.argv:
        only = sys.argv[sys.argv.index("--only") + 1]
    cases = load_cases(only)
    llm = LLMService()
    ocr = OcrService()
    # 신형 모델 무료/저쿼터 티어(15 RPM 등) 대응: EVAL_DELAY_MS 로 케이스 간 간격 조절.
    delay = float(os.getenv("EVAL_DELAY_MS", "0")) / 1000
    passed = clarified_ok = 0
    lat = []
    per_fn = defaultdict(lambda: [0, 0])  # required 대표 함수별 [pass, total]
    fails = []
    print(f"{'#':>3}  {'결과':4}  {'ms':>6}  입력 → 호출")
    for i, c in enumerate(cases, 1):
        if delay and i > 1:
            await asyncio.sleep(delay)
        text = c["text"]
        required = set(c["required"])
        t0 = time.perf_counter()
        try:
            r = await run_case(llm, ocr, c)
        except Exception as e:  # noqa: BLE001
            print(f"{i:>3}  ERR   {'-':>6}  {text} → {type(e).__name__}")
            fails.append((text, required, {"ERR"}))
            continue
        ms = (time.perf_counter() - t0) * 1000
        lat.append(ms)
        called = {f["name"] for f in r["functions_called"]}
        ok = score(c, r["functions_called"])
        clarify = called == {"request_clarification"}
        mode = c.get("mode", "coach")
        key = f"[{mode}] " + (sorted(required)[0] if required else "(호출 없음)") if mode != "coach" else sorted(required)[0]
        per_fn[key][1] += 1
        if ok:
            passed += 1
            clarified_ok += 1
            per_fn[key][0] += 1
        elif clarify:
            clarified_ok += 1
        else:
            fails.append((text, required, called))
        mark = "PASS" if ok else ("CLAR" if clarify else "FAIL")
        shown = text.replace("\n", " / ")
        n_cal = sum(1 for f in r["functions_called"] if f["name"] == "add_calendar")
        extra = f" (일정 {n_cal}/{c['count']})" if "count" in c else ""
        print(f"{i:>3}  {mark:4}  {ms:>6.0f}  {shown} → {sorted(called) or '∅'}{extra}")

    n = len(cases)
    lat.sort()
    p95 = lat[int(len(lat) * 0.95) - 1] if lat else 0
    print("\n──── 요약 ────")
    print(f"함수 선택 정확도: {passed}/{n} = {passed / n * 100:.1f}%")
    print(f"되묻기 포함:      {clarified_ok}/{n} = {clarified_ok / n * 100:.1f}%")
    if lat:
        print(f"지연: avg {sum(lat) / len(lat):.0f}ms · p50 {lat[len(lat)//2]:.0f}ms · p95 {p95:.0f}ms")
    print("\n── 함수별(대표 required 기준) ──")
    for k in sorted(per_fn):
        p, t = per_fn[k]
        print(f"  {k:22s} {p}/{t}")
    if fails:
        print("\n── 실패 ──")
        for text, req, got in fails:
            print(f"  {text.replace(chr(10), ' / ')}\n    기대 {sorted(req)} → 호출 {sorted(got)}")


if __name__ == "__main__":
    asyncio.run(main())

"""
eval_functions.py — 함수 선택 정확도 실측(v8 방식 재현, 정식 백엔드 스키마 기준).

**eval_100.py 로 대체됨** — 아래 20케이스는 eval_100.py(100케이스)의 진부분집합이다.
새 측정은 eval_100.py 를 쓸 것. 이 파일은 보고서가 인용하는 1학기 20케이스 수치의
비교 기준·재현 경로로 남겨 둔다(삭제 금지).

20케이스 × coach 모드. 채점은 v8과 동일한 'allow' 개념:
  통과 = (required ⊆ 호출됨) AND (호출됨 ⊆ required ∪ allow)
되묻기(request_clarification)는 별도 표기해 "되묻기 포함 정확도"도 산출한다.

실행 (GEMINI_API_KEY 필요):
    cd C:\\D-AI-LY\\backend
    venv\\Scripts\\python.exe scripts\\eval_functions.py
"""
import asyncio
import os
import sys
import time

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

# (입력, required, allow) — allow 는 불러도 감점하지 않는 추가 함수
CASES = [
    ("내일 오후 3시 팀 미팅 잡아줘", {"add_calendar"}, set()),
    ("8월 15일에 치과 예약 있어", {"add_calendar"}, set()),
    ("다음 주 금요일 저녁 7시 동창회", {"add_calendar"}, set()),
    ("매일 아침 7시에 깨워줘", {"set_alarm"}, set()),
    ("평일 8시 반 알람 맞춰줘", {"set_alarm"}, set()),
    ("스타벅스에서 커피 4500원 썼어", {"add_expense"}, set()),
    ("점심으로 만원 지출했어", {"add_expense"}, set()),
    ("편의점에서 3200원 결제", {"add_expense"}, set()),
    ("월급 300만원 들어왔어", {"add_income"}, set()),
    ("매월 25일에 월급 300만원 입금돼", {"add_income"}, set()),
    ("용돈 5만원 받았어", {"add_income"}, set()),
    ("3개월 안에 정보처리기사 따고 싶어", {"create_goal"}, set()),
    ("6개월에 300만원 모으는 게 목표야", {"create_goal"}, set()),
    ("매일 30분 독서하는 습관 만들래", {"create_goal"}, set()),
    ("오늘 러닝 끝냈어", {"complete_task"}, set()),
    ("3주차 과제 완료했어", {"complete_task"}, set()),
    ("정처기 목표 일정 다시 짜줘", {"reschedule_goal"}, set()),
    ("저축 목표 얼마나 진행됐어?", {"check_progress"}, set()),
    # 복합: 일정 + 알람 동시 요청(알람은 allow)
    ("내일 9시 회의 잡고 알람도 맞춰줘", {"add_calendar"}, {"set_alarm"}),
    # 정보 부족 → 되묻기가 정답
    ("회의 등록해줘", {"request_clarification"}, set()),
]


async def main():
    llm = LLMService()
    passed = 0
    clarified_ok = 0  # 되묻기로 처리된 케이스(정보부족 케이스 정답 포함)
    lat = []
    print(f"{'#':>2}  {'결과':4}  {'ms':>6}  입력 → 호출")
    for i, (text, required, allow) in enumerate(CASES, 1):
        t0 = time.perf_counter()
        try:
            r = await llm.call_function(text=text, context_tab="home", mode="coach")
        except Exception as e:  # noqa: BLE001
            print(f"{i:>2}  ERR   {'-':>6}  {text} → {type(e).__name__}")
            continue
        ms = (time.perf_counter() - t0) * 1000
        lat.append(ms)
        called = {f["name"] for f in r["functions_called"]}
        ok = required <= called and called <= (required | allow)
        # 되묻기 포함 채점: 모델이 추측 대신 되물은 것도 실패로 치지 않음(v8 개념)
        clarify = called == {"request_clarification"}
        if ok:
            passed += 1
            clarified_ok += 1
        elif clarify:
            clarified_ok += 1
        mark = "PASS" if ok else ("CLAR" if clarify else "FAIL")
        print(f"{i:>2}  {mark:4}  {ms:>6.0f}  {text} → {sorted(called) or '∅'}")

    n = len(CASES)
    lat.sort()
    p95 = lat[int(len(lat) * 0.95) - 1] if lat else 0
    print("\n──── 요약 ────")
    print(f"함수 선택 정확도: {passed}/{n} = {passed/n*100:.1f}%")
    print(f"되묻기 포함:      {clarified_ok}/{n} = {clarified_ok/n*100:.1f}%")
    if lat:
        print(f"지연: avg {sum(lat)/len(lat):.0f}ms · p95 {p95:.0f}ms")


if __name__ == "__main__":
    asyncio.run(main())

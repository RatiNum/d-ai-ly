"""
deploy_check.py — 배포본이 6~10주차 코드인지, 새 동작이 실제로 도는지 확인한다(범위 B).

    BASE_URL=https://<배포 주소> BACKEND_API_KEY=<값> python scripts/deploy_check.py
    # Railway 에서 수동 Redeploy 한 뒤:
    BASE_URL=... BACKEND_API_KEY=... python scripts/deploy_check.py --after-redeploy

확인하는 것(1단계):
  1. /health
  2. /parse 새 동작 네 문장 — 상대 시각 알람(기기 시각 now), 반복 일정(repeat),
     날짜 있는 알람(set_alarm.date), 일기 기분 보정(diary 모드, 10-06 backfill_diary_mood).
     모델 응답이라 날짜·시각 값은 앱 보정 전이다 — 함수·칸이 나오는지만 본다.
  3. /insights/report — free 플랜 일 3회 뒤 4회째 402
  4. /insights/sync — 저장 1건(재배포 확인용으로 남겨 둔다)
  5. 설치 ID 없는 동기화 거부
2단계(--after-redeploy): 1단계에서 남긴 동기화 1건이 재배포를 살아남았는지 DELETE 의
  deleted 수로 보고 지운다. 0 이면 insights.db 가 볼륨이 아니라 컨테이너 디스크에 있다.

비용: /parse 4회 + /insights/report 3회 ≈ $0.004. 설치 ID 는 날짜로 고정해 같은 날 다시
돌리면 회고 상한이 이미 찬 상태로 시작한다 — 그때는 --install-suffix 로 바꾼다. 1단계와
2단계 사이에 자정이 지나면 2단계에 1단계가 찍은 설치 ID 를 --install-id 로 넘긴다.
값(키)은 출력하지 않는다.
"""
import argparse
import os
import sys
from datetime import datetime, timedelta
from zoneinfo import ZoneInfo

import httpx

try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

BASE = os.getenv("BASE_URL", "https://d-ai-ly-production-826a.up.railway.app").rstrip("/")
API_KEY = os.getenv("BACKEND_API_KEY") or os.getenv("API_KEY", "")

failures: list[str] = []


def ok(msg: str) -> None:
    print(f"✅ {msg}")


def bad(msg: str) -> None:
    print(f"❌ {msg}")
    failures.append(msg)


def headers(install: str | None) -> dict:
    h = {"content-type": "application/json"}
    if API_KEY:
        h["x-api-key"] = API_KEY
    if install:
        h["x-install-id"] = install
    return h


def post(client, path, body, install):
    r = client.post(path, json=body, headers=headers(install))
    try:
        return r.status_code, r.json()
    except ValueError:
        return r.status_code, {}


def check_parse(client, install: str) -> None:
    kst = datetime.now(ZoneInfo("Asia/Seoul"))
    now = kst.strftime("%H:%M")
    today = kst.date().isoformat()
    expect_alarm = (kst + timedelta(minutes=30)).strftime("%H:%M")

    def calls(text, mode="coach"):
        status, body = post(
            client,
            "/parse",
            {"text": text, "today": today, "now": now, "mode": mode},
            install,
        )
        if status != 200 or not body.get("success"):
            bad(f"/parse '{text}' → {status} {body.get('error_code') or ''}")
            return None
        return body.get("functions_called") or []

    c = calls("30분 뒤에 알람 좀 부탁해.")
    if c is not None:
        alarm = next((f for f in c if f["name"] == "set_alarm"), None)
        if not alarm:
            bad(f"상대 시각 알람: set_alarm 없음 {[f['name'] for f in c]}")
        elif alarm["arguments"].get("time") != expect_alarm:
            # 1분 경계·모델 반올림이 있을 수 있어 실패가 아니라 경고로 둔다.
            print(f"⚠️  상대 시각 알람: time {alarm['arguments'].get('time')} (기대 {expect_alarm})")
        else:
            ok(f"상대 시각 알람: now={now} → {expect_alarm}")

    c = calls("매주 월요일 아침 9시 팀 회의 캘린더에 넣어줘.")
    if c is not None:
        cal = next((f for f in c if f["name"] == "add_calendar"), None)
        if not cal:
            bad(f"반복 일정: add_calendar 없음 {[f['name'] for f in c]} — 404·옛 프롬프트 의심")
        elif cal["arguments"].get("repeat") != "weekly":
            bad(f"반복 일정: repeat={cal['arguments'].get('repeat')} — functions.py 의 repeat 칸이 없는 옛 배포?")
        else:
            ok("반복 일정: add_calendar repeat=weekly")

    c = calls("10월 20일 오후 2시 면접 넣고 하루 전 저녁 8시에 알림")
    if c is not None:
        names = [f["name"] for f in c]
        alarm = next((f for f in c if f["name"] == "set_alarm"), None)
        if "add_calendar" not in names or not alarm:
            bad(f"날짜 있는 알람: 호출 {names} (일정 + 알람 기대)")
        elif not alarm["arguments"].get("date"):
            bad("날짜 있는 알람: set_alarm 에 date 없음 — set_alarm.date 칸이 없는 옛 배포?")
        else:
            ok(f"날짜 있는 알람: set_alarm date={alarm['arguments']['date']} time={alarm['arguments'].get('time')}")

    c = calls("오늘 카페에서 라떼 5500원, 기분 최고", mode="diary")
    if c is not None:
        names = [f["name"] for f in c]
        if "record_mood" not in names:
            bad(f"일기 기분: record_mood 없음 {names} — backfill_diary_mood 가 없는 옛 배포?")
        else:
            ok(f"일기 기분: {names}")


STATS = {
    "week_start": "2026-09-28",
    "week_end": "2026-10-04",
    "expense_total": 36500,
    "expense_prev": 30000,
    "tasks_planned": 4,
    "tasks_done": 1,
}


def check_report(client, install: str) -> None:
    codes = []
    for _ in range(4):
        status, body = post(client, "/insights/report", STATS, install)
        codes.append(status)
        if status == 200 and not body.get("success"):
            codes[-1] = "200/fail"
    if codes == [200, 200, 200, 402]:
        ok("회고 리포트: free 일 3회 뒤 402")
    elif codes[0] == 404:
        bad("회고 리포트 404 — 새 라우트가 배포되지 않았다")
    elif codes[0] == 402:
        bad("회고 리포트 첫 호출 402 — feature_gates.json 이 옛것(free 잠김)이거나 같은 날 이미 3회 썼다(--install-suffix)")
    else:
        bad(f"회고 리포트 응답 {codes} (기대 [200, 200, 200, 402])")


EVENT = {
    "client_id": 1,
    "occurred_hour": "2026-10-03T09",
    "context_tab": "home",
    "source": "backend",
    "functions": ["add_calendar"],
    "emotion": "neutral",
    "sentiment": 0.0,
    "topics": ["일정"],
    "extractor": "rules-v1",
}


def check_sync(client, install: str) -> None:
    status, body = post(client, "/insights/sync", {"events": [EVENT]}, install)
    if status == 404:
        bad("동기화 404 — 새 라우트가 배포되지 않았다")
    elif status != 200 or body.get("stored") != 1:
        bad(f"동기화 저장 {status} {body}")
    else:
        ok("동기화 저장 1건(재배포 확인용으로 남김)")
    status, body = post(client, "/insights/sync", {"events": [EVENT]}, None)
    if status == 200 and body.get("success") is False:
        ok("설치 ID 없는 동기화 거부")
    else:
        bad(f"설치 ID 없는 동기화가 거부되지 않음: {status} {body}")


def check_after_redeploy(client, install: str) -> None:
    r = client.delete("/insights/sync", headers=headers(install))
    body = r.json() if r.status_code == 200 else {}
    if body.get("deleted") == 1:
        ok("재배포 뒤에도 동기화 사본이 남아 있었다(볼륨 OK) — 지웠다")
    elif body.get("deleted") == 0:
        bad("재배포 뒤 동기화 사본이 사라졌다 — insights.db 가 볼륨 밖(INSIGHTS_DB_PATH·볼륨 확인)")
    else:
        bad(f"DELETE /insights/sync {r.status_code} {body}")


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--after-redeploy", action="store_true")
    ap.add_argument("--skip-llm", action="store_true", help="/parse·회고 생략(LLM 키 없는 로컬 점검)")
    ap.add_argument("--install-suffix", default="")
    ap.add_argument("--install-id", help="설치 ID 를 직접 지정(1단계와 2단계가 날짜를 넘길 때)")
    a = ap.parse_args()
    install = a.install_id or (
        f"deploy-check-{datetime.now(ZoneInfo('Asia/Seoul')):%Y%m%d}{a.install_suffix}"
    )
    print(f"대상 {BASE} · 설치 ID {install} · API 키 {'있음' if API_KEY else '없음'}")
    with httpx.Client(base_url=BASE, timeout=60) as client:
        try:
            r = client.get("/health")
        except httpx.HTTPError as e:
            print(f"❌ {BASE} 에 연결하지 못했습니다: {e}")
            return 1
        if r.status_code != 200:
            print(f"❌ /health {r.status_code}")
            return 1
        ok("/health 200")
        if a.after_redeploy:
            check_after_redeploy(client, install)
        else:
            if not a.skip_llm:
                check_parse(client, install)
                check_report(client, install)
            check_sync(client, install)
    print()
    if failures:
        print(f"FAIL {len(failures)}건")
        return 1
    print("PASS" + ("" if a.after_redeploy else " — Railway 에서 Redeploy 한 뒤 --after-redeploy 로 한 번 더"))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())

"""
load_test.py — 동시 요청 부하 측정(9주 구조 개선의 완료 기준 '부하 테스트 통과').

LLM 을 부르지 않는 보호 경로로 서버 자체(인증·분당 한도·호출 주체·게이트 판정·
SQLite)의 동시성만 잰다. LLM 경로는 비용이 들어 기본으로 넣지 않는다(--parse 로 켬).

    # 로컬 서버
    uvicorn main:app --port 8000 &
    python scripts/load_test.py --base http://127.0.0.1:8000 -n 600 -c 60

    # 배포 서버(키는 환경변수로)
    BACKEND_API_KEY=... python scripts/load_test.py --base https://<배포 주소> -n 300 -c 30

통과 기준(제안서 6.3): 오류 0건, p95 1초 이내.
설치 ID 를 요청마다 바꿔 분당 한도(설치·IP 단위)에 걸리지 않게 하되, IP 단위
한도에는 걸릴 수 있다 — 429 가 섞이면 그 수를 따로 센다(서버 결함이 아니다).
"""
import argparse
import asyncio
import os
import statistics
import time
import uuid

import httpx

NUDGE_BODY = {
    "goals": [
        {"goal_id": i, "title": f"목표 {i}", "frequency": "daily", "days_inactive": i % 4}
        for i in range(1, 6)
    ],
    "already_nudged_today": [],
}


async def _one(client: httpx.AsyncClient, method: str, path: str, body, key: str | None):
    headers = {"x-install-id": f"load-{uuid.uuid4().hex[:12]}"}
    if key:
        headers["x-api-key"] = key
    started = time.perf_counter()
    try:
        r = await client.request(method, path, json=body, headers=headers)
        return time.perf_counter() - started, r.status_code
    except httpx.HTTPError as e:
        return time.perf_counter() - started, type(e).__name__


async def run(base: str, n: int, c: int, parse: bool) -> int:
    key = os.getenv("BACKEND_API_KEY")
    targets = [("GET", "/health", None), ("POST", "/nudge/check", NUDGE_BODY)]
    if parse:
        targets.append(("POST", "/parse", {"text": "내일 3시 회의", "context_tab": "home"}))
    sem = asyncio.Semaphore(c)
    results: dict[str, list] = {p: [] for _, p, _ in targets}

    async with httpx.AsyncClient(base_url=base, timeout=30) as client:

        async def task(i: int):
            method, path, body = targets[i % len(targets)]
            async with sem:
                results[path].append(await _one(client, method, path, body, key))

        started = time.perf_counter()
        await asyncio.gather(*(task(i) for i in range(n)))
        wall = time.perf_counter() - started

    failed = False
    print(f"{n} requests, concurrency {c}, {wall:.2f}s wall, {n / wall:.0f} req/s")
    for path, rows in results.items():
        lat = sorted(t for t, _ in rows)
        codes: dict = {}
        for _, s in rows:
            codes[s] = codes.get(s, 0) + 1
        errors = sum(v for k, v in codes.items() if k not in (200, 429))
        p95 = lat[int(len(lat) * 0.95) - 1] if lat else 0
        print(
            f"  {path:14s} n={len(rows):4d}  p50={statistics.median(lat) * 1000:6.0f}ms"
            f"  p95={p95 * 1000:6.0f}ms  max={lat[-1] * 1000:6.0f}ms  codes={codes}"
        )
        if errors or p95 > 1.0:
            failed = True
    print("PASS" if not failed else "FAIL (오류 또는 p95 > 1s)")
    return 1 if failed else 0


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("--base", default="http://127.0.0.1:8000")
    ap.add_argument("-n", type=int, default=600)
    ap.add_argument("-c", type=int, default=60)
    ap.add_argument("--parse", action="store_true", help="LLM 경로도 섞는다(비용 발생)")
    a = ap.parse_args()
    raise SystemExit(asyncio.run(run(a.base, a.n, a.c, a.parse)))

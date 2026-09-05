# -*- coding: utf-8 -*-
"""check_volume.py — Railway 볼륨 지속성 + 계량 동작을 배포본에서 확인한다.

개발 샌드박스에서는 railway.app 으로 나가는 트래픽이 막혀 있어(프록시 403)
이 확인은 **사용자 머신에서** 돌려야 한다.

  1단계 (부착 직후):
     BASE_URL=https://... ADMIN_TOKEN=... BACKEND_API_KEY=... python scripts/check_volume.py
     → 볼륨 마운트 확인 + /parse 1회로 계량 1행 적재 + 집계 확인
  2단계 (Railway 에서 수동 재배포한 뒤):
     ... python scripts/check_volume.py --after-redeploy
     → 1단계의 행이 살아남았는지(survived_restart) 판정

환경변수:
  BASE_URL     배포 주소 (기본: 운영 Railway URL)
  ADMIN_TOKEN  /ops 보호 토큰 — Railway Variables 에 먼저 설정해야 한다
  BACKEND_API_KEY  x-api-key 값(서버 변수명과 동일; 구 API_KEY 도 인식) — /parse 호출용

비용: /parse 1회 ≈ $0.0002 (검증 마커를 겸한다).
"""
import json
import os
import sys
import urllib.error
import urllib.request

try:
    sys.stdout.reconfigure(encoding="utf-8")
except Exception:
    pass

BASE = os.getenv("BASE_URL", "https://d-ai-ly-production-826a.up.railway.app").rstrip("/")
ADMIN = os.getenv("ADMIN_TOKEN", "")
# 서버가 읽는 이름(BACKEND_API_KEY)을 1순위로, 기존 API_KEY 는 하위 호환.
API_KEY = os.getenv("BACKEND_API_KEY") or os.getenv("API_KEY", "")


def _call(path, *, method="GET", headers=None, body=None, timeout=30):
    req = urllib.request.Request(
        BASE + path, method=method,
        headers={"Content-Type": "application/json", **(headers or {})},
        data=json.dumps(body).encode() if body is not None else None,
    )
    try:
        with urllib.request.urlopen(req, timeout=timeout) as resp:
            return resp.status, json.loads(resp.read().decode())
    except urllib.error.HTTPError as e:
        try:
            return e.code, json.loads(e.read().decode())
        except Exception:
            return e.code, {}
    except (urllib.error.URLError, OSError) as e:
        # 주소 오타·서비스 다운·DNS 실패 — 가장 흔한 실패에 트레이스백 대신 한 줄.
        fail(f"{BASE}{path} 에 연결하지 못했습니다: {e}")


def fail(msg):
    print(f"❌ {msg}")
    sys.exit(1)


def main():
    after_redeploy = "--after-redeploy" in sys.argv

    # 0. 서비스 살아 있나
    status, _ = _call("/health")
    if status != 200:
        fail(f"/health {status} — 서비스가 내려가 있거나 주소가 틀립니다")
    print("✅ /health 200")

    if not ADMIN:
        fail("ADMIN_TOKEN 이 비어 있습니다. Railway Variables 에 설정하고 같은 값을 넘기세요.")

    # 1. ops 표면 + 볼륨 마운트
    status, ops = _call("/ops/usage", headers={"x-admin-token": ADMIN})
    if status == 404:
        fail("/ops/usage 404 — 배포본에 ops 라우터가 없거나(구 브랜치 배포?) "
             "서버에 ADMIN_TOKEN 이 설정되지 않았습니다")
    if status == 401:
        fail("/ops/usage 401 — ADMIN_TOKEN 값이 서버와 다릅니다")
    if status != 200:
        fail(f"/ops/usage {status}")
    print(f"✅ /ops/usage 200 · volume_mounted={ops['volume_mounted']}"
          f" · db={ops['db_path']} · rows={ops['total_rows']}")
    if not ops["volume_mounted"]:
        fail("RAILWAY_VOLUME_MOUNT_PATH 가 없습니다 — 볼륨이 이 서비스에 부착되지 않았습니다")

    if after_redeploy:
        # 2단계: 재배포 후 지속성 판정
        if ops["total_rows"] == 0:
            fail("행이 0개 — 재배포에서 데이터가 사라졌거나 1단계를 건너뛰었습니다")
        if not ops["survived_restart"]:
            fail("survived_restart=false — 기존 행이 전부 이번 기동 이후 것입니다. "
                 "볼륨이 아니라 컨테이너 디스크에 쓰고 있을 수 있습니다(db_path 확인)")
        print(f"✅ 지속성 확인: oldest={ops['oldest_row_at']} < "
              f"process_started={ops['process_started_at']}")
        print("🎉 볼륨 지속성 + 계량 파이프라인 검증 완료")
        return

    # 1단계: 계량 마커 적재 — /parse 1회
    if not API_KEY:
        fail("API_KEY 가 비어 있습니다(/parse 호출에 필요)")
    before = ops["total_rows"]
    status, parsed = _call(
        "/parse", method="POST",
        headers={"x-api-key": API_KEY, "x-install-id": "volume-check"},
        body={"text": "볼륨 확인용 테스트, 커피 1000원 썼어",
              "context_tab": "expenses", "mode": "coach"},
        timeout=60,
    )
    if status != 200:
        fail(f"/parse {status} — {parsed}")
    print(f"✅ /parse 200 (functions: {[f['name'] for f in parsed.get('functions_called', [])]})")

    status, ops2 = _call("/ops/usage", headers={"x-admin-token": ADMIN})
    if ops2["total_rows"] <= before:
        fail(f"계량 미적재: {before} → {ops2['total_rows']} — llm_call 경유가 안 되고 있습니다")
    subjects = [r["subject_id"] for r in ops2["by_subject"]]
    print(f"✅ 계량 적재: {before} → {ops2['total_rows']}행 · 주체 {subjects}")
    print()
    print("다음 단계: Railway 대시보드에서 서비스를 수동 Redeploy 한 뒤")
    print("  python scripts/check_volume.py --after-redeploy")


if __name__ == "__main__":
    main()

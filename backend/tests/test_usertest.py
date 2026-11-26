"""test_usertest.py — 웹 사용자 테스트 기록 받기·내보내기와 테스트 키.

계약:
  · 같은 (session, seq) 는 한 번만 남는다(재전송에 안전)
  · 저장 전에 전화번호·이메일을 한 번 더 가린다
  · 내보내기·요약은 ADMIN_TOKEN 전용(미설정 404)
  · 사용자 테스트 키는 앱 키와 따로 통하고, 하루 상한을 넘으면 429
  · USERTEST_ENABLED=0 이면 받기를 멈춘다(404)
"""
import json

from fastapi.testclient import TestClient

import main

_BATCH = {
    "session": "abc234def5",
    "events": [
        {"seq": 0, "t": "2026-11-24T10:00:00", "type": "consent", "data": {"env": {"w": 390}}},
        {
            "seq": 1,
            "t": "2026-11-24T10:01:00",
            "type": "input",
            "data": {"typed": "민수한테 010-1234-5678 연락", "where": "U1"},
        },
    ],
}


def _client():
    return TestClient(main.app)


def _export(client, token="adm"):
    r = client.get("/usertest/export", headers={"x-admin-token": token})
    assert r.status_code == 200
    return [json.loads(line) for line in r.text.splitlines() if line]


def test_receive_stores_once_and_masks(monkeypatch):
    monkeypatch.setenv("ADMIN_TOKEN", "adm")
    client = _client()
    r = client.post("/usertest/events", json=_BATCH)
    assert r.status_code == 200 and r.json()["stored"] == 2
    # 같은 순번을 다시 보내도 늘지 않는다.
    assert client.post("/usertest/events", json=_BATCH).json()["stored"] == 0
    rows = _export(client)
    assert [x["seq"] for x in rows] == [0, 1]
    typed = rows[1]["data"]["typed"]
    assert "010-1234-5678" not in typed and "[PHONE_1]" in typed
    assert rows[0]["data"]["env"]["w"] == 390


def test_rejects_bad_session_and_large_event():
    client = _client()
    bad = dict(_BATCH, session="NOT VALID")
    assert client.post("/usertest/events", json=bad).status_code == 422
    big = {
        "session": "abc234def5",
        "events": [{"seq": 5, "type": "input", "data": {"typed": "가" * 25_000}}],
    }
    assert client.post("/usertest/events", json=big).status_code == 413


def test_disabled_stops_receiving(monkeypatch):
    monkeypatch.setenv("USERTEST_ENABLED", "0")
    assert _client().post("/usertest/events", json=_BATCH).status_code == 404


def test_export_and_summary_are_admin_only(monkeypatch):
    client = _client()
    assert client.get("/usertest/export").status_code == 404  # 미설정 → 감춤
    monkeypatch.setenv("ADMIN_TOKEN", "adm")
    assert client.get("/usertest/export", headers={"x-admin-token": "x"}).status_code == 401
    client.post("/usertest/events", json=_BATCH)
    s = client.get("/usertest/summary", headers={"x-admin-token": "adm"}).json()
    assert s["sessions"] == 1 and s["consented"] == 1 and s["inputs"] == 1
    assert s["finished"] == 0


def test_delete_by_participant_code(monkeypatch):
    monkeypatch.setenv("ADMIN_TOKEN", "adm")
    client = _client()
    client.post("/usertest/events", json=_BATCH)
    other = dict(_BATCH, session="zzz234def5")
    client.post("/usertest/events", json=other)
    # 끝 화면의 참여 코드는 세션 앞 6자를 대문자로 보여 준다.
    assert client.delete("/usertest/sessions/ABC234").status_code == 401
    r = client.delete("/usertest/sessions/ABC234", headers={"x-admin-token": "adm"})
    assert r.json()["deleted"] == 2
    assert {x["session"] for x in _export(client)} == {"zzz234def5"}
    assert (
        client.delete("/usertest/sessions/ab", headers={"x-admin-token": "adm"}).status_code
        == 422
    )


def test_usertest_client_is_open_only_when_enabled_and_capped(monkeypatch):
    monkeypatch.setenv("BACKEND_API_KEY", "app-key")
    monkeypatch.setenv("USERTEST_DAILY_CAP", "2")
    client = _client()
    payload = {"goals": [], "already_nudged_today": []}
    web = {"x-client": "usertest-web"}
    # 켜지 않았으면 표시만으로는 통하지 않는다.
    assert client.post("/nudge/check", json=payload, headers=web).status_code == 401
    monkeypatch.setenv("USERTEST_OPEN", "1")
    assert client.post("/nudge/check", json=payload, headers=web).status_code == 200
    assert client.post("/usertest/events", json=_BATCH, headers=web).status_code == 200
    # 하루 2건까지 — 앱 키는 상한과 무관하다.
    assert client.post("/nudge/check", json=payload, headers=web).status_code == 429
    assert (
        client.post("/nudge/check", json=payload, headers={"x-api-key": "app-key"}).status_code
        == 200
    )
    # 다른 표시 값은 통하지 않는다.
    assert (
        client.post("/nudge/check", json=payload, headers={"x-client": "other"}).status_code
        == 401
    )
    # 끄면 바로 막힌다.
    monkeypatch.delenv("USERTEST_OPEN")
    assert client.post("/nudge/check", json=payload, headers=web).status_code == 401
    # 0·빈 값·엉뚱한 값은 꺼짐이다.
    for off in ("0", "", "false", "no"):
        monkeypatch.setenv("USERTEST_OPEN", off)
        assert client.post("/nudge/check", json=payload, headers=web).status_code == 401, off


def test_try_page_closes_when_usertest_open_is_off(monkeypatch):
    """USERTEST_OPEN 하나를 지우면 웹 테스트 페이지도 닫혔다는 안내로 바뀐다(다시 배포 없이)."""
    import os

    if not os.path.isdir(main._USERTEST_WEB):
        return  # 웹 빌드가 없는 환경에서는 경로가 없다.
    client = _client()
    monkeypatch.setenv("USERTEST_OPEN", "1")
    r = client.get("/try/")
    assert r.status_code == 200 and "flutter" in r.text.lower()
    assert client.get("/try", follow_redirects=False).status_code in (302, 307)

    monkeypatch.delenv("USERTEST_OPEN")
    for path in ("/try", "/try/", "/try/main.dart.js"):
        r = client.get(path, follow_redirects=False)
        assert r.status_code == 410, path
        assert "사용자 테스트가 끝났습니다" in r.text
        assert "사용해주셔서 감사합니다" in r.text

    # Railway 에 true 로 적어도 켜진다.
    monkeypatch.setenv("USERTEST_OPEN", " True ")
    assert client.get("/try/").status_code == 200
    monkeypatch.setenv("USERTEST_OPEN", "0")
    assert client.get("/try/").status_code == 410

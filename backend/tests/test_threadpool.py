"""
test_threadpool.py — 요청 경로의 동기 I/O 가 이벤트 루프 밖(스레드풀)에서 도는지.

게이트 판정(SQLite 두 번)과 사용량 기록(SQLite 쓰기)이 루프 위에서 돌면 느린 디스크
한 번이 그 순간의 모든 요청을 세운다. 스레드 이름으로 실행 위치를 확인한다.
"""
import asyncio
import os
import threading

os.environ.setdefault("GEMINI_API_KEY", "test-key")


def test_gate_decision_runs_off_loop(monkeypatch):
    from core import feature_gate
    from core.request_context import Caller

    seen = {}
    original = feature_gate.check_access

    def spy(**kwargs):
        seen["thread"] = threading.current_thread()
        return original(**kwargs)

    monkeypatch.setattr(feature_gate, "check_access", spy)
    monkeypatch.setattr(
        feature_gate, "current_caller", lambda: Caller(subject_id="inst-x", subject_type="install")
    )
    dep = feature_gate.enforce_gate("parse")
    asyncio.run(dep())
    assert seen["thread"] is not threading.main_thread()


def test_install_to_account_lookup_runs_off_loop(monkeypatch):
    """요청마다 도는 caller_dependency 의 설치→계정 조회(SQLite)도 루프 밖이어야 한다."""
    from core import auth
    from core.request_context import caller_dependency

    seen = {}

    def spy(install_id):
        seen["thread"] = threading.current_thread()
        return "u1"

    monkeypatch.setattr(auth, "uid_for_install", spy)
    caller = asyncio.run(caller_dependency(x_install_id="inst-x"))
    assert seen["thread"] is not threading.main_thread()
    assert (caller.subject_type, caller.subject_id) == ("user", "u1")


def test_usage_record_runs_off_loop(monkeypatch):
    from services import llm_call

    seen = {}

    def spy(**kwargs):
        seen["thread"] = threading.current_thread()

    class _Resp:
        usage_metadata = None
        text = "ok"

    class _Models:
        async def generate_content(self, **kwargs):
            return _Resp()

    class _Aio:
        models = _Models()

    class _Client:
        aio = _Aio()

    monkeypatch.setattr(llm_call.usage_metering, "record", spy)
    asyncio.run(llm_call.call_llm(feature="parse", contents="x", config=None, client=_Client()))
    assert seen["thread"] is not threading.main_thread()

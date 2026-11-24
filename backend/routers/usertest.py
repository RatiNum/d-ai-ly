"""
usertest.py — 웹 사용자 테스트 기록 받기·내보내기.

웹 테스트 빌드(app, --dart-define=USERTEST=true)가 과제 결과·입력·설문을 순번(seq)과 함께
보낸다. 같은 (session, seq) 는 한 번만 남긴다(재전송·새로 고침에 안전).

■ 저장
- usertest.db (USERTEST_DB_PATH > Railway 볼륨 > cwd). 앱 기록·사용량 원장과 따로 둔다 —
  수명이 다르다(프로젝트가 끝나면 통째로 지운다).
- 문자열은 저장 전에 개인정보 가리기(전화·이메일·주민번호·카드·호칭 붙은 이름)를 한 번 더
  거친다. 앱도 보내기 전에 전화·이메일을 가린다.
- IP·설치 ID 는 남기지 않는다.

■ 보호
- POST /usertest/events — 다른 앱 API 와 같은 분당 한도·API 키. 웹 테스트 빌드는 키 대신
  공개 표시(x-client)로 들어온다(core/security.py, USERTEST_OPEN·하루 상한).
  USERTEST_ENABLED=0 이면 404(받기 중단).
- GET /usertest/export, /usertest/summary — ADMIN_TOKEN 전용(/ops 와 같은 방식, 미설정이면 404).
"""
import json
import os
from datetime import datetime, timezone
from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Header, HTTPException
from fastapi.responses import PlainTextResponse
from pydantic import BaseModel, Field

from core import sqlite_store
from routers.ops import _require_admin
from services.pii_masking import PIIMasking

router = APIRouter(prefix="/usertest", tags=["usertest"])
admin_router = APIRouter(prefix="/usertest", tags=["usertest"])

_SCHEMA = """
CREATE TABLE IF NOT EXISTS events (
    session     TEXT NOT NULL,
    seq         INTEGER NOT NULL,
    type        TEXT NOT NULL,
    t           TEXT,
    data        TEXT NOT NULL,
    received_at TEXT NOT NULL,
    PRIMARY KEY (session, seq)
);
CREATE INDEX IF NOT EXISTS events_type ON events(type);
"""

# 한 건의 data 를 JSON 으로 적었을 때의 최대 길이 — 입력 한 건(원문·호출·검증 메모)이
# 넉넉히 들어가고, 큰 덩어리를 밀어 넣는 것은 막는다.
_MAX_DATA_CHARS = 20_000


def db_path() -> str:
    return sqlite_store.resolve_db_path("USERTEST_DB_PATH", "usertest.db")


class UtEvent(BaseModel):
    seq: int = Field(ge=0, le=100_000)
    t: Optional[str] = Field(default=None, max_length=40)
    type: str = Field(pattern=r"^[a-z_]{1,24}$")
    data: Dict[str, Any] = Field(default_factory=dict)


class UtBatch(BaseModel):
    session: str = Field(pattern=r"^[a-z0-9]{6,32}$")
    events: List[UtEvent] = Field(max_length=50)


def _mask(value: Any, masker: PIIMasking) -> Any:
    if isinstance(value, str):
        return masker.mask(value)
    if isinstance(value, dict):
        return {str(k): _mask(v, masker) for k, v in value.items()}
    if isinstance(value, list):
        return [_mask(v, masker) for v in value]
    return value


def _enabled() -> bool:
    return os.getenv("USERTEST_ENABLED", "1") != "0"


@router.post("/events")
def receive(batch: UtBatch) -> Dict[str, Any]:
    if not _enabled():
        raise HTTPException(status_code=404, detail="Not Found")
    masker = PIIMasking()
    now = datetime.now(timezone.utc).isoformat(timespec="seconds")
    rows = []
    for e in batch.events:
        data = json.dumps(_mask(e.data, masker), ensure_ascii=False)
        if len(data) > _MAX_DATA_CHARS:
            raise HTTPException(status_code=413, detail="Event too large")
        rows.append((batch.session, e.seq, e.type, e.t, data, now))
    with sqlite_store.open_db(db_path(), _SCHEMA) as conn:
        before = conn.total_changes
        conn.executemany(
            "INSERT OR IGNORE INTO events (session, seq, type, t, data, received_at)"
            " VALUES (?, ?, ?, ?, ?, ?)",
            rows,
        )
        stored = conn.total_changes - before
    return {"ok": True, "stored": stored}


@admin_router.get("/export", response_class=PlainTextResponse)
def export(
    since: Optional[str] = None,
    x_admin_token: Optional[str] = Header(default=None),
) -> str:
    """JSON Lines — 한 줄에 한 건(session, seq, type, t, received_at, data)."""
    _require_admin(x_admin_token)
    sql = "SELECT session, seq, type, t, data, received_at FROM events"
    args: tuple = ()
    if since:
        sql += " WHERE received_at >= ?"
        args = (since,)
    sql += " ORDER BY session, seq"
    lines = []
    with sqlite_store.open_db(db_path(), _SCHEMA) as conn:
        for r in conn.execute(sql, args):
            lines.append(
                json.dumps(
                    {
                        "session": r["session"],
                        "seq": r["seq"],
                        "type": r["type"],
                        "t": r["t"],
                        "received_at": r["received_at"],
                        "data": json.loads(r["data"]),
                    },
                    ensure_ascii=False,
                )
            )
    return "\n".join(lines) + ("\n" if lines else "")


@admin_router.delete("/sessions/{code}")
def delete_session(
    code: str,
    x_admin_token: Optional[str] = Header(default=None),
) -> Dict[str, Any]:
    """참가자가 참여 코드(세션 앞 6자, 대문자로 보여 준다)로 삭제를 요청했을 때."""
    _require_admin(x_admin_token)
    prefix = code.strip().lower()
    if not (6 <= len(prefix) <= 32 and prefix.isalnum()):
        raise HTTPException(status_code=422, detail="Invalid code")
    with sqlite_store.open_db(db_path(), _SCHEMA) as conn:
        before = conn.total_changes
        conn.execute("DELETE FROM events WHERE substr(session, 1, ?) = ?", (len(prefix), prefix))
        deleted = conn.total_changes - before
    return {"deleted": deleted}


@admin_router.get("/summary")
def summary(x_admin_token: Optional[str] = Header(default=None)) -> Dict[str, Any]:
    """진행 확인용 — 참가 세션 수, 끝까지 마친 수, 과제·입력 건수."""
    _require_admin(x_admin_token)
    with sqlite_store.open_db(db_path(), _SCHEMA) as conn:
        def count(sql: str) -> int:
            return conn.execute(sql).fetchone()[0]

        return {
            "sessions": count("SELECT COUNT(DISTINCT session) FROM events"),
            "consented": count(
                "SELECT COUNT(DISTINCT session) FROM events WHERE type = 'consent'"
            ),
            "finished": count(
                "SELECT COUNT(DISTINCT session) FROM events WHERE type = 'survey'"
            ),
            "tasks": count("SELECT COUNT(*) FROM events WHERE type = 'task'"),
            "inputs": count("SELECT COUNT(*) FROM events WHERE type = 'input'"),
            "last_received": conn.execute(
                "SELECT MAX(received_at) FROM events"
            ).fetchone()[0],
        }

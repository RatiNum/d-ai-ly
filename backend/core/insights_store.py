"""
insights_store.py — 동의 기반 인사이트 동기화의 서버 사본.

앱은 기본적으로 아무것도 보내지 않는다. 사용자가 설정에서 '인사이트 서버 동기화'를
켠 뒤의 기록만, 그것도 원문이 아니라 기기에서 추출한 메타데이터(감정·점수·주제·
실행된 함수 이름)만 온다. 동의를 끄거나 계정을 지우면 그 주체의 행을 모두 지운다
(로그인 전에 설치 주체로 올린 행 포함 — 범위는 auth.owned_subjects).

사용량 원장과 파일을 나누는 이유: 이 저장소는 사용자가 언제든 지울 수 있어야 하고
(철회권), 사용량 원장은 회계 기록이라 남는다. 수명이 다르다.
"""
from typing import Any, Dict, Iterable, Tuple

from core import sqlite_store

_SCHEMA = """
CREATE TABLE IF NOT EXISTS insight_events (
    subject_type   TEXT NOT NULL,
    subject_id     TEXT NOT NULL,
    client_id      INTEGER NOT NULL,          -- 기기 interaction_log.id (중복 업로드 방지)
    occurred_hour  TEXT NOT NULL,             -- 'YYYY-MM-DDTHH' (분·초는 버린다)
    context_tab    TEXT,
    source         TEXT,
    functions      TEXT NOT NULL DEFAULT '[]',  -- 함수 이름만(JSON 배열), 인자 없음
    emotion        TEXT,
    sentiment      REAL,
    topics         TEXT,
    extractor      TEXT,
    received_at    TEXT NOT NULL DEFAULT (datetime('now')),
    PRIMARY KEY (subject_type, subject_id, client_id)
);
"""

MAX_BATCH = 200
# 주체당 보관 상한. 하루 입력 30건 × 1년 ≈ 11,000 — 넉넉히 두되, 설치 ID 를 바꿔 가며
# 디스크를 채우는 남용의 1건당 피해를 묶는다. 넘으면 오래된 것부터 지운다.
MAX_PER_SUBJECT = 12000
# 보관 기간(2026-10-02 결정 5번, docs/PRIVACY.md). 받은 지 이만큼 지난 행은 다음 저장 때
# 주체와 상관없이 지운다. 철회·계정 삭제는 기간과 별개로 즉시 지운다.
RETENTION_DAYS = 365


def db_path() -> str:
    return sqlite_store.resolve_db_path("INSIGHTS_DB_PATH", "insights.db")


def save(subject_type: str, subject_id: str, events: Iterable[Dict[str, Any]]) -> int:
    rows = [
        (
            subject_type,
            subject_id,
            e["client_id"],
            e["occurred_hour"],
            e.get("context_tab"),
            e.get("source"),
            e.get("functions") or "[]",
            e.get("emotion"),
            e.get("sentiment"),
            e.get("topics"),
            e.get("extractor"),
        )
        for e in events
    ]
    with sqlite_store.open_db(db_path(), _SCHEMA) as conn:
        conn.executemany(
            "INSERT OR REPLACE INTO insight_events (subject_type, subject_id, client_id,"
            " occurred_hour, context_tab, source, functions, emotion, sentiment, topics,"
            " extractor) VALUES (?,?,?,?,?,?,?,?,?,?,?)",
            rows,
        )
        conn.execute(
            "DELETE FROM insight_events WHERE subject_type = ? AND subject_id = ?"
            " AND client_id NOT IN (SELECT client_id FROM insight_events"
            "  WHERE subject_type = ? AND subject_id = ?"
            "  ORDER BY occurred_hour DESC, client_id DESC LIMIT ?)",
            (subject_type, subject_id, subject_type, subject_id, MAX_PER_SUBJECT),
        )
        conn.execute(
            "DELETE FROM insight_events WHERE received_at < datetime('now', ?)",
            (f"-{RETENTION_DAYS} days",),
        )
    return len(rows)


def delete_subjects(subjects: Iterable[Tuple[str, str]]) -> int:
    """여러 주체의 행을 한 트랜잭션으로 지운다(계정 + 로그인 전 설치 등)."""
    deleted = 0
    with sqlite_store.open_db(db_path(), _SCHEMA) as conn:
        for subject_type, subject_id in subjects:
            deleted += conn.execute(
                "DELETE FROM insight_events WHERE subject_type = ? AND subject_id = ?",
                (subject_type, subject_id),
            ).rowcount
    return deleted


def count_subject(subject_type: str, subject_id: str) -> int:
    with sqlite_store.open_db(db_path(), _SCHEMA) as conn:
        return conn.execute(
            "SELECT COUNT(*) FROM insight_events WHERE subject_type = ? AND subject_id = ?",
            (subject_type, subject_id),
        ).fetchone()[0]

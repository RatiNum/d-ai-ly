"""
sqlite_store.py — SQLite 저장소 3종(usage/auth/push)의 공통 뼈대.

경로 결정(명시 env > Railway 볼륨 > cwd)과 커넥션 수명(스키마 보장 → commit →
**반드시 close**)이 세 모듈에 글자 단위로 복제돼 있었고, push 만 방식이 달라
커넥션 누수를 냈다 — `sqlite3.Connection` 의 `with` 는 트랜잭션만 관리하고
커넥션을 닫지 않는다. 달라질 이유가 없는 그 부분만 여기로 모은다.

**DB 를 한 파일로 합치자는 것이 아니다.** 분리는 의도된 설계다 — 사용량 원장은
계정 삭제 후에도 남고(회계 기록), 푸시 토큰은 언제든 날아가도 재등록되며,
수명·백업 정책이 서로 다르다. 합치는 것은 보일러플레이트뿐이다.
"""
import os
import sqlite3
from contextlib import contextmanager
from typing import Iterator


def resolve_db_path(env_key: str, filename: str) -> str:
    """명시 환경변수 > Railway 볼륨 > cwd. 세 저장소가 같은 규칙을 쓴다."""
    explicit = os.getenv(env_key)
    if explicit:
        return explicit
    volume = os.getenv("RAILWAY_VOLUME_MOUNT_PATH")
    return os.path.join(volume or ".", filename)


@contextmanager
def open_db(path: str, schema: str) -> Iterator[sqlite3.Connection]:
    """스키마 보장 + Row 팩토리 + commit + close 를 한 몸으로 묶는다."""
    conn = sqlite3.connect(path)
    conn.row_factory = sqlite3.Row
    try:
        conn.executescript(schema)
        yield conn
        conn.commit()
    finally:
        conn.close()

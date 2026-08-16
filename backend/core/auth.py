"""
auth.py — 소셜 로그인(Google·Apple) 계정 계층.

■ 왜 Firebase Auth 인가

자체 OAuth 구현 대신 Firebase Auth 를 쓴다. 근거:
  · 이 프로젝트는 이미 Firebase 에 묶여 있다(FCM — firebase-admin 설치·자격증명
    배포 완료). 새 인프라가 0 이다.
  · Google·Apple 로그인을 Firebase 콘솔 토글로 켠다. Apple 심사 요건
    (소셜 로그인을 넣으면 Apple 로그인 필수)도 같은 경로로 해결된다.
  · 앱은 Firebase SDK 로 로그인하고 **ID 토큰**을 받아 헤더로 보낸다. 서버는
    firebase-admin 으로 서명을 검증한다 — 우리가 비밀번호·세션을 저장할 일이 없다.

■ 신원의 두 층위 (기존 x-install-id 와의 관계)

  · `x-install-id`  — 설치 난수. 익명·위조 가능. **한도 분배·기본 계량**용.
  · `Authorization: Bearer <ID토큰>` — 검증된 계정. **과금·프리미엄 게이트**용.

로그인은 선택이다. 비로그인 사용자는 지금과 똑같이 동작하고(subject_type='install'),
로그인하면 계량 주체가 subject_type='user' 로 올라간다. 이 앱은 로컬 우선이라
로그인 없이도 전 기능이 돌아야 한다 — 로그인이 여는 것은 서버 측 부가 기능
(프리미엄·동기화)뿐이다.

■ users 테이블이 서버에 있는 이유

개인 데이터(일정·가계부)는 여전히 기기에만 있다. 서버 users 는 **요금제와 신원
매핑**만 갖는다 — 과금은 클라이언트가 위조할 수 없는 곳에 있어야 하기 때문이다.
"""
import os
import sqlite3
import time
from contextlib import contextmanager
from dataclasses import dataclass
from typing import Any, Dict, Iterator, Optional

from fastapi import Header, HTTPException

from core.errors import logger
from core.firebase_app import get_app

_SCHEMA = """
CREATE TABLE IF NOT EXISTS users (
    -- Firebase UID. 우리가 발급하지 않고 검증된 토큰에서 온다.
    uid          TEXT PRIMARY KEY,
    provider     TEXT NOT NULL,             -- google.com | apple.com | ...
    email        TEXT,                      -- Apple 은 가릴 수 있어 NULL 허용
    display_name TEXT,
    plan         TEXT NOT NULL DEFAULT 'free',
    created_at   TEXT NOT NULL DEFAULT (datetime('now')),
    last_seen_at TEXT NOT NULL DEFAULT (datetime('now'))
);
-- 설치 → 계정 연결. 로그인 시점에 그 기기의 install_id 를 계정에 귀속시켜
-- 과거 익명 사용량을 계정으로 이전할 수 있게 한다(usage_metering 모듈 주석 참조).
CREATE TABLE IF NOT EXISTS user_installs (
    install_id  TEXT PRIMARY KEY,
    uid         TEXT NOT NULL,
    linked_at   TEXT NOT NULL DEFAULT (datetime('now')),
    FOREIGN KEY (uid) REFERENCES users(uid) ON DELETE CASCADE
);
"""


def db_path() -> str:
    explicit = os.getenv("AUTH_DB_PATH")
    if explicit:
        return explicit
    volume = os.getenv("RAILWAY_VOLUME_MOUNT_PATH")
    return os.path.join(volume or ".", "auth.db")


@contextmanager
def connect() -> Iterator[sqlite3.Connection]:
    conn = sqlite3.connect(db_path())
    conn.row_factory = sqlite3.Row
    try:
        conn.executescript(_SCHEMA)
        yield conn
        conn.commit()
    finally:
        conn.close()


@dataclass(frozen=True)
class AuthedUser:
    uid: str
    provider: str
    email: Optional[str]
    plan: str


# ── 토큰 검증 ────────────────────────────────────────────────────────────
#
# 검증 결과를 짧게 캐시한다. Firebase ID 토큰은 1시간 유효한데, 요청마다
# 공개키 검증을 다시 하는 것은 낭비다. 캐시 TTL 은 5분 — 계정 비활성화가
# 최대 5분 늦게 반영되는 것과의 트레이드오프다.

_TOKEN_CACHE: Dict[str, tuple[float, Dict[str, Any]]] = {}
_TOKEN_TTL_SECONDS = 300
_TOKEN_CACHE_MAX = 5000


def _verify_id_token(token: str) -> Optional[Dict[str, Any]]:
    """Firebase ID 토큰 검증. 실패·미구성이면 None."""
    now = time.time()
    cached = _TOKEN_CACHE.get(token)
    if cached and now - cached[0] < _TOKEN_TTL_SECONDS:
        return cached[1]

    app = get_app()
    if app is None:
        return None
    try:
        from firebase_admin import auth as fb_auth  # noqa: PLC0415

        decoded = fb_auth.verify_id_token(token, app=app)
    except Exception as e:  # noqa: BLE001
        logger.info("ID 토큰 검증 실패: %s", type(e).__name__)
        return None

    if len(_TOKEN_CACHE) >= _TOKEN_CACHE_MAX:
        # 가장 오래된 것부터 버린다 — 단순하지만 상한은 지킨다.
        oldest = min(_TOKEN_CACHE, key=lambda k: _TOKEN_CACHE[k][0])
        del _TOKEN_CACHE[oldest]
    _TOKEN_CACHE[token] = (now, decoded)
    return decoded


def _provider_of(decoded: Dict[str, Any]) -> str:
    firebase_info = decoded.get("firebase") or {}
    return str(firebase_info.get("sign_in_provider") or "unknown")


def upsert_user(decoded: Dict[str, Any]) -> AuthedUser:
    """검증된 토큰으로 users 행을 만들거나 갱신한다.

    plan 은 **덮어쓰지 않는다** — 로그인할 때마다 free 로 리셋되면 결제가 무의미하다.
    """
    uid = decoded["uid"]
    provider = _provider_of(decoded)
    email = decoded.get("email")
    name = decoded.get("name")
    with connect() as conn:
        conn.execute(
            "INSERT INTO users (uid, provider, email, display_name)"
            " VALUES (?,?,?,?)"
            " ON CONFLICT(uid) DO UPDATE SET"
            "   provider = excluded.provider,"
            "   email = COALESCE(excluded.email, users.email),"
            "   display_name = COALESCE(excluded.display_name, users.display_name),"
            "   last_seen_at = datetime('now')",
            (uid, provider, email, name),
        )
        # 반환은 **저장된 행** 기준이어야 한다. 들어온 email 을 그대로 돌려주면
        # Apple 재로그인(이메일 미제공) 때 COALESCE 로 지켜 낸 값이 응답에서만
        # 사라진다 — 테스트가 잡아낸 실수다.
        row = conn.execute(
            "SELECT email, plan FROM users WHERE uid = ?", (uid,)
        ).fetchone()
    return AuthedUser(
        uid=uid, provider=provider, email=row["email"], plan=row["plan"]
    )


def link_install(uid: str, install_id: str) -> None:
    """설치를 계정에 연결하고 과거 익명 사용량을 계정 앞으로 이전한다.

    이전은 1회성이다 — install 행의 subject 를 user 로 바꾸므로 같은 설치가 두
    계정에 로그인하면 **먼저 연결한 쪽이 가져간다**(기기 공유는 드물고, 사용량
    이중 계상보다는 낫다). 연결 자체는 user_installs 가 PRIMARY KEY 로 막는다.
    """
    if not install_id or install_id == "anonymous":
        return
    with connect() as conn:
        already = conn.execute(
            "SELECT uid FROM user_installs WHERE install_id = ?", (install_id,)
        ).fetchone()
        if already:
            return  # 먼저 연결한 계정이 소유한다
        conn.execute(
            "INSERT INTO user_installs (install_id, uid) VALUES (?,?)",
            (install_id, uid),
        )
    # 사용량 이전 — usage_metering 모듈 주석에 예고돼 있던 그 마이그레이션이다.
    try:
        from core import usage_metering  # noqa: PLC0415

        with usage_metering.connect() as conn:
            conn.execute(
                "UPDATE llm_usage SET subject_type = 'user', subject_id = ?"
                " WHERE subject_type = 'install' AND subject_id = ?",
                (uid, install_id),
            )
    except Exception as e:  # noqa: BLE001
        # 이전 실패는 로그인 자체를 막지 않는다 — 사용량 귀속이 늦어질 뿐이다.
        logger.warning("사용량 이전 실패(무시): %s", e)


# ── FastAPI 의존성 ──────────────────────────────────────────────────────


async def optional_user(
    authorization: Optional[str] = Header(default=None),
    x_install_id: Optional[str] = Header(default=None),
) -> Optional[AuthedUser]:
    """로그인했으면 검증된 사용자, 아니면 None. **요청을 거부하지 않는다.**

    이 앱은 로컬 우선이라 로그인 없이 전 기능이 돌아야 한다. 이 의존성은
    '로그인돼 있으면 계량 주체를 계정으로 올린다'까지만 한다.
    """
    if not authorization or not authorization.startswith("Bearer "):
        return None
    decoded = _verify_id_token(authorization[len("Bearer "):])
    if decoded is None:
        return None
    user = upsert_user(decoded)
    if x_install_id:
        link_install(user.uid, x_install_id[:64])
    # 계량 주체 승격 — request_context 가 이미 install 로 심어 둔 것을 덮는다.
    from core.request_context import set_caller  # noqa: PLC0415
    from services.llm_call import Caller  # noqa: PLC0415

    set_caller(Caller(subject_id=user.uid, subject_type="user"))
    return user


async def require_user(
    authorization: Optional[str] = Header(default=None),
    x_install_id: Optional[str] = Header(default=None),
) -> AuthedUser:
    """로그인이 필수인 엔드포인트용(프리미엄·동기화). 401 로 거부한다."""
    user = await optional_user(authorization, x_install_id)
    if user is None:
        raise HTTPException(
            status_code=401,
            detail={"error_code": "AUTH_REQUIRED", "message": "로그인이 필요합니다."},
        )
    return user


def _reset_for_test() -> None:
    _TOKEN_CACHE.clear()

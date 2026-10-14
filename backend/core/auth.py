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
import asyncio
import sqlite3
import time
from contextlib import contextmanager
from dataclasses import dataclass
from typing import Any, Dict, Iterator, Optional

from fastapi import Header, HTTPException

from core import sqlite_store
from core.errors import logger
from core.firebase_app import get_app
from core.request_context import Caller, set_caller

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
    return sqlite_store.resolve_db_path("AUTH_DB_PATH", "auth.db")


@contextmanager
def connect() -> Iterator[sqlite3.Connection]:
    with sqlite_store.open_db(db_path(), _SCHEMA) as conn:
        yield conn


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
# 검증된 토큰의 사용자 행 — 캐시 TTL 동안은 upsert(쓰기)를 건너뛴다. 매 요청
# last_seen_at 갱신은 5분 해상도로 충분하고, 그 쓰기가 요청마다 커넥션·트랜잭션을
# 하나씩 만들고 있었다.
_USER_CACHE: Dict[str, tuple[float, "AuthedUser"]] = {}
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
    """설치를 계정에 연결하고 익명 사용량을 계정 앞으로 이전한다.

    소유권은 1회성이다 — 같은 설치가 두 계정에 로그인하면 **먼저 연결한 쪽이
    가져간다**(기기 공유는 드물고, 사용량 이중 계상보다는 낫다). 연결 자체는
    user_installs 가 PRIMARY KEY 로 막는다.

    이전은 **소유 계정이 로그인할 때마다** 다시 돈다. 로그아웃 상태로 쓴 호출은
    install 로 쌓이는데(토큰이 없으니 승격이 안 된다), 이전이 첫 연결 때 한 번뿐이면
    그 행들은 영원히 계정과 갈라진 채 남아 집계에서 한 사람이 두 줄로 보인다.
    UPDATE 는 인덱스를 타는 멱등 연산이라 반복 비용이 거의 없다.
    """
    if not install_id or install_id == "anonymous":
        return
    with connect() as conn:
        already = conn.execute(
            "SELECT uid FROM user_installs WHERE install_id = ?", (install_id,)
        ).fetchone()
        if already and already["uid"] != uid:
            return  # 먼저 연결한 계정이 소유한다 — 남의 사용량은 건드리지 않는다
        if not already:
            conn.execute(
                "INSERT INTO user_installs (install_id, uid) VALUES (?,?)",
                (install_id, uid),
            )
            _INSTALL_UID_CACHE.pop(install_id, None)  # 새 연결이 즉시 보이게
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


# ── 설치 → 계정 조회 (요청 시점 승격용) ───────────────────────────────────
#
# 로그아웃 상태의 호출도 '한 번 연결된 설치'면 계정 앞으로 귀속시킨다. 그렇지
# 않으면 로그아웃만으로 사용량 카운터가 0 부터 다시 시작해(install 주체) 게이트를
# 무한히 우회할 수 있고, 집계에서도 한 사람이 두 줄로 보인다.
# 프라이버시 트레이드오프: "로그아웃했으니 익명" 이라는 기대와 어긋난다. 그래서
# (a) 계정 삭제 시 연결도 함께 지워지고(FK CASCADE) (b) 앱 계정 화면이 이 사실을
# 명시한다. 조회 실패는 절대 요청을 막지 않는다 — 익명으로 진행할 뿐이다.

_INSTALL_UID_CACHE: Dict[str, tuple[float, Optional[str]]] = {}
_INSTALL_UID_TTL_SECONDS = 60


def uid_for_install(install_id: str) -> Optional[str]:
    """연결된 계정의 uid, 없으면 None. 요청마다 불리므로 짧게 캐시한다."""
    if not install_id or install_id == "anonymous":
        return None
    now = time.time()
    cached = _INSTALL_UID_CACHE.get(install_id)
    if cached and now - cached[0] < _INSTALL_UID_TTL_SECONDS:
        return cached[1]
    try:
        with connect() as conn:
            row = conn.execute(
                "SELECT uid FROM user_installs WHERE install_id = ?", (install_id,)
            ).fetchone()
        uid = row["uid"] if row else None
    except Exception as e:  # noqa: BLE001
        logger.warning("install→uid 조회 실패(익명 진행): %s", e)
        return None
    if len(_INSTALL_UID_CACHE) >= _TOKEN_CACHE_MAX:
        _INSTALL_UID_CACHE.pop(next(iter(_INSTALL_UID_CACHE)))
    _INSTALL_UID_CACHE[install_id] = (now, uid)
    return uid


def owned_subjects(
    subject_type: str, subject_id: str, install_id: Optional[str]
) -> list[tuple[str, str]]:
    """요청자 본인의 데이터 주체 전부 — 동의 철회·계정 삭제가 지울 범위.

    로그인 전에 올린 기록은 install 주체로 남는다. 계정 주체만 지우면 그 행들이 서버에
    영원히 남는다. 그래서 계정이면 연결된 설치 전부를, 그리고 요청 기기의 설치를 함께
    넣는다. 요청 기기의 설치가 다른 계정 소유(먼저 연결한 쪽)면 남의 것이라 넣지 않는다.
    캐시를 거치지 않는다 — 삭제 범위는 지금 DB 기준이어야 한다.
    """
    subjects = {(subject_type, subject_id)}
    install = (install_id or "")[:64]
    with connect() as conn:
        if subject_type == "user":
            for row in conn.execute(
                "SELECT install_id FROM user_installs WHERE uid = ?", (subject_id,)
            ):
                subjects.add(("install", row["install_id"]))
        if install and install != "anonymous":
            owner = conn.execute(
                "SELECT uid FROM user_installs WHERE install_id = ?", (install,)
            ).fetchone()
            if owner is None or (subject_type == "user" and owner["uid"] == subject_id):
                subjects.add(("install", install))
    subjects.discard(("install", "anonymous"))
    return sorted(subjects)


def forget_uid(uid: str) -> None:
    """계정 삭제 직후 그 uid 를 가리키는 인메모리 캐시를 비운다.

    남겨 두면 설치→uid 캐시(60초) 동안 로그아웃 요청이 지워진 계정 앞으로 귀속돼,
    다시는 지울 수 없는 계정 주체 행을 새로 만든다.
    """
    for token, (_, decoded) in list(_TOKEN_CACHE.items()):
        if decoded.get("uid") == uid:
            _TOKEN_CACHE.pop(token, None)
    for token, (_, user) in list(_USER_CACHE.items()):
        if user.uid == uid:
            _USER_CACHE.pop(token, None)
    for install, (_, linked) in list(_INSTALL_UID_CACHE.items()):
        if linked == uid:
            _INSTALL_UID_CACHE.pop(install, None)


# ── FastAPI 의존성 ──────────────────────────────────────────────────────


def _resolve_user(token: str, x_install_id: Optional[str]) -> Optional[AuthedUser]:
    decoded = _verify_id_token(token)
    if decoded is None:
        return None
    now = time.time()
    cached = _USER_CACHE.get(token)
    if cached and now - cached[0] < _TOKEN_TTL_SECONDS:
        return cached[1]
    user = upsert_user(decoded)
    if x_install_id:
        link_install(user.uid, x_install_id[:64])
    if len(_USER_CACHE) >= _TOKEN_CACHE_MAX:
        _USER_CACHE.pop(next(iter(_USER_CACHE)))
    _USER_CACHE[token] = (now, user)
    return user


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
    token = authorization[len("Bearer "):]
    # 토큰 검증(공개키 조회는 네트워크)과 사용자 upsert(SQLite)는 동기 I/O 라
    # 스레드풀에서 한다. 계량 주체 승격(set_caller)은 컨텍스트 변수라 루프에서.
    user = await asyncio.to_thread(_resolve_user, token, x_install_id)
    if user is None:
        return None
    # 계량 주체 승격 — request_context 가 이미 install 로 심어 둔 것을 덮는다.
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
            detail={"error_code": "AUTH_REQUIRED", "message": "로그인이 필요해요."},
        )
    return user


def _reset_for_test() -> None:
    _TOKEN_CACHE.clear()
    _USER_CACHE.clear()
    _INSTALL_UID_CACHE.clear()

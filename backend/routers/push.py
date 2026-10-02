"""
routers/push.py — FCM 푸시 (토큰 SQLite 영속화).

  - FIREBASE_CREDENTIALS_JSON(서비스 계정 JSON 문자열) 환경변수가 있고
    firebase-admin 이 설치된 경우에만 실제 발송.
  - 둘 중 하나라도 없으면 FCM_NOT_CONFIGURED 안전 응답 (배포 안전).

  POST /push/register — 앱이 FCM 토큰 등록 (SQLite 영속 — 재시작에도 유지)
  POST /push/send     — 특정 토큰(미지정 시 등록된 전체)에 알림 발송.
                        발송 시 무효 토큰(UNREGISTERED)은 자동 정리.

토큰 DB 경로: PUSH_DB_PATH > RAILWAY_VOLUME_MOUNT_PATH/push_tokens.db > ./push_tokens.db
(Railway 에서 볼륨을 붙이면 재배포에도 유지되고, 없으면 컨테이너 수명 동안 유지 —
 앱이 시작할 때마다 재등록하므로 어느 쪽이든 실사용에 문제 없음.)

참고: D-AI-LY 는 개인 데이터가 로컬 전용이라 서버 주도 넛지에 한계가 있어
로컬 알림+workmanager 가 기본 경로다. FCM 은 공지 등 서버 발신용 확장 슬롯.
"""
import asyncio
from typing import Optional

from fastapi import APIRouter
from pydantic import BaseModel

from core import sqlite_store
from core.errors import logger
from core.firebase_app import get_app

router = APIRouter(prefix="/push")


_SCHEMA = (
    "CREATE TABLE IF NOT EXISTS push_tokens ("
    "token TEXT PRIMARY KEY, created_at TEXT NOT NULL DEFAULT (datetime('now')))"
)


def _db_path() -> str:
    return sqlite_store.resolve_db_path("PUSH_DB_PATH", "push_tokens.db")


def _db():
    # 과거엔 생 sqlite3.Connection 을 with 로 썼는데, 그 with 는 트랜잭션만
    # 관리하고 커넥션을 닫지 않아 요청마다 fd 가 샜다. 공통 헬퍼가 close 를 보장한다.
    return sqlite_store.open_db(_db_path(), _SCHEMA)


def _add_token(token: str) -> int:
    with _db() as conn:
        conn.execute(
            "INSERT OR IGNORE INTO push_tokens (token) VALUES (?)", (token,)
        )
        return conn.execute("SELECT COUNT(*) FROM push_tokens").fetchone()[0]


def _all_tokens() -> list[str]:
    with _db() as conn:
        return [r[0] for r in conn.execute("SELECT token FROM push_tokens")]


def _remove_token(token: str) -> None:
    with _db() as conn:
        conn.execute("DELETE FROM push_tokens WHERE token = ?", (token,))


class RegisterRequest(BaseModel):
    token: str


class SendRequest(BaseModel):
    title: str
    body: str
    token: Optional[str] = None  # 미지정 시 등록된 전체


class PushResponse(BaseModel):
    success: bool
    sent: int = 0
    registered: int = 0
    error_code: Optional[str] = None
    message: str = ""


def _init_fcm():
    """공용 firebase 앱을 쓴다.

    예전에는 여기서 직접 initialize_app 을 불렀는데, 소셜 로그인 토큰 검증이
    같은 앱을 필요로 하면서 **두 번 초기화하면 ValueError** 가 나는 상황이 됐다.
    초기화는 core/firebase_app 한 곳으로 모았다.
    """
    return get_app()


@router.post("/register", response_model=PushResponse)
async def register_token(req: RegisterRequest) -> PushResponse:
    # 다른 엔드포인트와 같은 계약: 실패해도 500 이 아니라 success=False 봉투.
    try:
        count = await asyncio.to_thread(_add_token, req.token)
    except Exception as e:  # noqa: BLE001
        logger.warning("push token 등록 실패: %s", e)
        return PushResponse(
            success=False, error_code="REGISTER_FAILED", message="토큰 등록에 실패했어요."
        )
    return PushResponse(success=True, registered=count, message="토큰을 등록했어요.")


@router.post("/send", response_model=PushResponse)
async def send_push(req: SendRequest) -> PushResponse:
    if _init_fcm() is None:
        return PushResponse(
            success=False,
            error_code="FCM_NOT_CONFIGURED",
            message="Firebase 미구성: FIREBASE_CREDENTIALS_JSON 설정 후 사용 가능합니다.",
        )
    from firebase_admin import messaging  # noqa: PLC0415

    targets = [req.token] if req.token else await asyncio.to_thread(_all_tokens)
    # FCM 발송은 토큰마다 동기 HTTP 호출이다 — 루프를 막지 않게 통째로 스레드풀에서.
    return await asyncio.to_thread(_send_all, req, targets)


def _send_all(req: SendRequest, targets: list[str]) -> PushResponse:
    from firebase_admin import messaging  # noqa: PLC0415

    sent = 0
    for t in targets:
        try:
            messaging.send(
                messaging.Message(
                    notification=messaging.Notification(title=req.title, body=req.body),
                    token=t,
                )
            )
            sent += 1
        except messaging.UnregisteredError:
            # 앱 삭제·토큰 갱신 등으로 무효화된 토큰은 정리
            _remove_token(t)
            logger.info("removed unregistered FCM token")
        except Exception as e:  # noqa: BLE001
            logger.warning("FCM send failed for token: %s", e)
    return PushResponse(success=sent > 0, sent=sent, message=f"{sent}건 발송")

"""
routers/push.py — FCM 푸시 (토큰 SQLite 영속화).

  - FIREBASE_CREDENTIALS_JSON(서비스 계정 JSON 문자열) 환경변수가 있고
    firebase-admin 이 설치된 경우에만 실제 발송.
  - 둘 중 하나라도 없으면 FCM_NOT_CONFIGURED 안전 응답 (배포 안전).

  POST /push/register — 앱이 FCM 토큰 등록 (SQLite 영속 — 재시작에도 유지)
  POST /push/send     — 운영자 전용. 특정 토큰(미지정 시 등록된 전체)에 알림 발송.
                        발송 시 무효 토큰(UNREGISTERED)은 자동 정리.

■ /push/send 보호 — 앱 API 키와 분리된 PUSH_ADMIN_KEY
x-api-key 는 APK 에 박혀 추출 가능하므로, 그 키만으로 전 사용자에게 알림을 뿌릴 수
있으면 안 된다. 발송은 별도 환경변수 PUSH_ADMIN_KEY 를 x-push-admin-key 헤더로
요구한다(상수 시간 비교). **미설정이면 발송 자체를 끈다**(403 PUSH_SEND_DISABLED) —
앱은 이 엔드포인트를 부르지 않는다(등록만 한다). 앱 API 키와 같은 값이면 분리의 의미가
없으므로 미설정과 똑같이 취급한다.

토큰 DB 경로: PUSH_DB_PATH > RAILWAY_VOLUME_MOUNT_PATH/push_tokens.db > ./push_tokens.db
(Railway 에서 볼륨을 붙이면 재배포에도 유지되고, 없으면 컨테이너 수명 동안 유지 —
 앱이 시작할 때마다 재등록하므로 어느 쪽이든 실사용에 문제 없음.)

참고: D-AI-LY 는 개인 데이터가 로컬 전용이라 서버 주도 넛지에 한계가 있어
로컬 알림+workmanager 가 기본 경로다. FCM 은 공지 등 서버 발신용 확장 슬롯.
"""
import asyncio
import os
import secrets
from typing import Optional

from fastapi import APIRouter, Header, HTTPException
from pydantic import BaseModel, Field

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
    # FCM 토큰은 200자 안팎이다. 상한은 DB 를 임의 길이 문자열로 채우는 것을 막는다.
    token: str = Field(min_length=1, max_length=4096)


class SendRequest(BaseModel):
    title: str = Field(max_length=200)
    body: str = Field(max_length=2000)
    token: Optional[str] = Field(default=None, max_length=4096)  # 미지정 시 등록된 전체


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


def _require_push_admin(x_push_admin_key: Optional[str]) -> None:
    """발송 권한 확인. 키 미설정(또는 앱 키와 같음)이면 발송 자체가 꺼져 있다."""
    expected = os.getenv("PUSH_ADMIN_KEY")
    if not expected or expected == os.getenv("BACKEND_API_KEY"):
        raise HTTPException(
            status_code=403,
            detail={"error_code": "PUSH_SEND_DISABLED", "message": "푸시 발송이 꺼져 있어요."},
        )
    if not x_push_admin_key or not secrets.compare_digest(
        x_push_admin_key.encode("utf-8"), expected.encode("utf-8")
    ):
        raise HTTPException(
            status_code=403,
            detail={"error_code": "PUSH_ADMIN_REQUIRED", "message": "발송 권한이 없어요."},
        )


@router.post("/send", response_model=PushResponse)
async def send_push(
    req: SendRequest, x_push_admin_key: Optional[str] = Header(default=None)
) -> PushResponse:
    # 권한을 먼저 본다 — 권한 없는 호출이 Firebase 구성 여부를 알아내지 못하게.
    _require_push_admin(x_push_admin_key)
    if _init_fcm() is None:
        return PushResponse(
            success=False,
            error_code="FCM_NOT_CONFIGURED",
            message="Firebase 미구성: FIREBASE_CREDENTIALS_JSON 설정 후 사용 가능합니다.",
        )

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

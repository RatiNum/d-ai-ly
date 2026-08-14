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
import json
import os
import sqlite3
from typing import Optional

from fastapi import APIRouter
from pydantic import BaseModel

from core.errors import logger

router = APIRouter(prefix="/push")

_fcm_app = None


def _db_path() -> str:
    explicit = os.getenv("PUSH_DB_PATH")
    if explicit:
        return explicit
    volume = os.getenv("RAILWAY_VOLUME_MOUNT_PATH")
    return os.path.join(volume or ".", "push_tokens.db")


def _db() -> sqlite3.Connection:
    conn = sqlite3.connect(_db_path())
    conn.execute(
        "CREATE TABLE IF NOT EXISTS push_tokens ("
        "token TEXT PRIMARY KEY, created_at TEXT NOT NULL DEFAULT (datetime('now')))"
    )
    return conn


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
    """firebase-admin + 자격증명이 모두 있을 때만 초기화. 아니면 None."""
    global _fcm_app
    if _fcm_app is not None:
        return _fcm_app
    creds_json = os.getenv("FIREBASE_CREDENTIALS_JSON")
    if not creds_json:
        return None
    try:
        import firebase_admin  # noqa: PLC0415 — 선택 의존성(미설치 허용)
        from firebase_admin import credentials

        cred = credentials.Certificate(json.loads(creds_json))
        _fcm_app = firebase_admin.initialize_app(cred)
        return _fcm_app
    except Exception as e:  # noqa: BLE001
        logger.warning("FCM init failed: %s", e)
        return None


@router.post("/register", response_model=PushResponse)
async def register_token(req: RegisterRequest) -> PushResponse:
    count = _add_token(req.token)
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

    targets = [req.token] if req.token else _all_tokens()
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

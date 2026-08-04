"""
routers/push.py — FCM 푸시 스캐폴드.

Firebase 프로젝트 연결 전까지는 안전하게 '미구성' 응답만 반환한다:
  - FIREBASE_CREDENTIALS_JSON(서비스 계정 JSON 문자열) 환경변수가 있고
    firebase-admin 이 설치된 경우에만 실제 발송.
  - 둘 중 하나라도 없으면 503 FCM_NOT_CONFIGURED (배포 안전).

  POST /push/register — 앱이 FCM 토큰 등록(현재 인메모리 — 재시작 시 소실, 스캐폴드 한계)
  POST /push/send     — 특정 토큰(미지정 시 등록된 전체)에 알림 발송

참고: D-AI-LY 는 개인 데이터가 로컬 전용이라 서버 주도 넛지에 한계가 있어
로컬 알림+workmanager 가 기본 경로다. FCM 은 공지 등 서버 발신용 확장 슬롯.
"""
import json
import os
from typing import Optional

from fastapi import APIRouter
from pydantic import BaseModel

router = APIRouter(prefix="/push")

_tokens: set[str] = set()
_fcm_app = None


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
        print(f"⚠️ FCM init failed: {e}")
        return None


@router.post("/register", response_model=PushResponse)
async def register_token(req: RegisterRequest) -> PushResponse:
    _tokens.add(req.token)
    return PushResponse(success=True, registered=len(_tokens), message="토큰을 등록했어요.")


@router.post("/send", response_model=PushResponse)
async def send_push(req: SendRequest) -> PushResponse:
    if _init_fcm() is None:
        return PushResponse(
            success=False,
            error_code="FCM_NOT_CONFIGURED",
            message="Firebase 미구성: FIREBASE_CREDENTIALS_JSON 설정 후 사용 가능합니다.",
        )
    from firebase_admin import messaging  # noqa: PLC0415

    targets = [req.token] if req.token else list(_tokens)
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
        except Exception as e:  # noqa: BLE001
            print(f"⚠️ FCM send failed for token: {e}")
    return PushResponse(success=sent > 0, sent=sent, message=f"{sent}건 발송")

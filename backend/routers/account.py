"""
account.py — 계정 조회·연결.

로그인 자체는 앱이 Firebase SDK 로 한다(구글·애플 시트 표시, 토큰 발급·갱신 전부
Firebase 몫). 서버가 하는 일은 두 가지뿐이다:
  · ID 토큰을 검증해 users 행을 만들고 요금제를 알려 준다 (GET /account/me)
  · 계정 삭제 — 스토어 정책상 앱 내 계정 삭제 경로는 필수다 (DELETE /account)

POST /account/link 같은 별도 연결 엔드포인트는 없다 — optional_user 의존성이
Authorization + x-install-id 를 함께 받으면 자동으로 연결·이전한다.
"""
import asyncio
from typing import Optional

from fastapi import APIRouter, Depends, Header
from pydantic import BaseModel

from core import insights_store
from core.auth import AuthedUser, connect, forget_uid, owned_subjects, require_user

router = APIRouter(prefix="/account")


class MeResponse(BaseModel):
    uid: str
    provider: str
    email: str | None
    plan: str


@router.get("/me", response_model=MeResponse)
async def me(user: AuthedUser = Depends(require_user)) -> MeResponse:
    """로그인 확인 + 요금제 조회. 앱이 시작 시 이 값으로 게이트 상태를 그린다."""
    return MeResponse(
        uid=user.uid, provider=user.provider, email=user.email, plan=user.plan
    )


class DeleteResponse(BaseModel):
    success: bool
    message: str


def _delete_user_rows(uid: str, install_id: Optional[str]) -> None:
    # 연결이 지워지기 전에 범위를 정한다 — 로그인 전 설치 주체 행도 이 계정의 것이다.
    subjects = owned_subjects("user", uid, install_id)
    with connect() as conn:
        conn.execute("DELETE FROM user_installs WHERE uid = ?", (uid,))
        conn.execute("DELETE FROM users WHERE uid = ?", (uid,))
    # 동의 기반 인사이트 사본도 계정과 함께 지운다.
    insights_store.delete_subjects(subjects)
    # 데운 캐시가 지워진 uid 로 요청을 계속 귀속시키지 않게 바로 비운다.
    forget_uid(uid)


@router.delete("", response_model=DeleteResponse)
async def delete_account(
    user: AuthedUser = Depends(require_user),
    x_install_id: Optional[str] = Header(default=None),
) -> DeleteResponse:
    """서버 측 계정 데이터 삭제.

    지우는 것: users 행 · 설치 연결 · 동의 기반 인사이트 사본(로그인 전 설치 주체로 올린
    것 포함). 기기 로컬 데이터(일정·가계부)는 서버에 없으므로
    여기서 다룰 것이 없다 — 그건 앱의 데이터 관리 화면 몫이다.
    사용량 원장(llm_usage)은 **남긴다**: 비용 회계 기록이라 삭제 대상이 아니고,
    uid 외의 개인 정보(이메일·이름)는 애초에 그 테이블에 없다.
    Firebase 계정 자체의 삭제는 앱이 SDK 의 currentUser.delete() 로 수행한다.
    """
    await asyncio.to_thread(_delete_user_rows, user.uid, x_install_id)
    return DeleteResponse(success=True, message="서버 계정 데이터를 삭제했어요.")

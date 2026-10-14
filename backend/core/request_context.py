"""
request_context.py — 요청 단위 호출 주체를 앰비언트로 전달한다.

■ 왜 인자로 안 넘기고 ContextVar 인가

사용량 귀속은 **횡단 관심사**다. 이걸 인자로 넘기려면 라우터 → 서비스 → 호출 래퍼
경로의 모든 시그니처에 `caller` 를 달아야 하고, 새 서비스를 만들 때 빠뜨리면 그
기능의 사용량이 조용히 'anonymous' 로 쌓인다(집계가 틀렸다는 사실조차 안 보인다).
ContextVar 는 asyncio 태스크별로 격리되므로 동시 요청이 서로의 값을 보지 않는다.

■ 지금 무엇을 세고 있는가 — 그리고 그 한계

`x-install-id` 는 앱이 최초 실행 때 만든 난수이고 **클라이언트가 보내는 값이라
위조 가능**하다. 정상 클라이언트 사이의 귀속에는 충분하지만, 이 값을 근거로
과금하거나 남용을 차단하려면 서버 발급 신원(계정·토큰)이 필요하다.
헤더가 없으면 'anonymous' 로 모인다 — 그 비중이 크면 집계를 믿을 수 없다는 신호다.
"""
import asyncio
from contextvars import ContextVar
from dataclasses import dataclass
from typing import Optional

from fastapi import Header


@dataclass(frozen=True)
class Caller:
    """호출 주체 — 사용량을 누구 앞으로 달 것인가.

    유저 개념이 생기기 전까지는 설치별 ID(`x-install-id`)가 유일한 식별자다.
    자세한 배경은 core/usage_metering 모듈 문서 참조.

    여기(core)에 두는 이유: 요청 주체는 LLM 호출의 일부가 아니라 도메인 개념이다.
    services/llm_call 에 있던 시절엔 core→services 역방향 의존이 생겨 지연 임포트
    3곳으로 순환을 덮어야 했다.
    """

    subject_id: str = "anonymous"
    subject_type: str = "install"


_current: ContextVar[Optional[Caller]] = ContextVar("current_caller", default=None)

# BYOK(Bring Your Own Key) — 유저가 자기 LLM 키를 요청 헤더로 보내면 여기 실린다.
# Caller 와 별개 변수로 두는 이유: Caller 는 계량 축(누구 앞으로 달 것인가)이고
# 키는 자격증명(무엇으로 부를 것인가)이라 수명·민감도가 다르다. 서버는 이 값을
# 저장하지 않는다 — 저장 주체는 기기(Keychain/Keystore)이고 요청마다 실려 온다.
_byok_key: ContextVar[Optional[str]] = ContextVar("byok_key", default=None)

# 헤더 길이 상한: 실제 키는 39자 안팎이다. 폭탄 헤더가 캐시(키별 클라이언트)를
# 부풀리지 않게 자른다.
_BYOK_MIN, _BYOK_MAX = 20, 200


def current_byok_key() -> Optional[str]:
    return _byok_key.get()


def current_caller() -> Caller:
    """지금 요청의 호출 주체. 설정되지 않았으면 익명."""
    return _current.get() or Caller()


def set_caller(caller: Caller):
    """직접 설정(테스트·백그라운드 작업용). 반환값을 reset 에 넘겨 복원한다."""
    return _current.set(caller)


def reset_caller(token) -> None:
    _current.reset(token)


async def byok_dependency(
    x_llm_api_key: Optional[str] = Header(default=None),
) -> None:
    """FastAPI 의존성 — `x-llm-api-key` 헤더를 컨텍스트에 심는다(값은 로깅 금지).

    이름을 앱 API 키(`x-api-key`)와 확실히 구분한다 — 둘을 섞으면 유저 키가
    인증 키로, 또는 그 반대로 흘러가는 사고가 난다.
    """
    if x_llm_api_key and _BYOK_MIN <= len(x_llm_api_key) <= _BYOK_MAX:
        _byok_key.set(x_llm_api_key)
    else:
        _byok_key.set(None)


async def caller_dependency(
    x_install_id: Optional[str] = Header(default=None),
) -> Caller:
    """FastAPI 의존성 — 헤더에서 주체를 읽어 컨텍스트에 심는다.

    라우터에 `dependencies=[Depends(caller_dependency)]` 로 달면 그 아래 모든
    LLM 호출이 자동으로 이 주체 앞으로 기록된다.
    """
    # 길이 제한: 헤더로 임의 길이 문자열이 들어와 집계 키를 부풀리지 않게 한다
    # (rate_limit 과 같은 규칙).
    install = (x_install_id or "anonymous")[:64]
    # 한 번 계정에 연결된 설치는 토큰이 없어도(로그아웃) 계정 앞으로 귀속된다 —
    # 아니면 로그아웃만으로 사용량 카운터가 초기화돼 게이트를 무한히 우회한다.
    # 지연 임포트: auth 는 firebase_admin 을 끌고 온다(feature_gate 와 같은 이유).
    # 조회는 SQLite 동기 I/O 라 스레드풀에서 한다 — 루프 위에서 열면 느린 디스크
    # 한 번이 그 순간의 모든 요청을 세운다. 컨텍스트 변수 설정은 루프에서.
    uid = None
    if install != "anonymous":
        from core.auth import uid_for_install  # noqa: PLC0415

        uid = await asyncio.to_thread(uid_for_install, install)
    caller = (
        Caller(subject_id=uid, subject_type="user")
        if uid
        else Caller(subject_id=install, subject_type="install")
    )
    _current.set(caller)
    return caller
